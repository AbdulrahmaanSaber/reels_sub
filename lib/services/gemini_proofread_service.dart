import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:reels_sub/models/gemini_fallback_models.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:reels_sub/services/settings_service.dart';

/// Result of Stage 2 Egyptian Arabic proofreading via Gemini, including full
/// per-attempt diagnostics and cancellation metadata.
class GeminiProofreadResult {
  const GeminiProofreadResult({
    required this.tokens,
    required this.applied,
    this.fallbackReason,
    this.resolvedModelId,
    this.httpStatusCode,
    this.errorDetail,
    this.retriedTextOnly = false,
    this.durationSeconds,
    this.attempts = const [],
    this.cancelled = false,
    this.finalFailureKind,
    this.usedFallbackModel = false,
  });

  final List<WordToken> tokens;
  final bool applied;
  final String? fallbackReason;
  final String? resolvedModelId;
  final int? httpStatusCode;
  final String? errorDetail;
  final bool retriedTextOnly;
  final double? durationSeconds;
  final List<GeminiAttemptRecord> attempts;
  final bool cancelled;
  final GeminiFailureKind? finalFailureKind;
  final bool usedFallbackModel;
}

class _ModelRequestCapabilities {
  _ModelRequestCapabilities({
    required this.includeThinkingConfig,
    required this.includeResponseSchema,
    required this.includeAudio,
    required this.maxOutputTokens,
  });

  factory _ModelRequestCapabilities.forModel(
    String modelId, {
    required bool hasAudioAvailable,
  }) {
    final lower = modelId.toLowerCase();
    final isLegacyV1 =
        lower.startsWith('gemini-1.') || lower.startsWith('gemini-pro');
    final supportsAudio = hasAudioAvailable &&
        !lower.contains('-text') &&
        !lower.contains('gemma');
    return _ModelRequestCapabilities(
      includeThinkingConfig: !isLegacyV1,
      includeResponseSchema: true,
      includeAudio: supportsAudio,
      maxOutputTokens: isLegacyV1 ? 8192 : 16384,
    );
  }

  final bool includeThinkingConfig;
  final bool includeResponseSchema;
  final bool includeAudio;
  final int maxOutputTokens;

  _ModelRequestCapabilities copyWith({
    bool? includeThinkingConfig,
    bool? includeResponseSchema,
    bool? includeAudio,
    int? maxOutputTokens,
  }) {
    return _ModelRequestCapabilities(
      includeThinkingConfig:
          includeThinkingConfig ?? this.includeThinkingConfig,
      includeResponseSchema:
          includeResponseSchema ?? this.includeResponseSchema,
      includeAudio: includeAudio ?? this.includeAudio,
      maxOutputTokens: maxOutputTokens ?? this.maxOutputTokens,
    );
  }
}

/// Stage 2 proofreading service using Gemini JSON mode to fix Egyptian Arabic
/// typos, colloquial phrasing, weights, and prices without ever shifting word
/// timestamps. Implements ordered multi-model fallback, capability-aware
/// request adaptation, intelligent error classification, strict validation,
/// bounded exponential backoff, and cooperative cancellation.
class GeminiProofreadService {
  static const String _baseModelsUrl =
      'https://generativelanguage.googleapis.com/v1beta/models';

  static const int _maxInlineAudioBytes = 12 * 1024 * 1024;
  static const int defaultMaxModels = 4;
  static const int defaultMaxAttemptsPerModel = 2;

  static const String _systemPrompt = '''
You are an expert Egyptian Arabic (مصري عامي) Reels subtitle proofreader.
You will receive a JSON array of indexed word tokens: [{"i": 0, "w": "..."}, ...].
If an audio clip is also attached, listen carefully to the speaker's Egyptian Arabic words, weights, and prices to resolve noisy or misheard words.

Rules:
1. Fix Egyptian Arabic dialect typos, misheard colloquial words, weights, and prices (for example: "كيلو بـ800", "1300 جنيه", "النهاردة", "عشان", "برضو", "5 أجواز", "وراك", "فراخ بيضا", "ما شاء الله", "جامبو").
2. Use Western digits (0123456789) for numbers and prices.
3. STRICTLY keep EVERY item aligned to the exact same spoken word at index "i" — NEVER shift subsequent words to earlier or later indices!
4. Preserve the EXACT same array length and exact index "i" for every single item.
5. NEVER use underscores (_). If a single slot needs two short words (like "ما شاء"), separate them with a normal space.
6. If a word is already correct, return it unchanged.
7. Return ONLY a JSON array of objects with keys "i" (integer) and "w" (string).
''';

  /// Returns whether [rawModelId] represents an eligible text/multimodal
  /// Gemini model supporting structured JSON caption proofreading.
  static bool isEligibleGeminiModel(String rawModelId) {
    final id = sanitizeModelId(rawModelId).toLowerCase();
    if (id.isEmpty || !id.startsWith('gemini-')) return false;
    if (id.contains('embedding') ||
        id.contains('-tts') ||
        id.contains('-image') ||
        id.contains('robotics') ||
        id.contains('computer-use') ||
        id.contains('nano-banana') ||
        id.contains('transcribe') ||
        id.contains('customtools')) {
      return false;
    }
    return true;
  }

  /// Normalizes a raw model identifier, stripping any leading `models/` prefix.
  static String sanitizeModelId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return SettingsService.defaultGeminiModel;
    return trimmed.startsWith('models/')
        ? trimmed.substring('models/'.length)
        : trimmed;
  }

  /// Builds the deduplicated ordered model fallback chain with the user's
  /// [primaryModel] always first, followed by eligible unique [fallbackModels],
  /// capped at [maxModels].
  static List<String> buildCandidateChain({
    required String primaryModel,
    required bool autoFallbackEnabled,
    List<String> fallbackModels = SettingsService.defaultGeminiFallbackModels,
    int maxModels = defaultMaxModels,
  }) {
    final primary = sanitizeModelId(primaryModel);
    final result = <String>[primary];
    if (!autoFallbackEnabled) {
      return result;
    }

    final seen = <String>{primary};
    final limit = maxModels.clamp(1, 10);

    void tryAdd(String raw) {
      if (result.length >= limit) return;
      final candidate = sanitizeModelId(raw);
      if (raw.trim().isEmpty) return;
      if (seen.contains(candidate)) return;
      if (!isEligibleGeminiModel(candidate)) return;
      seen.add(candidate);
      result.add(candidate);
    }

    for (final m in fallbackModels) {
      tryAdd(m);
    }
    for (final m in SettingsService.defaultGeminiFallbackModels) {
      tryAdd(m);
    }
    return result;
  }

  /// Queries Google AI Studio `v1beta/models` for active `generateContent`
  /// Gemini text/multimodal models, sorted with fast Flash-Lite models first.
  Future<List<String>> fetchAvailableModels({
    required String apiKey,
    http.Client? client,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw ArgumentError('Gemini API key is required to fetch models.');
    }

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(
            Uri.parse(_baseModelsUrl),
            headers: <String, String>{
              'x-goog-api-key': trimmedKey,
            },
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Could not list Gemini models (HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      final rawModels = decoded is Map ? decoded['models'] : null;
      if (rawModels is! List) return const [];

      final candidates = <String>[];
      for (final item in rawModels) {
        if (item is! Map) continue;
        final rawName = (item['name'] ?? '').toString();
        final id = rawName.startsWith('models/')
            ? rawName.substring('models/'.length)
            : rawName;
        if (!isEligibleGeminiModel(id)) continue;
        final methods = item['supportedGenerationMethods'];
        if (methods is List && !methods.contains('generateContent')) {
          continue;
        }
        candidates.add(id);
      }

      candidates.sort((a, b) {
        final scoreA = _modelSortScore(a);
        final scoreB = _modelSortScore(b);
        if (scoreA != scoreB) return scoreB.compareTo(scoreA);
        return b.compareTo(a);
      });

      return candidates;
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  static int _modelSortScore(String id) {
    if (id == SettingsService.defaultGeminiModel) return 1000;
    var score = 0;
    if (id.contains('flash')) score += 120;
    if (id.contains('lite')) score += 60;
    if (id.contains('3.5') || id.contains('3.6')) score += 40;
    if (id.contains('gemini-4-')) score -= 60;
    if (id.contains('pro')) score -= 30;
    if (id.contains('exp') || id.contains('preview')) score -= 15;
    if (id.contains('latest')) score += 10;
    final verMatch = RegExp(r'gemini-(\d+(?:\.\d+)?)').firstMatch(id);
    if (verMatch != null) {
      final ver = double.tryParse(verMatch.group(1)!) ?? 0.0;
      score += (ver * 12).round();
    }
    return score;
  }

  Future<GeminiProofreadResult> proofread({
    required List<WordToken> tokens,
    required String apiKey,
    String modelId = SettingsService.defaultGeminiModel,
    String? audioMp3Path,
    List<String> vocabularyHints = const [],
    bool autoFallbackEnabled = true,
    List<String> fallbackModels = SettingsService.defaultGeminiFallbackModels,
    int maxModels = defaultMaxModels,
    int maxAttemptsPerModel = defaultMaxAttemptsPerModel,
    bool enableModelDiscovery = true,
    GeminiCancellationToken? cancellationToken,
    void Function(GeminiFallbackProgress progress)? onProgress,
    void Function(GeminiAttemptRecord attempt)? onAttemptCompleted,
    Future<void> Function(Duration)? delayFn,
    http.Client? client,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    if (tokens.isEmpty) {
      return GeminiProofreadResult(tokens: tokens, applied: false);
    }

    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      return GeminiProofreadResult(
        tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
        applied: false,
        fallbackReason: 'Gemini API key is empty; applied local dialect rules.',
        finalFailureKind: GeminiFailureKind.permanentApi,
      );
    }

    if (cancellationToken?.isCancelled ?? false) {
      return GeminiProofreadResult(
        tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
        applied: false,
        cancelled: true,
        finalFailureKind: GeminiFailureKind.cancelled,
        fallbackReason:
            'Gemini proofreading cancelled; kept original Groq transcript.',
      );
    }

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    final overallWatch = Stopwatch()..start();
    final attempts = <GeminiAttemptRecord>[];
    final safeMaxModels = maxModels.clamp(1, 10);
    final safeMaxAttemptsPerModel = maxAttemptsPerModel.clamp(1, 4);

    try {
      // Pre-build text-only and audio-attached payloads ONCE so audio is never
      // read/encoded repeatedly across fallback models.
      final textOnlyParts = await _buildUserParts(
        tokens: tokens,
        audioMp3Path: null,
        vocabularyHints: vocabularyHints,
      );
      final audioParts = (audioMp3Path != null && audioMp3Path.isNotEmpty)
          ? await _buildUserParts(
              tokens: tokens,
              audioMp3Path: audioMp3Path,
              vocabularyHints: vocabularyHints,
            )
          : textOnlyParts;
      final hasAudioAvailable = audioParts.length > textOnlyParts.length;

      final primaryModel = sanitizeModelId(modelId);
      final candidateQueue = buildCandidateChain(
        primaryModel: primaryModel,
        autoFallbackEnabled: autoFallbackEnabled,
        fallbackModels: fallbackModels,
        maxModels: safeMaxModels,
      );
      final triedModels = <String>{};
      var discoveryAttempted = false;

      var retriedTextOnly = false;
      int? lastHttpCode;
      String? lastErrorDetail;
      String? lastValidationReason;
      GeminiFailureKind lastFailureKind = GeminiFailureKind.none;

      for (var queuePos = 0; queuePos < candidateQueue.length; queuePos++) {
        if (cancellationToken?.isCancelled ?? false) {
          return _cancelledResult(
            tokens: tokens,
            attempts: attempts,
            overallWatch: overallWatch,
          );
        }

        if (triedModels.length >= safeMaxModels) {
          break;
        }

        final activeModel = candidateQueue[queuePos];
        if (triedModels.contains(activeModel)) {
          continue;
        }
        triedModels.add(activeModel);
        final modelPosition = triedModels.length;
        final isPrimary = queuePos == 0;

        var capabilities = _ModelRequestCapabilities.forModel(
          activeModel,
          hasAudioAvailable: hasAudioAvailable,
        );
        var modelTriedTextOnlyFallback = false;
        final adaptedParams = <String>[];

        var tempRetriesUsed = 0;
        var modelAttemptsDone = 0;

        while (modelAttemptsDone < safeMaxAttemptsPerModel) {
          if (cancellationToken?.isCancelled ?? false) {
            return _cancelledResult(
              tokens: tokens,
              attempts: attempts,
              overallWatch: overallWatch,
            );
          }

          modelAttemptsDone++;
          onProgress?.call(
            GeminiFallbackProgress(
              currentModel: activeModel,
              attemptNumber: modelAttemptsDone,
              modelPosition: modelPosition,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              isPrimary: isPrimary,
              isFallbackSwitch: !isPrimary,
              messageEn: isPrimary
                  ? 'Proofreading captions with Gemini...'
                  : 'Trying an alternative Gemini model...',
              messageAr: isPrimary
                  ? 'جاري تصحيح الترجمة باستخدام Gemini...'
                  : 'جاري المحاولة باستخدام موديل Gemini بديل...',
            ),
          );

          final attemptWatch = Stopwatch()..start();
          http.Response? response;
          GeminiFailureKind attemptKind = GeminiFailureKind.none;
          String? attemptReason;
          bool attemptValid = false;

          final usedAudioNow = capabilities.includeAudio && hasAudioAvailable;
          final parts = usedAudioNow ? audioParts : textOnlyParts;

          try {
            response = await _postGenerateContentWithCaps(
              httpClient: httpClient,
              apiKey: trimmedKey,
              modelId: activeModel,
              userParts: parts,
              timeout: timeout,
              capabilities: capabilities,
            );
          } on TimeoutException {
            attemptKind = GeminiFailureKind.temporary;
            attemptReason = 'Request timed out after ${timeout.inSeconds}s.';
          } on SocketException catch (e) {
            attemptKind = GeminiFailureKind.temporary;
            attemptReason = 'Network error: ${e.message}';
          } on http.ClientException catch (e) {
            attemptKind = GeminiFailureKind.temporary;
            attemptReason = 'HTTP client error: ${e.message}';
          } catch (e) {
            attemptKind = GeminiFailureKind.temporary;
            attemptReason = 'Unexpected transport failure: $e';
          }

          if (cancellationToken?.isCancelled ?? false) {
            attemptWatch.stop();
            final rec = GeminiAttemptRecord(
              modelId: activeModel,
              attemptNumber: modelAttemptsDone,
              modelPosition: modelPosition,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              httpStatusCode: response?.statusCode,
              failureKind: GeminiFailureKind.cancelled,
              reason: 'Cancelled by user.',
              durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
              usedAudio: usedAudioNow,
              validationPassed: false,
              adaptedParameters: List<String>.from(adaptedParams),
            );
            attempts.add(rec);
            onAttemptCompleted?.call(rec);
            return _cancelledResult(
              tokens: tokens,
              attempts: attempts,
              overallWatch: overallWatch,
            );
          }

          // Case A: Transport failure / Timeout -> temporary retry once
          if (response == null) {
            attemptWatch.stop();
            lastFailureKind = attemptKind;
            lastErrorDetail = attemptReason;
            final rec = GeminiAttemptRecord(
              modelId: activeModel,
              attemptNumber: modelAttemptsDone,
              modelPosition: modelPosition,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              failureKind: attemptKind,
              reason: attemptReason,
              durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
              usedAudio: usedAudioNow,
              validationPassed: false,
              adaptedParameters: List<String>.from(adaptedParams),
            );
            attempts.add(rec);
            onAttemptCompleted?.call(rec);

            if (tempRetriesUsed < 1 &&
                modelAttemptsDone < safeMaxAttemptsPerModel) {
              tempRetriesUsed++;
              final cancelledDuringWait = await _waitBackoff(
                delay: _computeRetryDelay(tempRetriesUsed),
                cancellationToken: cancellationToken,
                delayFn: delayFn,
              );
              if (cancelledDuringWait) {
                return _cancelledResult(
                  tokens: tokens,
                  attempts: attempts,
                  overallWatch: overallWatch,
                );
              }
              continue;
            }
            break;
          }

          lastHttpCode = response.statusCode;

          // Case B: HTTP 2xx -> extract & strictly validate before accepting!
          if (response.statusCode >= 200 && response.statusCode < 300) {
            final envelope = _tryDecodeJson(utf8.decode(response.bodyBytes));
            final candidateText = _extractCandidateText(envelope);
            if (candidateText == null || candidateText.trim().isEmpty) {
              attemptWatch.stop();
              attemptKind = GeminiFailureKind.temporary;
              attemptReason = 'Empty candidate content.';
              lastFailureKind = attemptKind;
              lastErrorDetail = attemptReason;
              lastValidationReason = null;

              final rec = GeminiAttemptRecord(
                modelId: activeModel,
                attemptNumber: modelAttemptsDone,
                modelPosition: modelPosition,
                totalEligibleModels:
                    math.min(candidateQueue.length, safeMaxModels),
                httpStatusCode: response.statusCode,
                failureKind: attemptKind,
                reason: attemptReason,
                durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
                usedAudio: usedAudioNow,
                validationPassed: false,
                adaptedParameters: List<String>.from(adaptedParams),
              );
              attempts.add(rec);
              onAttemptCompleted?.call(rec);

              if (tempRetriesUsed < 1 &&
                  modelAttemptsDone < safeMaxAttemptsPerModel) {
                tempRetriesUsed++;
                final cancelledDuringWait = await _waitBackoff(
                  delay: _computeRetryDelay(tempRetriesUsed),
                  cancellationToken: cancellationToken,
                  delayFn: delayFn,
                );
                if (cancelledDuringWait) {
                  return _cancelledResult(
                    tokens: tokens,
                    attempts: attempts,
                    overallWatch: overallWatch,
                  );
                }
                continue;
              }
              break;
            }

            final validation = validateGeminiResponse(
              tokens,
              candidateText,
              usedAudio: usedAudioNow,
            );
            attemptWatch.stop();

            if (validation.tokens != null) {
              attemptValid = true;
              final rec = GeminiAttemptRecord(
                modelId: activeModel,
                attemptNumber: modelAttemptsDone,
                modelPosition: modelPosition,
                totalEligibleModels:
                    math.min(candidateQueue.length, safeMaxModels),
                httpStatusCode: response.statusCode,
                failureKind: GeminiFailureKind.none,
                reason: 'Accepted (${validation.tokens!.length} tokens)',
                durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
                usedAudio: usedAudioNow,
                validationPassed: true,
                adaptedParameters: List<String>.from(adaptedParams),
              );
              attempts.add(rec);
              onAttemptCompleted?.call(rec);

              overallWatch.stop();
              return GeminiProofreadResult(
                tokens: validation.tokens!,
                applied: true,
                resolvedModelId: activeModel,
                httpStatusCode: response.statusCode,
                retriedTextOnly: retriedTextOnly,
                durationSeconds: overallWatch.elapsedMilliseconds / 1000.0,
                attempts: List<GeminiAttemptRecord>.unmodifiable(attempts),
                usedFallbackModel: !isPrimary,
              );
            }

            // Invalid response payload / mismatch / index corruption ->
            // treat as unsuccessful attempt and try next model / temporary retry
            attemptKind = GeminiFailureKind.temporary;
            attemptReason = validation.failureReason ?? 'Validation failed.';
            lastFailureKind = attemptKind;
            lastValidationReason = attemptReason;
            lastErrorDetail = attemptReason;

            final rec = GeminiAttemptRecord(
              modelId: activeModel,
              attemptNumber: modelAttemptsDone,
              modelPosition: modelPosition,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              httpStatusCode: response.statusCode,
              failureKind: attemptKind,
              reason: attemptReason,
              durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
              usedAudio: usedAudioNow,
              validationPassed: attemptValid,
              adaptedParameters: List<String>.from(adaptedParams),
            );
            attempts.add(rec);
            onAttemptCompleted?.call(rec);
            // Invalid output usually reproduces on the same model; move cleanly
            // to the next fallback model rather than burning quota twice.
            break;
          }

          // Case C: HTTP 400 -> check permanent API failure vs capability mismatch
          final apiMsg = _extractApiErrorMessage(response.bodyBytes);
          lastErrorDetail = apiMsg;

          if (_isGlobalPermanentError(response.statusCode, apiMsg)) {
            attemptWatch.stop();
            lastFailureKind = GeminiFailureKind.permanentApi;
            final rec = GeminiAttemptRecord(
              modelId: activeModel,
              attemptNumber: modelAttemptsDone,
              modelPosition: modelPosition,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              httpStatusCode: response.statusCode,
              failureKind: GeminiFailureKind.permanentApi,
              reason: apiMsg ?? 'Permanent API failure (${response.statusCode})',
              durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
              usedAudio: usedAudioNow,
              validationPassed: false,
              adaptedParameters: List<String>.from(adaptedParams),
            );
            attempts.add(rec);
            onAttemptCompleted?.call(rec);

            overallWatch.stop();
            return GeminiProofreadResult(
              tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
              applied: false,
              fallbackReason:
                  'Gemini API configuration/key error (${response.statusCode}); using raw Groq + local polish.',
              httpStatusCode: response.statusCode,
              errorDetail: apiMsg,
              retriedTextOnly: retriedTextOnly,
              durationSeconds: overallWatch.elapsedMilliseconds / 1000.0,
              attempts: List<GeminiAttemptRecord>.unmodifiable(attempts),
              finalFailureKind: GeminiFailureKind.permanentApi,
            );
          }

          if (response.statusCode == 400) {
            final adapted = _adaptCapabilitiesOn400(
              capabilities,
              apiMsg,
              hasAudioAvailable: hasAudioAvailable,
            );
            attemptWatch.stop();

            if (adapted.next != null) {
              if (!adapted.next!.includeAudio && capabilities.includeAudio) {
                retriedTextOnly = true;
              }
              capabilities = adapted.next!;
              adaptedParams.add(adapted.adaptationLabel!);
              final rec = GeminiAttemptRecord(
                modelId: activeModel,
                attemptNumber: modelAttemptsDone,
                modelPosition: modelPosition,
                totalEligibleModels:
                    math.min(candidateQueue.length, safeMaxModels),
                httpStatusCode: 400,
                failureKind: GeminiFailureKind.modelSpecific,
                reason:
                    'Adapted (${adapted.adaptationLabel}): ${apiMsg ?? 'HTTP 400'}',
                durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
                usedAudio: usedAudioNow,
                validationPassed: false,
                adaptedParameters: List<String>.from(adaptedParams),
              );
              attempts.add(rec);
              onAttemptCompleted?.call(rec);
              // Give adaptation room within bounded limit (up to 3 total swaps
              // on a model) without counting as temporary server retry.
              modelAttemptsDone = 0;
              if (adaptedParams.length >= 3) {
                lastFailureKind = GeminiFailureKind.modelSpecific;
                break;
              }
              continue;
            }

            // Cannot adapt 400 further on this model -> skip to next model
            lastFailureKind = GeminiFailureKind.modelSpecific;
            final rec = GeminiAttemptRecord(
              modelId: activeModel,
              attemptNumber: modelAttemptsDone,
              modelPosition: modelPosition,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              httpStatusCode: 400,
              failureKind: GeminiFailureKind.modelSpecific,
              reason: apiMsg ?? 'Incompatible request (HTTP 400)',
              durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
              usedAudio: usedAudioNow,
              validationPassed: false,
              adaptedParameters: List<String>.from(adaptedParams),
            );
            attempts.add(rec);
            onAttemptCompleted?.call(rec);
            break;
          }

          // Case D: HTTP 404 (or model-specific 403) -> skip immediately +
          // optionally discover live models once!
          if (response.statusCode == 404 || response.statusCode == 403) {
            attemptWatch.stop();
            lastFailureKind = GeminiFailureKind.modelSpecific;
            final rec = GeminiAttemptRecord(
              modelId: activeModel,
              attemptNumber: modelAttemptsDone,
              modelPosition: modelPosition,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              httpStatusCode: response.statusCode,
              failureKind: GeminiFailureKind.modelSpecific,
              reason: apiMsg ?? 'Model unavailable (HTTP ${response.statusCode})',
              durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
              usedAudio: usedAudioNow,
              validationPassed: false,
              adaptedParameters: List<String>.from(adaptedParams),
            );
            attempts.add(rec);
            onAttemptCompleted?.call(rec);

            if (response.statusCode == 404 &&
                autoFallbackEnabled &&
                enableModelDiscovery &&
                !discoveryAttempted) {
              discoveryAttempted = true;
              try {
                final discovered = await fetchAvailableModels(
                  apiKey: trimmedKey,
                  client: httpClient,
                );
                if (discovered.isNotEmpty) {
                  // Rebuild upcoming un-tried candidates prioritizing live
                  // sorted discovered models first, then remaining static
                  // fallbacks, preserving strict deduplication.
                  final remainingStatic = candidateQueue.sublist(queuePos + 1);
                  final rebuilt = candidateQueue.sublist(0, queuePos + 1);
                  final seen = rebuilt.toSet();
                  void addUnique(String id) {
                    if (!triedModels.contains(id) &&
                        !seen.contains(id) &&
                        isEligibleGeminiModel(id)) {
                      rebuilt.add(id);
                      seen.add(id);
                    }
                  }

                  for (final d in discovered) {
                    addUnique(d);
                  }
                  for (final s in remainingStatic) {
                    addUnique(s);
                  }
                  candidateQueue
                    ..clear()
                    ..addAll(rebuilt);
                }
              } catch (_) {
                // Static fallback list remains ready if discovery fails.
              }
            }
            break;
          }

          // Case E: HTTP 429 -> intelligent classification (audio quota vs
          // model-specific rate limit vs global project quota)
          if (response.statusCode == 429) {
            attemptWatch.stop();
            if (_isGlobalProjectQuota429(apiMsg)) {
              lastFailureKind = GeminiFailureKind.rateLimitGlobal;
              final rec = GeminiAttemptRecord(
                modelId: activeModel,
                attemptNumber: modelAttemptsDone,
                modelPosition: modelPosition,
                totalEligibleModels:
                    math.min(candidateQueue.length, safeMaxModels),
                httpStatusCode: 429,
                failureKind: GeminiFailureKind.rateLimitGlobal,
                reason: apiMsg ?? 'Shared project quota exceeded (429)',
                durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
                usedAudio: usedAudioNow,
                validationPassed: false,
                adaptedParameters: List<String>.from(adaptedParams),
              );
              attempts.add(rec);
              onAttemptCompleted?.call(rec);

              overallWatch.stop();
              return GeminiProofreadResult(
                tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
                applied: false,
                fallbackReason:
                    'Gemini quota/rate limit (429); kept Groq + local polish. Tap Logs for details.',
                httpStatusCode: 429,
                errorDetail: apiMsg,
                retriedTextOnly: retriedTextOnly,
                durationSeconds: overallWatch.elapsedMilliseconds / 1000.0,
                attempts: List<GeminiAttemptRecord>.unmodifiable(attempts),
                finalFailureKind: GeminiFailureKind.rateLimitGlobal,
              );
            }

            // If inline audio was attached and we haven't retried text-only yet,
            // adapt once to text-only on the active model.
            if (usedAudioNow && !modelTriedTextOnlyFallback) {
              modelTriedTextOnlyFallback = true;
              retriedTextOnly = true;
              capabilities = capabilities.copyWith(includeAudio: false);
              adaptedParams.add('audio_to_text_only');
              final rec = GeminiAttemptRecord(
                modelId: activeModel,
                attemptNumber: modelAttemptsDone,
                modelPosition: modelPosition,
                totalEligibleModels:
                    math.min(candidateQueue.length, safeMaxModels),
                httpStatusCode: 429,
                failureKind: GeminiFailureKind.rateLimitModel,
                reason: apiMsg ?? 'Audio token 429; switching to text-only',
                durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
                usedAudio: true,
                validationPassed: false,
                adaptedParameters: List<String>.from(adaptedParams),
              );
              attempts.add(rec);
              onAttemptCompleted?.call(rec);
              continue;
            }

            lastFailureKind = GeminiFailureKind.rateLimitModel;
            final retryAfterDelay = _parseRetryAfter(response.headers);
            final rec = GeminiAttemptRecord(
              modelId: activeModel,
              attemptNumber: modelAttemptsDone,
              modelPosition: modelPosition,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              httpStatusCode: 429,
              failureKind: GeminiFailureKind.rateLimitModel,
              reason: apiMsg ?? 'Rate limited on $activeModel (429)',
              durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
              usedAudio: usedAudioNow,
              validationPassed: false,
              adaptedParameters: List<String>.from(adaptedParams),
            );
            attempts.add(rec);
            onAttemptCompleted?.call(rec);

            if (retryAfterDelay != null &&
                queuePos + 1 < candidateQueue.length &&
                triedModels.length < safeMaxModels) {
              final cancelledDuringWait = await _waitBackoff(
                delay: retryAfterDelay,
                cancellationToken: cancellationToken,
                delayFn: delayFn,
              );
              if (cancelledDuringWait) {
                return _cancelledResult(
                  tokens: tokens,
                  attempts: attempts,
                  overallWatch: overallWatch,
                );
              }
            }
            break;
          }

          // Case F: HTTP 5xx (500, 502, 503, 504) or unexpected status ->
          // retry once on temporary 5xx, then advance to next model.
          attemptWatch.stop();
          final isRetryable5xx = response.statusCode >= 500;
          attemptKind = isRetryable5xx
              ? GeminiFailureKind.temporary
              : GeminiFailureKind.modelSpecific;
          lastFailureKind = attemptKind;
          final rec = GeminiAttemptRecord(
            modelId: activeModel,
            attemptNumber: modelAttemptsDone,
            modelPosition: modelPosition,
            totalEligibleModels:
                math.min(candidateQueue.length, safeMaxModels),
            httpStatusCode: response.statusCode,
            failureKind: attemptKind,
            reason: apiMsg ?? 'HTTP ${response.statusCode}',
            durationSeconds: attemptWatch.elapsedMilliseconds / 1000.0,
            usedAudio: usedAudioNow,
            validationPassed: false,
            adaptedParameters: List<String>.from(adaptedParams),
          );
          attempts.add(rec);
          onAttemptCompleted?.call(rec);

          if (isRetryable5xx &&
              tempRetriesUsed < 1 &&
              modelAttemptsDone < safeMaxAttemptsPerModel) {
            tempRetriesUsed++;
            final cancelledDuringWait = await _waitBackoff(
              delay: _computeRetryDelay(tempRetriesUsed),
              cancellationToken: cancellationToken,
              delayFn: delayFn,
            );
            if (cancelledDuringWait) {
              return _cancelledResult(
                tokens: tokens,
                attempts: attempts,
                overallWatch: overallWatch,
              );
            }
            continue;
          }
          break;
        }

        // Notify UI cleanly when moving from primary model to a fallback model
        final hasMoreModels = (queuePos + 1 < candidateQueue.length) &&
            (triedModels.length < safeMaxModels);
        if (isPrimary && hasMoreModels) {
          onProgress?.call(
            GeminiFallbackProgress(
              currentModel: candidateQueue[queuePos + 1],
              attemptNumber: 1,
              modelPosition: modelPosition + 1,
              totalEligibleModels:
                  math.min(candidateQueue.length, safeMaxModels),
              isPrimary: false,
              isFallbackSwitch: true,
              messageEn:
                  'Primary model did not respond, trying another model...',
              messageAr:
                  'الموديل الأساسي لم يستجب، جاري تجربة موديل آخر...',
            ),
          );
        }
      }

      overallWatch.stop();
      final elapsedSec = overallWatch.elapsedMilliseconds / 1000.0;
      final String fallbackReason;
      if (lastValidationReason != null) {
        fallbackReason =
            'Gemini output count mismatch ($lastValidationReason); safely kept original timestamps.';
      } else if (lastHttpCode == 429) {
        fallbackReason =
            'Gemini quota/rate limit (429); kept Groq + local polish. Tap Logs for details.';
      } else if (lastHttpCode != null) {
        fallbackReason =
            'Gemini unavailable ($lastHttpCode); using raw Groq + local polish.';
      } else {
        fallbackReason = 'Gemini timed out; using raw Groq + local polish.';
      }

      return GeminiProofreadResult(
        tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
        applied: false,
        fallbackReason: fallbackReason,
        httpStatusCode: lastHttpCode,
        errorDetail: lastErrorDetail,
        retriedTextOnly: retriedTextOnly,
        durationSeconds: elapsedSec,
        attempts: List<GeminiAttemptRecord>.unmodifiable(attempts),
        finalFailureKind: lastFailureKind == GeminiFailureKind.none
            ? GeminiFailureKind.temporary
            : lastFailureKind,
      );
    } on TimeoutException {
      overallWatch.stop();
      return GeminiProofreadResult(
        tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
        applied: false,
        fallbackReason: 'Gemini timed out; using raw Groq + local polish.',
        durationSeconds: overallWatch.elapsedMilliseconds / 1000.0,
        attempts: List<GeminiAttemptRecord>.unmodifiable(attempts),
        finalFailureKind: GeminiFailureKind.temporary,
      );
    } catch (e) {
      overallWatch.stop();
      return GeminiProofreadResult(
        tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
        applied: false,
        fallbackReason:
            'Gemini proofreading skipped; using raw Groq + local polish.',
        errorDetail: e.toString(),
        durationSeconds: overallWatch.elapsedMilliseconds / 1000.0,
        attempts: List<GeminiAttemptRecord>.unmodifiable(attempts),
        finalFailureKind: GeminiFailureKind.temporary,
      );
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  GeminiProofreadResult _cancelledResult({
    required List<WordToken> tokens,
    required List<GeminiAttemptRecord> attempts,
    required Stopwatch overallWatch,
  }) {
    overallWatch.stop();
    return GeminiProofreadResult(
      tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
      applied: false,
      cancelled: true,
      finalFailureKind: GeminiFailureKind.cancelled,
      fallbackReason:
          'Gemini proofreading cancelled; kept original Groq transcript.',
      durationSeconds: overallWatch.elapsedMilliseconds / 1000.0,
      attempts: List<GeminiAttemptRecord>.unmodifiable(attempts),
    );
  }

  static bool _isGlobalPermanentError(int statusCode, String? msg) {
    if (statusCode == 401) return true;
    final lower = (msg ?? '').toLowerCase();
    if (lower.contains('api key not valid') ||
        lower.contains('api_key_invalid') ||
        lower.contains('invalid api key') ||
        lower.contains('api has not been used') ||
        lower.contains('service_disabled') ||
        lower.contains('account suspended') ||
        lower.contains('billing account') ||
        lower.contains('billing is disabled')) {
      return true;
    }
    if (statusCode == 403) {
      // Allow model-specific access restrictions to fail over to another model,
      // while aborting global permission/API-key errors immediately.
      final modelSpecific = lower.contains('model') ||
          lower.contains('not found') ||
          lower.contains('preview');
      if (!modelSpecific &&
          (lower.contains('permission') ||
              lower.contains('forbidden') ||
              lower.contains('disabled') ||
              lower.contains('api key'))) {
        return true;
      }
    }
    return false;
  }

  static bool _isGlobalProjectQuota429(String? msg) {
    final lower = (msg ?? '').toLowerCase();
    return lower.contains('project quota') ||
        lower.contains('quota exceeded for project') ||
        lower.contains('daily quota exceeded') ||
        lower.contains('free_tier_requests') && lower.contains('project') ||
        lower.contains('billing quota');
  }

  static Duration? _parseRetryAfter(Map<String, String> headers) {
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == 'retry-after') {
        final secs = int.tryParse(entry.value.trim());
        if (secs != null && secs > 0) {
          return Duration(seconds: secs.clamp(1, 5));
        }
      }
    }
    return null;
  }

  static Duration _computeRetryDelay(int retryAttempt) {
    final expMs = math.min(3000, 350 * (1 << (retryAttempt - 1)));
    final jitterMs = math.Random().nextInt(180);
    return Duration(milliseconds: expMs + jitterMs);
  }

  Future<bool> _waitBackoff({
    required Duration delay,
    GeminiCancellationToken? cancellationToken,
    Future<void> Function(Duration)? delayFn,
  }) async {
    if (cancellationToken?.isCancelled ?? false) return true;
    if (delayFn != null) {
      await delayFn(delay);
      return cancellationToken?.isCancelled ?? false;
    }
    const stepMs = 100;
    var remainingMs = delay.inMilliseconds;
    while (remainingMs > 0) {
      if (cancellationToken?.isCancelled ?? false) return true;
      final chunk = math.min(stepMs, remainingMs);
      await Future<void>.delayed(Duration(milliseconds: chunk));
      remainingMs -= chunk;
    }
    return cancellationToken?.isCancelled ?? false;
  }

  static ({_ModelRequestCapabilities? next, String? adaptationLabel})
      _adaptCapabilitiesOn400(
    _ModelRequestCapabilities current,
    String? apiMsg, {
    required bool hasAudioAvailable,
  }) {
    final lower = (apiMsg ?? '').toLowerCase();
    if (current.includeAudio &&
        hasAudioAvailable &&
        (lower.contains('audio') ||
            lower.contains('inlinedata') ||
            lower.contains('inline_data') ||
            lower.contains('mime') ||
            lower.contains('modality') ||
            lower.contains('multimodal'))) {
      return (
        next: current.copyWith(includeAudio: false),
        adaptationLabel: 'audio_to_text_only',
      );
    }
    if (current.includeThinkingConfig && lower.contains('thinking')) {
      return (
        next: current.copyWith(includeThinkingConfig: false),
        adaptationLabel: 'dropped_thinkingConfig',
      );
    }
    if (current.includeResponseSchema && lower.contains('schema')) {
      return (
        next: current.copyWith(includeResponseSchema: false),
        adaptationLabel: 'dropped_responseSchema',
      );
    }
    if (current.maxOutputTokens > 8192 &&
        (lower.contains('maxoutputtokens') || lower.contains('max_output'))) {
      return (
        next: current.copyWith(maxOutputTokens: 8192),
        adaptationLabel: 'reduced_maxOutputTokens',
      );
    }
    // Generic progressive relaxation fallback when HTTP 400 reason isn't explicit.
    if (current.includeThinkingConfig) {
      return (
        next: current.copyWith(includeThinkingConfig: false),
        adaptationLabel: 'dropped_thinkingConfig',
      );
    }
    if (current.includeResponseSchema) {
      return (
        next: current.copyWith(includeResponseSchema: false),
        adaptationLabel: 'dropped_responseSchema',
      );
    }
    if (current.includeAudio && hasAudioAvailable) {
      return (
        next: current.copyWith(includeAudio: false),
        adaptationLabel: 'audio_to_text_only',
      );
    }
    return (next: null, adaptationLabel: null);
  }

  Future<List<Map<String, dynamic>>> _buildUserParts({
    required List<WordToken> tokens,
    required String? audioMp3Path,
    List<String> vocabularyHints = const [],
  }) async {
    final indexedPayload = tokens
        .map((t) => <String, dynamic>{'i': t.index, 'w': t.text})
        .toList(growable: false);

    final parts = <Map<String, dynamic>>[
      if (vocabularyHints.isNotEmpty)
        {
          'text': 'Brand/shop terms (use exact spelling if heard): '
              '${vocabularyHints.take(25).join(', ')}',
        },
      {'text': jsonEncode(indexedPayload)},
    ];

    if (audioMp3Path != null && audioMp3Path.isNotEmpty) {
      try {
        final audioFile = File(audioMp3Path);
        if (await audioFile.exists()) {
          final size = await audioFile.length();
          if (size > 0 && size <= _maxInlineAudioBytes) {
            final bytes = await audioFile.readAsBytes();
            parts.add({
              'inlineData': {
                'mimeType': 'audio/mpeg',
                'data': base64Encode(bytes),
              },
            });
          }
        }
      } catch (_) {
        // Proceed with text-only tokens if audio file cannot be read.
      }
    }

    return parts;
  }

  Future<http.Response> _postGenerateContentWithCaps({
    required http.Client httpClient,
    required String apiKey,
    required String modelId,
    required List<Map<String, dynamic>> userParts,
    required Duration timeout,
    required _ModelRequestCapabilities capabilities,
  }) {
    final endpoint = Uri.parse('$_baseModelsUrl/$modelId:generateContent');
    final generationConfig = <String, dynamic>{
      'responseMimeType': 'application/json',
      'temperature': 0.1,
      'maxOutputTokens': capabilities.maxOutputTokens,
      if (capabilities.includeThinkingConfig)
        'thinkingConfig': <String, dynamic>{
          'thinkingLevel': 'MINIMAL',
        },
      if (capabilities.includeResponseSchema)
        'responseSchema': <String, dynamic>{
          'type': 'ARRAY',
          'items': <String, dynamic>{
            'type': 'OBJECT',
            'properties': <String, dynamic>{
              'i': <String, dynamic>{'type': 'INTEGER'},
              'w': <String, dynamic>{'type': 'STRING'},
            },
            'required': <String>['i', 'w'],
          },
        },
    };
    final requestBody = jsonEncode(<String, dynamic>{
      'systemInstruction': <String, dynamic>{
        'parts': <Map<String, String>>[
          {'text': _systemPrompt},
        ],
      },
      'contents': <Map<String, dynamic>>[
        {
          'role': 'user',
          'parts': userParts,
        },
      ],
      'generationConfig': generationConfig,
    });

    return httpClient
        .post(
          endpoint,
          headers: <String, String>{
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey,
          },
          body: requestBody,
        )
        .timeout(timeout);
  }

  static dynamic _tryDecodeJson(String source) {
    try {
      return jsonDecode(source);
    } catch (_) {
      return null;
    }
  }

  static String? _extractCandidateText(dynamic envelope) {
    if (envelope is! Map) return null;
    final candidates = envelope['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;
    final first = candidates.first;
    if (first is! Map) return null;
    final content = first['content'];
    if (content is! Map) return null;
    final parts = content['parts'];
    if (parts is! List || parts.isEmpty) return null;

    String? fallbackText;
    String? nonThoughtText;
    for (final part in parts) {
      if (part is! Map) continue;
      final rawText = part['text'];
      if (rawText is! String || rawText.trim().isEmpty) continue;
      fallbackText = rawText;
      if (part['thought'] != true) {
        nonThoughtText = rawText;
      }
    }
    return nonThoughtText ?? fallbackText;
  }

  /// Validates and merges a Gemini response string with explicit diagnostic
  /// failure reasons, enforcing structure, unique valid indices, >= 70%
  /// coverage, and commercial price/quantity integrity.
  static ({List<WordToken>? tokens, String? failureReason})
      validateGeminiResponse(
    List<WordToken> original,
    String responseText, {
    bool usedAudio = false,
  }) {
    if (original.isEmpty) {
      return (tokens: original, failureReason: null);
    }

    final cleaned = _stripMarkdownCodeFences(responseText.trim());
    if (cleaned.isEmpty) {
      return (tokens: null, failureReason: 'empty response');
    }

    dynamic decoded = _tryDecodeJsonList(cleaned);
    if (decoded == null) {
      final firstBracket = cleaned.indexOf('[');
      final lastBracket = cleaned.lastIndexOf(']');
      if (firstBracket != -1 && lastBracket > firstBracket) {
        decoded = _tryDecodeJsonList(
          cleaned.substring(firstBracket, lastBracket + 1),
        );
      }
    }

    if (decoded is! List || decoded.isEmpty) {
      return (tokens: null, failureReason: 'malformed JSON array');
    }

    final tokenByIndex = <int, WordToken>{for (final t in original) t.index: t};
    final correctedByIndex = <int, String>{};
    var outOfRangeCount = 0;
    var duplicateCount = 0;

    for (final item in decoded) {
      if (item is! Map) {
        return (tokens: null, failureReason: 'invalid item schema');
      }
      final rawIndex = item['i'];
      if (rawIndex is! num) {
        return (tokens: null, failureReason: 'missing integer index');
      }
      final idx = rawIndex.toInt();
      if (rawIndex != idx) {
        return (tokens: null, failureReason: 'non-integer word index');
      }
      if (idx < 0) {
        return (tokens: null, failureReason: 'negative word index ($idx)');
      }
      final rawWord = item['w'];
      if (rawWord is! String) {
        return (tokens: null, failureReason: 'missing word string at $idx');
      }
      if (!tokenByIndex.containsKey(idx)) {
        outOfRangeCount++;
        continue;
      }
      if (correctedByIndex.containsKey(idx)) {
        duplicateCount++;
        if (duplicateCount > 1) {
          return (tokens: null, failureReason: 'duplicate word index ($idx)');
        }
      }
      final trimmed = rawWord.replaceAll('_', ' ').trim();
      if (trimmed.isEmpty) {
        return (tokens: null, failureReason: 'empty word at index $idx');
      }
      // Guard against runaway hallucinations stuffed into a single timed slot.
      if (trimmed.split(RegExp(r'\s+')).length > 4) {
        return (
          tokens: null,
          failureReason: 'hallucinated multi-word expansion at index $idx',
        );
      }
      correctedByIndex[idx] = trimmed;
    }

    if (outOfRangeCount > 1 ||
        (outOfRangeCount > 0 && correctedByIndex.isEmpty)) {
      return (
        tokens: null,
        failureReason: 'out-of-range word indices ($outOfRangeCount)',
      );
    }

    // Require at least 70% index coverage so truncated/corrupt responses still
    // trigger fallback, while minor single-word omissions merge cleanly.
    if (correctedByIndex.length * 10 < original.length * 7) {
      return (
        tokens: null,
        failureReason:
            'insufficient coverage (${correctedByIndex.length}/${original.length})',
      );
    }

    // Commercial safeguard: preserve numeric prices and quantities without
    // silent erasure or text-only number fabrication.
    for (final token in original) {
      final candidate = correctedByIndex[token.index];
      if (candidate == null) continue;
      final origDigits = _extractNormalizedDigitGroups(token.text);
      if (origDigits.isEmpty) continue;
      final candDigits = _extractNormalizedDigitGroups(candidate);
      if (candDigits.isEmpty) {
        return (
          tokens: null,
          failureReason:
              'corrupted numeric token at ${token.index}: "${token.text}" -> "$candidate"',
        );
      }
      if (!usedAudio && origDigits != candDigits) {
        return (
          tokens: null,
          failureReason:
              'silent numeric modification without audio at ${token.index}: "${token.text}" -> "$candidate"',
        );
      }
    }

    final result = <WordToken>[];
    for (final token in original) {
      final candidate = correctedByIndex[token.index];
      final normalized = candidate == null
          ? EgyptianDialectNormalizer.normalizeWordText(token.text)
          : EgyptianDialectNormalizer.normalizeWordText(candidate);
      result.add(token.copyWith(text: normalized));
    }

    return (tokens: result, failureReason: null);
  }

  /// Convenience wrapper preserving the static API signature for existing callers.
  static List<WordToken>? applyGeminiResponse(
    List<WordToken> original,
    String responseText,
  ) {
    return validateGeminiResponse(original, responseText).tokens;
  }

  static String _extractNormalizedDigitGroups(String input) {
    final ascii = EgyptianDialectNormalizer.convertNumerals(
      input,
      // Convert Arabic-Indic digits to ASCII so '١٢٠٠' compares equal to '1200'
      // ignore: avoid_redundant_argument_values
      NumeralStyle.western,
    );
    return RegExp(r'\d+(?:[.,]\d+)?').allMatches(ascii).map((m) => m.group(0)!).join('|');
  }

  static List<dynamic>? _tryDecodeJsonList(String source) {
    try {
      final decoded = jsonDecode(source);
      return decoded is List ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String? _extractApiErrorMessage(List<int> bodyBytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bodyBytes));
      if (decoded is Map) {
        final err = decoded['error'];
        if (err is Map && err['message'] != null) {
          final msg = err['message'].toString().trim();
          return msg.length > 240 ? '${msg.substring(0, 240)}...' : msg;
        }
      }
    } catch (_) {
      // Ignore parse failures and fall back to raw body snippet below.
    }
    try {
      final raw = utf8.decode(bodyBytes, allowMalformed: true).trim();
      if (raw.isNotEmpty) {
        return raw.length > 240 ? '${raw.substring(0, 240)}...' : raw;
      }
    } catch (_) {}
    return null;
  }

  static String _stripMarkdownCodeFences(String text) {
    if (!text.startsWith('```')) return text;
    final lines = text.split('\n');
    if (lines.length >= 2 && lines.last.trim().startsWith('```')) {
      return lines.sublist(1, lines.length - 1).join('\n').trim();
    }
    return text;
  }
}
