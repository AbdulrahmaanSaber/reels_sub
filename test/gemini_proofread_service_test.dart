import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

  test('proofread applies Egyptian corrections while preserving timestamps and line breaks', () async {
    final mockClient = MockClient((request) async {
      expect(request.headers['x-goog-api-key'], 'test-gemini-key');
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
      client: mockClient,
    );

    expect(result.applied, isTrue);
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
    expect(result.tokens, equals(rawTokens));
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
    expect(result.tokens, equals(rawTokens));
  });
}
