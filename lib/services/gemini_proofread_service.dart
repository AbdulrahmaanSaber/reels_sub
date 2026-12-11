import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:reels_sub/services/settings_service.dart';

/// Result of Stage 2 Egyptian Arabic proofreading via Gemini.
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
  });

  final List<WordToken> tokens;
  final bool applied;
  final String? fallbackReason;
  final String? resolvedModelId;
  final int? httpStatusCode;
  final String? errorDetail;
  final bool retriedTextOnly;
  final double? durationSeconds;
}

/// Stage 2 proofreading service using Gemini JSON mode to fix Egyptian Arabic
/// typos, colloquial phrasing, weights, and prices without ever shifting word
/// timestamps. Supports dynamic model listing, direct inline MP3 audio context,
/// and automatic 404 model self-healing.
class GeminiProofreadService {
  static const String _baseModelsUrl =
      'https://generativelanguage.googleapis.com/v1beta/models';

  static const int _maxInlineAudioBytes = 12 * 1024 * 1024;

  static const String _systemPrompt = '''
You are an expert Egyptian Arabic (مصري عامي) Reels subtitle proofreader.
You will receive a JSON array of indexed word tokens: [{"i": 0, "w": "..."}, ...].
If an audio clip is also attached, listen carefully to the speaker's Egyptian Arabic words, weights, and prices to resolve noisy or misheard words.

Rules:
1. Fix Egyptian Arabic dialect typos, colloquial spelling, weights, and prices (for example: "كيلو بـ800", "1300 جنيه", "النهاردة", "عشان", "برضو", "5 أجواز", "وراك").
2. Use Western digits (0123456789) for numbers and prices.
3. STRICTLY preserve the EXACT same array length and exact index "i" for every single item.
4. Do NOT add, merge, split, or delete any array items so word timestamps never drift.
5. If a word is already correct, return it unchanged.
6. Return ONLY a JSON array of objects with keys "i" (integer) and "w" (string).
''';

  /// Queries Google AI Studio `v1beta/models` for active `generateContent`
  /// Gemini text/multimodal models, sorted with newest Flash models first.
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
        if (!id.startsWith('gemini-')) continue;
        if (id.contains('embedding') ||
            id.contains('-tts') ||
            id.contains('-image') ||
            id.contains('robotics') ||
            id.contains('computer-use')) {
          continue;
        }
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
    var score = 0;
    if (id.contains('flash')) score += 100;
    if (id.contains('lite')) score += 10;
    if (id.contains('pro')) score += 40;
    if (id.contains('exp') || id.contains('preview')) score -= 5;
    final verMatch = RegExp(r'gemini-(\d+(?:\.\d+)?)').firstMatch(id);
    if (verMatch != null) {
      final ver = double.tryParse(verMatch.group(1)!) ?? 0.0;
      score += (ver * 20).round();
    }
    return score;
  }

  Future<GeminiProofreadResult> proofread({
    required List<WordToken> tokens,
    required String apiKey,
    String modelId = SettingsService.defaultGeminiModel,
    String? audioMp3Path,
    http.Client? client,
    Duration timeout = const Duration(seconds: 60),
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
      );
    }

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    final stopwatch = Stopwatch()..start();

    try {
      var activeModel = _sanitizeModelId(modelId);
      final userParts = await _buildUserParts(
        tokens: tokens,
        audioMp3Path: audioMp3Path,
      );
      final hadInlineAudio = userParts.length > 1;
      var retriedTextOnly = false;

      var response = await _postGenerateContent(
        httpClient: httpClient,
        apiKey: trimmedKey,
        modelId: activeModel,
        userParts: userParts,
        timeout: timeout,
      );

      var resolvedModel = activeModel;

      // Retry without responseSchema if the selected model rejects structured schema (HTTP 400).
      if (response.statusCode == 400) {
        response = await _postGenerateContent(
          httpClient: httpClient,
          apiKey: trimmedKey,
          modelId: activeModel,
          userParts: userParts,
          timeout: timeout,
          includeSchema: false,
        );
      }

      // Self-heal on 404: discover available models and retry once.
      if (response.statusCode == 404) {
        try {
          final available = await fetchAvailableModels(
            apiKey: trimmedKey,
            client: httpClient,
          );
          final replacement = available.firstWhere(
            (m) => m != activeModel,
            orElse: () => '',
          );
          if (replacement.isNotEmpty) {
            resolvedModel = replacement;
            activeModel = replacement;
            response = await _postGenerateContent(
              httpClient: httpClient,
              apiKey: trimmedKey,
              modelId: replacement,
              userParts: userParts,
              timeout: timeout,
            );
            if (response.statusCode == 400) {
              response = await _postGenerateContent(
                httpClient: httpClient,
                apiKey: trimmedKey,
                modelId: replacement,
                userParts: userParts,
                timeout: timeout,
                includeSchema: false,
              );
            }
          }
        } catch (_) {
          // Keep original 404 response for graceful fallback below.
        }
      }

      // Smart 429 fallback: inline MP3 consumes large audio token quotas; retry
      // once with lightweight text-only tokens when 429 hits with audio attached.
      if (response.statusCode == 429 && hadInlineAudio) {
        retriedTextOnly = true;
        final textOnlyParts = await _buildUserParts(
          tokens: tokens,
          audioMp3Path: null,
        );
        response = await _postGenerateContent(
          httpClient: httpClient,
          apiKey: trimmedKey,
          modelId: activeModel,
          userParts: textOnlyParts,
          timeout: timeout,
        );
      }

      stopwatch.stop();
      final elapsedSec = stopwatch.elapsedMilliseconds / 1000.0;

      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = _extractApiErrorMessage(response.bodyBytes);
        final reason = response.statusCode == 429
            ? 'Gemini quota/rate limit (429); kept Groq + local polish. Tap Logs for details.'
            : 'Gemini unavailable (${response.statusCode}); using raw Groq + local polish.';
        return GeminiProofreadResult(
          tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
          applied: false,
          fallbackReason: reason,
          httpStatusCode: response.statusCode,
          errorDetail: detail,
          retriedTextOnly: retriedTextOnly,
          durationSeconds: elapsedSec,
        );
      }

      final envelope = jsonDecode(utf8.decode(response.bodyBytes));
      final candidateText = _extractCandidateText(envelope);
      if (candidateText == null || candidateText.trim().isEmpty) {
        return GeminiProofreadResult(
          tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
          applied: false,
          fallbackReason:
              'Gemini returned empty content; using raw Groq + local polish.',
          httpStatusCode: response.statusCode,
          retriedTextOnly: retriedTextOnly,
          durationSeconds: elapsedSec,
        );
      }

      final updated = applyGeminiResponse(tokens, candidateText);
      if (updated == null) {
        return GeminiProofreadResult(
          tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
          applied: false,
          fallbackReason:
              'Gemini output count mismatch; safely kept original timestamps.',
          httpStatusCode: response.statusCode,
          retriedTextOnly: retriedTextOnly,
          durationSeconds: elapsedSec,
        );
      }

      return GeminiProofreadResult(
        tokens: updated,
        applied: true,
        resolvedModelId: resolvedModel,
        httpStatusCode: response.statusCode,
        retriedTextOnly: retriedTextOnly,
        durationSeconds: elapsedSec,
      );
    } on TimeoutException {
      stopwatch.stop();
      return GeminiProofreadResult(
        tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
        applied: false,
        fallbackReason: 'Gemini timed out; using raw Groq + local polish.',
        durationSeconds: stopwatch.elapsedMilliseconds / 1000.0,
      );
    } catch (e) {
      stopwatch.stop();
      return GeminiProofreadResult(
        tokens: EgyptianDialectNormalizer.normalizeTokens(tokens),
        applied: false,
        fallbackReason: 'Gemini proofreading skipped; using raw Groq + local polish.',
        errorDetail: e.toString(),
        durationSeconds: stopwatch.elapsedMilliseconds / 1000.0,
      );
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  static String _sanitizeModelId(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return SettingsService.defaultGeminiModel;
    return trimmed.startsWith('models/')
        ? trimmed.substring('models/'.length)
        : trimmed;
  }

  Future<List<Map<String, dynamic>>> _buildUserParts({
    required List<WordToken> tokens,
    required String? audioMp3Path,
  }) async {
    final indexedPayload = tokens
        .map((t) => <String, dynamic>{'i': t.index, 'w': t.text})
        .toList(growable: false);

    final parts = <Map<String, dynamic>>[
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

  Future<http.Response> _postGenerateContent({
    required http.Client httpClient,
    required String apiKey,
    required String modelId,
    required List<Map<String, dynamic>> userParts,
    required Duration timeout,
    bool includeSchema = true,
  }) {
    final endpoint = Uri.parse('$_baseModelsUrl/$modelId:generateContent');
    final generationConfig = <String, dynamic>{
      'responseMimeType': 'application/json',
      'temperature': 0.1,
      'maxOutputTokens': 8192,
      if (includeSchema)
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

  /// Validates that Gemini returned an index-mapped JSON array covering at least
  /// 70% of [original] tokens and merges corrected `"w"` values back onto
  /// [original] by index `i` without altering timestamps or line-break flags.
  /// Any omitted indices safely retain locally normalized original text.
  /// Returns `null` if validation fails.
  static List<WordToken>? applyGeminiResponse(
    List<WordToken> original,
    String responseText,
  ) {
    if (original.isEmpty) return original;

    final cleaned = _stripMarkdownCodeFences(responseText.trim());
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
      return null;
    }

    final validIndices = <int>{for (final t in original) t.index};
    final correctedByIndex = <int, String>{};
    for (final item in decoded) {
      if (item is! Map) continue;
      final rawIndex = item['i'];
      if (rawIndex is! num) continue;
      final idx = rawIndex.toInt();
      if (rawIndex != idx || !validIndices.contains(idx)) continue;
      final rawWord = item['w'];
      if (rawWord is! String) continue;
      final trimmed = rawWord.trim();
      if (trimmed.isEmpty) continue;
      correctedByIndex[idx] = trimmed;
    }

    // Require at least 70% index coverage so truncated/corrupt responses still
    // trigger fallback, while minor single-word omissions merge cleanly.
    if (correctedByIndex.length * 10 < original.length * 7) {
      return null;
    }

    final result = <WordToken>[];
    for (final token in original) {
      final candidate = correctedByIndex[token.index];
      final normalized = candidate == null
          ? EgyptianDialectNormalizer.normalizeWordText(token.text)
          : EgyptianDialectNormalizer.normalizeWordText(candidate);
      result.add(token.copyWith(text: normalized));
    }

    return result;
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
