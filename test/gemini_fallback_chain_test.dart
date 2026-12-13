import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reels_sub/models/gemini_fallback_models.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/gemini_proofread_service.dart';
import 'package:reels_sub/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _okGeminiResponse(List<Map<String, dynamic>> items) {
  final payload = {
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': jsonEncode(items)},
          ],
        },
      },
    ],
  };
  return http.Response.bytes(
    utf8.encode(jsonEncode(payload)),
    200,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

String _modelFromRequest(http.Request req) {
  final segs = req.url.pathSegments;
  for (final seg in segs) {
    if (seg.endsWith(':generateContent')) {
      return seg.replaceAll(':generateContent', '');
    }
  }
  return '';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const rawTokens = [
    WordToken(index: 0, text: 'كيلو', start: 0.1, end: 0.5),
    WordToken(
      index: 1,
      text: 'البنية',
      start: 0.5,
      end: 0.9,
      startsNewLine: true,
    ),
    WordToken(index: 2, text: '١٥٠', start: 0.9, end: 1.4),
    WordToken(index: 3, text: 'جنيه', start: 1.4, end: 1.9),
  ];

  final validCorrected = [
    {'i': 0, 'w': 'كيلو'},
    {'i': 1, 'w': 'البانيه'},
    {'i': 2, 'w': '150'},
    {'i': 3, 'w': 'جنيه'},
  ];

  Future<void> noDelay(Duration _) async {}

  group('Gemini Multi-Model Automatic Fallback Chain', () {
    test('1. Primary model succeeds immediately without touching fallbacks', () async {
      final called = <String>[];
      final client = MockClient((req) async {
        called.add(_modelFromRequest(req));
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash', 'gemini-3.5-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(called, ['gemini-3.5-flash-lite']);
      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.5-flash-lite');
      expect(res.usedFallbackModel, isFalse);
      expect(res.attempts.length, 1);
      expect(res.attempts.first.validationPassed, isTrue);
    });

    test('2. Primary HTTP 404 skips immediately to fallback without retry and succeeds', () async {
      final called = <String>[];
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        called.add(m);
        if (m == 'gemini-primary-404') {
          return http.Response('{"error":{"message":"not found"}}', 404);
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-primary-404',
        fallbackModels: const ['gemini-3.6-flash', 'gemini-3.5-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(called, ['gemini-primary-404', 'gemini-3.6-flash']);
      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.6-flash');
      expect(res.usedFallbackModel, isTrue);
      expect(res.attempts.first.failureKind, GeminiFailureKind.modelSpecific);
    });

    test('3. Primary HTTP 503 retries once, then falls back and succeeds', () async {
      final called = <String>[];
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        called.add(m);
        if (m == 'gemini-3.5-flash-lite') {
          return http.Response('{"error":{"message":"overloaded"}}', 503);
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(called, [
        'gemini-3.5-flash-lite',
        'gemini-3.5-flash-lite',
        'gemini-3.6-flash',
      ]);
      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.6-flash');
      expect(res.attempts[0].failureKind, GeminiFailureKind.temporary);
      expect(res.attempts[1].failureKind, GeminiFailureKind.temporary);
      expect(res.attempts[2].validationPassed, isTrue);
    });

    test('4. Primary TimeoutException retries once, then fallback succeeds', () async {
      final called = <String>[];
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        called.add(m);
        if (m == 'gemini-3.5-flash-lite') {
          throw TimeoutException('timed out');
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.5-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(called, [
        'gemini-3.5-flash-lite',
        'gemini-3.5-flash-lite',
        'gemini-3.5-flash',
      ]);
      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.5-flash');
    });

    test('5. HTTP 429 model quota respects Retry-After & falls back; global project quota aborts', () async {
      final waits = <Duration>[];
      final called = <String>[];
      final modelLimitClient = MockClient((req) async {
        final m = _modelFromRequest(req);
        called.add(m);
        if (m == 'gemini-3.5-flash-lite') {
          return http.Response(
            '{"error":{"code":429,"message":"Model quota limit reached"}}',
            429,
            headers: const {'retry-after': '2'},
          );
        }
        return _okGeminiResponse(validCorrected);
      });

      final res1 = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash'],
        enableModelDiscovery: false,
        delayFn: (d) async => waits.add(d),
        client: modelLimitClient,
      );

      expect(called, ['gemini-3.5-flash-lite', 'gemini-3.6-flash']);
      expect(waits, [const Duration(seconds: 2)]);
      expect(res1.applied, isTrue);
      expect(res1.resolvedModelId, 'gemini-3.6-flash');

      // Shared global project quota stops immediately without wasting calls
      var globalCalls = 0;
      final globalClient = MockClient((_) async {
        globalCalls++;
        return http.Response(
          '{"error":{"code":429,"message":"Daily quota exceeded for project 123"}}',
          429,
        );
      });

      final res2 = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash', 'gemini-3.5-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: globalClient,
      );

      expect(globalCalls, 1);
      expect(res2.applied, isFalse);
      expect(res2.finalFailureKind, GeminiFailureKind.rateLimitGlobal);
    });

    test('6. Primary empty output falls back and succeeds', () async {
      final called = <String>[];
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        called.add(m);
        if (m == 'gemini-3.5-flash-lite') {
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': '   '},
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.6-flash');
    });

    test('7. Primary malformed JSON triggers fallback and succeeds', () async {
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        if (m == 'gemini-3.5-flash-lite') {
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'not-json{{{broken'},
                    ],
                  },
                },
              ],
            }),
            200,
          );
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.6-flash');
    });

    test('8. Primary duplicate or negative/invalid word indices trigger fallback', () async {
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        if (m == 'gemini-3.5-flash-lite') {
          return _okGeminiResponse([
            {'i': 0, 'w': 'كيلو'},
            {'i': 0, 'w': 'البانيه'}, // repeated duplicate indices + low coverage
            {'i': 0, 'w': '150'},
            {'i': 3, 'w': 'جنيه'},
          ]);
        }
        if (m == 'gemini-3.6-flash') {
          return _okGeminiResponse([
            {'i': -1, 'w': 'كيلو'}, // negative index
            {'i': 1, 'w': 'البانيه'},
            {'i': 2, 'w': '150'},
            {'i': 3, 'w': 'جنيه'},
          ]);
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash', 'gemini-3.5-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.5-flash');
    });

    test('9. Primary insufficient coverage (<70%) fails validation and falls back', () async {
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        if (m == 'gemini-3.5-flash-lite') {
          // Only 2 of 4 = 50% (< 70%)
          return _okGeminiResponse([
            {'i': 0, 'w': 'كيلو'},
            {'i': 1, 'w': 'البانيه'},
          ]);
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.6-flash');
      expect(res.attempts.first.validationPassed, isFalse);
      expect(res.attempts.first.reason, contains('coverage'));
    });

    test('10. Third eligible model succeeds after first and second fail', () async {
      final called = <String>[];
      final progressNotes = <String>[];
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        called.add(m);
        if (m == 'gemini-m1') return http.Response('{"error":"nf"}', 404);
        if (m == 'gemini-m2') return http.Response('{"error":"nf"}', 404);
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-m1',
        fallbackModels: const ['gemini-m2', 'gemini-m3'],
        enableModelDiscovery: false,
        onProgress: (p) => progressNotes.add(p.messageAr),
        delayFn: noDelay,
        client: client,
      );

      expect(called, ['gemini-m1', 'gemini-m2', 'gemini-m3']);
      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-m3');
      expect(
        progressNotes,
        contains('الموديل الأساسي لم يستجب، جاري تجربة موديل آخر...'),
      );
    });

    test('11. All models fail capped at maxModels=4 and keep original transcript', () async {
      final triedModels = <String>{};
      final client = MockClient((req) async {
        triedModels.add(_modelFromRequest(req));
        return http.Response('{"error":{"message":"down"}}', 503);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-m1',
        fallbackModels: const [
          'gemini-m2',
          'gemini-m3',
          'gemini-m4',
          'gemini-m5',
          'gemini-m6',
        ],
        maxModels: 4,
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(triedModels.length, 4);
      expect(triedModels, {'gemini-m1', 'gemini-m2', 'gemini-m3', 'gemini-m4'});
      expect(res.applied, isFalse);
      expect(res.tokens.length, rawTokens.length);
      expect(res.attempts.length, 8); // 4 models * 2 attempts each
    });

    test('12. Invalid API key aborts immediately; model-specific 403 tries fallback', () async {
      var badKeyCalls = 0;
      final badKeyClient = MockClient((_) async {
        badKeyCalls++;
        return http.Response(
          '{"error":{"code":400,"message":"API key not valid. Please pass a valid API key."}}',
          400,
        );
      });

      final badKeyRes = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'invalid-key',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: badKeyClient,
      );

      expect(badKeyCalls, 1);
      expect(badKeyRes.applied, isFalse);
      expect(badKeyRes.finalFailureKind, GeminiFailureKind.permanentApi);

      // Model-specific 403 still falls back cleanly
      final called403 = <String>[];
      final model403Client = MockClient((req) async {
        final m = _modelFromRequest(req);
        called403.add(m);
        if (m == 'gemini-restricted-preview') {
          return http.Response(
            '{"error":{"code":403,"message":"Access to model gemini-restricted-preview is not enabled"}}',
            403,
          );
        }
        return _okGeminiResponse(validCorrected);
      });

      final ok403Res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'valid-key',
        modelId: 'gemini-restricted-preview',
        fallbackModels: const ['gemini-3.5-flash-lite'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: model403Client,
      );

      expect(called403, ['gemini-restricted-preview', 'gemini-3.5-flash-lite']);
      expect(ok403Res.applied, isTrue);
    });

    test('13. Duplicate model IDs (including models/ prefix and ineligible entries) are deduplicated', () async {
      final chain = GeminiProofreadService.buildCandidateChain(
        primaryModel: 'models/gemini-3.5-flash-lite',
        autoFallbackEnabled: true,
        fallbackModels: const [
          'gemini-3.5-flash-lite',
          'models/gemini-3.5-flash-lite',
          'gemini-embedding-001',
          'gemini-2.5-flash-tts',
          'gemini-3.6-flash',
          'gemini-3.6-flash',
        ],
        maxModels: 4,
      );

      expect(chain.first, 'gemini-3.5-flash-lite');
      expect(chain.toSet().length, chain.length);
      expect(chain, isNot(contains('gemini-embedding-001')));
      expect(chain, isNot(contains('gemini-2.5-flash-tts')));
      expect(chain[1], 'gemini-3.6-flash');

      // When autoFallbackEnabled == false, only primary model is included
      final disabledChain = GeminiProofreadService.buildCandidateChain(
        primaryModel: 'gemini-3.6-flash',
        autoFallbackEnabled: false,
      );
      expect(disabledChain, ['gemini-3.6-flash']);
    });

    test('14. Cancellation token stops the fallback chain mid-flight', () async {
      final cancelToken = GeminiCancellationToken();
      final called = <String>[];
      final client = MockClient((req) async {
        called.add(_modelFromRequest(req));
        cancelToken.cancel();
        return http.Response('{"error":"nf"}', 404);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-m1',
        fallbackModels: const ['gemini-m2', 'gemini-m3'],
        enableModelDiscovery: false,
        cancellationToken: cancelToken,
        delayFn: noDelay,
        client: client,
      );

      expect(called, ['gemini-m1']);
      expect(res.cancelled, isTrue);
      expect(res.applied, isFalse);
      expect(res.finalFailureKind, GeminiFailureKind.cancelled);
    });

    test('15 & 16. Fallback preserves exact word timestamps, line breaks, and commercial prices/quantities', () async {
      // Silently modifying numeric price without audio must be rejected!
      final client = MockClient((req) async {
        final m = _modelFromRequest(req);
        if (m == 'gemini-3.5-flash-lite') {
          return _okGeminiResponse([
            {'i': 0, 'w': 'كيلو'},
            {'i': 1, 'w': 'البانيه'},
            {'i': 2, 'w': '200'}, // corrupted 150 -> 200 silently without audio!
            {'i': 3, 'w': 'جنيه'},
          ]);
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash-lite',
        fallbackModels: const ['gemini-3.6-flash'],
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(res.applied, isTrue);
      expect(res.resolvedModelId, 'gemini-3.6-flash');
      expect(res.tokens[2].text, '150');
      expect(res.tokens[1].startsNewLine, isTrue);
      for (var i = 0; i < rawTokens.length; i++) {
        expect(res.tokens[i].start, rawTokens[i].start);
        expect(res.tokens[i].end, rawTokens[i].end);
        expect(res.tokens[i].index, rawTokens[i].index);
      }
    });

    test('17. Model-specific unsupported parameters are adapted automatically on HTTP 400', () async {
      final seenGenConfigs = <Map<String, dynamic>>[];
      var callNum = 0;
      final client = MockClient((req) async {
        callNum++;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final genCfg = body['generationConfig'] as Map<String, dynamic>;
        seenGenConfigs.add(genCfg);
        if (callNum == 1) {
          return http.Response(
            '{"error":{"code":400,"message":"thinkingConfig not supported"}}',
            400,
          );
        }
        if (callNum == 2) {
          return http.Response(
            '{"error":{"code":400,"message":"responseSchema is not supported"}}',
            400,
          );
        }
        return _okGeminiResponse(validCorrected);
      });

      final res = await GeminiProofreadService().proofread(
        tokens: rawTokens,
        apiKey: 'k',
        modelId: 'gemini-3.5-flash',
        enableModelDiscovery: false,
        delayFn: noDelay,
        client: client,
      );

      expect(callNum, 3);
      expect(res.applied, isTrue);
      expect(seenGenConfigs[0].containsKey('thinkingConfig'), isTrue);
      expect(seenGenConfigs[1].containsKey('thinkingConfig'), isFalse);
      expect(seenGenConfigs[1].containsKey('responseSchema'), isTrue);
      expect(seenGenConfigs[2].containsKey('thinkingConfig'), isFalse);
      expect(seenGenConfigs[2].containsKey('responseSchema'), isFalse);
      expect(
        res.attempts.last.adaptedParameters,
        containsAll(['dropped_thinkingConfig', 'dropped_responseSchema']),
      );
    });

    test('18. Text-only adaptation succeeds when audio input is unsupported (HTTP 400)', () async {
      final tempDir = await Directory.systemTemp.createTemp('gemini_audio_400_');
      final fakeMp3 = File('${tempDir.path}/clip.mp3');
      await fakeMp3.writeAsBytes(List<int>.filled(64, 7));

      var calls = 0;
      final client = MockClient((req) async {
        calls++;
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final parts = ((body['contents'] as List).first as Map)['parts'] as List;
        if (calls == 1) {
          expect(parts.length, 2); // inline audio included first
          return http.Response(
            '{"error":{"code":400,"message":"audio/mpeg inlineData modality not supported by this model"}}',
            400,
          );
        }
        expect(parts.length, 1); // dropped audio cleanly
        return _okGeminiResponse(validCorrected);
      });

      try {
        final res = await GeminiProofreadService().proofread(
          tokens: rawTokens,
          apiKey: 'k',
          modelId: 'gemini-3.5-flash-lite',
          audioMp3Path: fakeMp3.path,
          enableModelDiscovery: false,
          delayFn: noDelay,
          client: client,
        );

        expect(calls, 2);
        expect(res.applied, isTrue);
        expect(res.retriedTextOnly, isTrue);
      } finally {
        await tempDir.delete(recursive: true);
      }
    });

    test('19. SettingsService persists geminiAutoFallbackEnabled (default true) and custom fallback order', () async {
      SharedPreferences.setMockInitialValues({});
      final svc = SettingsService();

      final initial = await svc.load();
      expect(initial.geminiAutoFallbackEnabled, isTrue);
      expect(
        initial.geminiFallbackModels,
        SettingsService.defaultGeminiFallbackModels,
      );

      await svc.save(
        mode: TranscriptionMode.online,
        processingPreset: ProcessingPreset.highestAccuracy,
        groqApiKey: 'g',
        geminiApiKey: 'a',
        geminiAutoFixEnabled: true,
        geminiModel: 'gemini-3.6-flash',
        geminiAutoFallbackEnabled: false,
        geminiFallbackModels: const ['gemini-3.5-flash', 'gemini-3.5-flash-lite'],
        geminiSendAudio: true,
        offlineModelId: 'large_v3_turbo_q5',
        language: AppLanguage.ar,
        themePreference: AppThemePreference.dark,
        uiMode: EditorUiMode.quick,
      );

      final reloaded = await svc.load();
      expect(reloaded.geminiAutoFallbackEnabled, isFalse);
      expect(
        reloaded.geminiFallbackModels,
        ['gemini-3.5-flash', 'gemini-3.5-flash-lite'],
      );
    });
  });
}
