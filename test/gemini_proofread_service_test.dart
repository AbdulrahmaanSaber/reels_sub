import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reels_sub/models/transcription_report.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/gemini_proofread_service.dart';

void main() {
  const rawTokens = [
    WordToken(index: 0, text: 'كيلوا', start: 0.1, end: 0.5),
    WordToken(
      index: 1,
      text: 'و',
      start: 0.5,
      end: 0.7,
      startsNewLine: true,
    ),
    WordToken(index: 2, text: '١٢٠٠', start: 0.7, end: 1.2),
    WordToken(index: 3, text: 'جنيه', start: 1.2, end: 1.6),
  ];

  test('proofread uses selected modelId and preserves timestamps and line breaks', () async {
    final mockClient = MockClient((request) async {
      expect(request.headers['x-goog-api-key'], 'test-gemini-key');
      expect(request.url.path, contains('/gemini-3.5-flash-lite:generateContent'));
      final geminiPayload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode([
                    {'i': 0, 'w': 'كيلو'},
                    {'i': 1, 'w': 'و800'},
                    {'i': 2, 'w': 'بـ1200'},
                    {'i': 3, 'w': 'جنيه'},
                  ]),
                },
              ],
            },
          },
        ],
      };
      return http.Response.bytes(
        utf8.encode(jsonEncode(geminiPayload)),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: rawTokens,
      apiKey: 'test-gemini-key',
      modelId: 'gemini-3.5-flash-lite',
      client: mockClient,
    );

    expect(result.applied, isTrue);
    expect(result.resolvedModelId, 'gemini-3.5-flash-lite');
    expect(result.fallbackReason, isNull);
    expect(result.tokens.length, rawTokens.length);
    expect(result.tokens[0].text, 'كيلو');
    expect(result.tokens[1].text, 'و800');
    expect(result.tokens[1].startsNewLine, isTrue);
    expect(result.tokens[2].text, 'بـ1200');
    for (var i = 0; i < rawTokens.length; i++) {
      expect(result.tokens[i].start, rawTokens[i].start);
      expect(result.tokens[i].end, rawTokens[i].end);
      expect(result.tokens[i].index, rawTokens[i].index);
    }
  });

  test('proofread auto-heals 404 by fetching available models and retrying', () async {
    var callCount = 0;
    final mockClient = MockClient((request) async {
      callCount++;
      if (request.method == 'POST' &&
          request.url.path.contains('/gemini-old-model:generateContent')) {
        return http.Response('{"error":"not found"}', 404);
      }
      if (request.method == 'GET' && request.url.path.endsWith('/v1beta/models')) {
        return http.Response(
          jsonEncode({
            'models': [
              {
                'name': 'models/gemini-3.8-pro',
                'supportedGenerationMethods': ['generateContent'],
              },
              {
                'name': 'models/gemini-3.5-flash-lite',
                'supportedGenerationMethods': ['generateContent'],
              },
              {
                'name': 'models/gemini-embedding-001',
                'supportedGenerationMethods': ['embedContent'],
              },
            ],
          }),
          200,
        );
      }
      if (request.method == 'POST' &&
          request.url.path.contains('/gemini-3.5-flash-lite:generateContent')) {
        final payload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode([
                      {'i': 0, 'w': 'كيلو'},
                      {'i': 1, 'w': 'و800'},
                      {'i': 2, 'w': '1200'},
                      {'i': 3, 'w': 'جنيه'},
                    ]),
                  },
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
      return http.Response('unexpected', 500);
    });

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: rawTokens,
      apiKey: 'test-gemini-key',
      modelId: 'gemini-old-model',
      client: mockClient,
    );

    expect(callCount, 3);
    expect(result.applied, isTrue);
    expect(result.resolvedModelId, 'gemini-3.5-flash-lite');
    expect(result.tokens[0].text, 'كيلو');
  });

  test('proofread falls back gracefully when Gemini returns mismatched array length', () async {
    final mockClient = MockClient((_) async {
      final badPayload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode([
                    {'i': 0, 'w': 'كيلو'},
                    {'i': 1, 'w': 'جنيه'},
                  ]),
                },
              ],
            },
          },
        ],
      };
      return http.Response.bytes(
        utf8.encode(jsonEncode(badPayload)),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: rawTokens,
      apiKey: 'test-gemini-key',
      client: mockClient,
    );

    expect(result.applied, isFalse);
    expect(result.fallbackReason, contains('mismatch'));
    // Fallback preserves timestamps and applies local Egyptian normalization.
    expect(result.tokens.length, rawTokens.length);
    expect(result.tokens[0].text, 'كيلو');
    expect(result.tokens[2].text, '1200');
  });

  test('proofread falls back gracefully on HTTP error', () async {
    final mockClient = MockClient(
      (_) async => http.Response('{"error":"rate limit"}', 429),
    );

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: rawTokens,
      apiKey: 'test-gemini-key',
      client: mockClient,
    );

    expect(result.applied, isFalse);
    expect(result.fallbackReason, contains('429'));
    expect(result.tokens.length, rawTokens.length);
  });

  test('proofread performs index-safe partial merge when Gemini omits 1 of 4 indices', () async {
    final mockClient = MockClient((_) async {
      final partialPayload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode([
                    {'i': 0, 'w': 'كيلو'},
                    {'i': 1, 'w': 'و800'},
                    {'i': 3, 'w': 'جنيه'},
                    {'i': 99, 'w': 'extra'},
                  ]),
                },
              ],
            },
          },
        ],
      };
      return http.Response.bytes(
        utf8.encode(jsonEncode(partialPayload)),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: rawTokens,
      apiKey: 'test-gemini-key',
      client: mockClient,
    );

    expect(result.applied, isTrue);
    expect(result.tokens.length, rawTokens.length);
    expect(result.tokens[0].text, 'كيلو');
    expect(result.tokens[1].text, 'و800');
    expect(result.tokens[1].startsNewLine, isTrue);
    // Index 2 was omitted by Gemini, so it retains locally normalized '1200'.
    expect(result.tokens[2].text, '1200');
    expect(result.tokens[3].text, 'جنيه');
    for (var i = 0; i < rawTokens.length; i++) {
      expect(result.tokens[i].start, rawTokens[i].start);
      expect(result.tokens[i].end, rawTokens[i].end);
    }
  });

  test('proofread ignores thought parts and extracts final non-thought JSON part', () async {
    final mockClient = MockClient((_) async {
      final thinkingPayload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'thought': true,
                  'text': 'Let me check Egyptian dialect spelling carefully.',
                },
                {
                  'text': jsonEncode([
                    {'i': 0, 'w': 'كيلو'},
                    {'i': 1, 'w': 'و800'},
                    {'i': 2, 'w': '1200'},
                    {'i': 3, 'w': 'جنيه'},
                  ]),
                },
              ],
            },
          },
        ],
      };
      return http.Response.bytes(
        utf8.encode(jsonEncode(thinkingPayload)),
        200,
        headers: const {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: rawTokens,
      apiKey: 'test-gemini-key',
      client: mockClient,
    );

    expect(result.applied, isTrue);
    expect(result.tokens[0].text, 'كيلو');
    expect(result.tokens[1].text, 'و800');
    expect(result.tokens[2].text, '1200');
    expect(result.tokens[3].text, 'جنيه');
  });

  test('proofread retries text-only on HTTP 429 when inline audio was attached and exposes errorDetail', () async {
    final tempDir = await Directory.systemTemp.createTemp('gemini_429_test_');
    final fakeMp3 = File('${tempDir.path}/sample.mp3');
    await fakeMp3.writeAsBytes(List<int>.filled(64, 1));

    var attempt = 0;
    final mockClient = MockClient((request) async {
      attempt++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final parts = ((body['contents'] as List).first as Map)['parts'] as List;
      if (attempt == 1) {
        expect(parts.length, 2); // inline audio included
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'error': {
                'code': 429,
                'message': 'You exceeded your current quota for input audio tokens.',
              },
            }),
          ),
          429,
        );
      }
      expect(parts.length, 1); // retried text-only!
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode([
                    {'i': 0, 'w': 'كيلو'},
                    {'i': 1, 'w': 'و800'},
                    {'i': 2, 'w': '1200'},
                    {'i': 3, 'w': 'جنيه'},
                  ]),
                },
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
    });

    try {
      final service = GeminiProofreadService();
      final result = await service.proofread(
        tokens: rawTokens,
        apiKey: 'test-gemini-key',
        audioMp3Path: fakeMp3.path,
        client: mockClient,
      );

      expect(attempt, 2);
      expect(result.retriedTextOnly, isTrue);
      expect(result.applied, isTrue);
      expect(result.httpStatusCode, 200);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('TranscriptionReport.computeDiffs captures exact before -> after changes', () {
    const afterTokens = [
      WordToken(index: 0, text: 'كيلو', start: 0.1, end: 0.5),
      WordToken(index: 1, text: 'و', start: 0.5, end: 0.7),
      WordToken(index: 2, text: '1200', start: 0.7, end: 1.2),
      WordToken(index: 3, text: 'جنيه', start: 1.2, end: 1.6),
    ];

    final diffs = TranscriptionReport.computeDiffs(rawTokens, afterTokens);
    expect(diffs.length, 2);
    expect(diffs[0].before, 'كيلوا');
    expect(diffs[0].after, 'كيلو');
    expect(diffs[1].before, '١٢٠٠');
    expect(diffs[1].after, '1200');
  });

  test('proofread fails over from 503/empty overloaded model to gemini-3.5-flash-lite', () async {
    final mockClient = MockClient((request) async {
      if (request.url.path.contains('/gemini-4-hydrogen:generateContent')) {
        return http.Response('{"error":{"code":503,"message":"High demand"}}', 503);
      }
      if (request.url.path.contains('/gemini-3.5-flash-lite:generateContent')) {
        final payload = {
          'candidates': [
            {
              'content': {
                'parts': [
                  {
                    'text': jsonEncode([
                      {'i': 0, 'w': 'كيلو'},
                      {'i': 1, 'w': 'و800'},
                      {'i': 2, 'w': '1200'},
                      {'i': 3, 'w': 'جنيه'},
                    ]),
                  },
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
      return http.Response('unexpected', 500);
    });

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: rawTokens,
      apiKey: 'test-gemini-key',
      modelId: 'gemini-4-hydrogen',
      client: mockClient,
    );

    expect(result.applied, isTrue);
    expect(result.resolvedModelId, 'gemini-3.5-flash-lite');
    expect(result.tokens[0].text, 'كيلو');
  });

  test('proofread retries without thinkingConfig on HTTP 400 and cleans underscores', () async {
    var attempt = 0;
    final mockClient = MockClient((request) async {
      attempt++;
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final genCfg = body['generationConfig'] as Map<String, dynamic>;
      if (attempt == 1) {
        expect(genCfg.containsKey('thinkingConfig'), isTrue);
        return http.Response(
          '{"error":{"code":400,"message":"Thinking level MINIMAL is not supported"}}',
          400,
        );
      }
      expect(genCfg.containsKey('thinkingConfig'), isFalse);
      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode([
                    {'i': 0, 'w': 'ما_شاء'},
                    {'i': 1, 'w': 'و800'},
                    {'i': 2, 'w': '1200'},
                    {'i': 3, 'w': 'جنيه'},
                  ]),
                },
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
    });

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: rawTokens,
      apiKey: 'test-gemini-key',
      modelId: 'gemini-3.7-flash',
      client: mockClient,
    );

    expect(attempt, 2);
    expect(result.applied, isTrue);
    expect(result.tokens[0].text, 'ما شاء');
  });

  test('proofread passes personal vocabularyHints to Gemini request context', () async {
    String? sentText;
    final mockClient = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final contents = body['contents'] as List<dynamic>;
      final parts = (contents.first as Map<String, dynamic>)['parts'] as List<dynamic>;
      sentText = (parts.first as Map<String, dynamic>)['text'] as String?;

      final payload = {
        'candidates': [
          {
            'content': {
              'parts': [
                {
                  'text': jsonEncode([
                    {'i': 0, 'w': 'كيلو'},
                    {'i': 1, 'w': 'البانيه'},
                    {'i': 2, 'w': '150'},
                    {'i': 3, 'w': 'جنيه'},
                  ]),
                },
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
    });

    final service = GeminiProofreadService();
    final result = await service.proofread(
      tokens: const [
        WordToken(index: 0, text: 'كيلو', start: 0.0, end: 0.5),
        WordToken(index: 1, text: 'البنية', start: 0.5, end: 1.0),
        WordToken(index: 2, text: '150', start: 1.0, end: 1.5),
        WordToken(index: 3, text: 'جنيه', start: 1.5, end: 2.0),
      ],
      apiKey: 'test-gemini-key',
      vocabularyHints: const ['البانيه', 'طيور المملكة'],
      client: mockClient,
    );

    expect(sentText, isNotNull);
    expect(sentText, contains('طيور المملكة'));
    expect(result.applied, isTrue);
    expect(result.tokens[1].text, 'البانيه');
  });
}
