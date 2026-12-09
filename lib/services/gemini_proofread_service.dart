import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:reels_sub/models/word_token.dart';

/// Result of Stage 2 Egyptian Arabic proofreading via Gemini Flash.
class GeminiProofreadResult {
  const GeminiProofreadResult({
    required this.tokens,
    required this.applied,
    this.fallbackReason,
  });

  final List<WordToken> tokens;
  final bool applied;
  final String? fallbackReason;
}

/// Stage 2 proofreading service using Gemini 2.5 Flash JSON mode to fix
/// Egyptian Arabic typos, colloquial phrasing, weights, and prices without
/// ever changing word count or timestamps.
class GeminiProofreadService {
  static final Uri _endpoint = Uri.parse(
    'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent',
  );

  static const String _systemPrompt = '''
You are an expert Egyptian Arabic (مصري عامي) Reels subtitle proofreader.
You will receive a JSON array of indexed word tokens: [{"i": 0, "w": "..."}, ...].

Rules:
1. Fix Egyptian Arabic dialect typos, colloquial spelling, weights, and prices (for example: "كيلو و800", "1200 جنيه", "النهاردة", "عشان", "بلاش").
2. STRICTLY preserve the EXACT same array length and exact index "i" for every single item.
3. Do NOT add, merge, split, or delete any array items so word timestamps never drift.
4. If a word is already correct, return it unchanged.
5. Return ONLY a JSON array of objects with keys "i" (integer) and "w" (string).
''';

  Future<GeminiProofreadResult> proofread({
    required List<WordToken> tokens,
    required String apiKey,
    http.Client? client,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    if (tokens.isEmpty) {
      return GeminiProofreadResult(tokens: tokens, applied: false);
    }

    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      return GeminiProofreadResult(
        tokens: tokens,
        applied: false,
        fallbackReason: 'Gemini API key is empty; kept raw transcription.',
      );
    }

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();

    try {
      final indexedPayload = tokens
          .map((t) => <String, dynamic>{'i': t.index, 'w': t.text})
          .toList(growable: false);

      final requestBody = jsonEncode(<String, dynamic>{
        'systemInstruction': <String, dynamic>{
          'parts': <Map<String, String>>[
            {'text': _systemPrompt},
          ],
        },
        'contents': <Map<String, dynamic>>[
          {
            'role': 'user',
            'parts': <Map<String, String>>[
              {'text': jsonEncode(indexedPayload)},
            ],
          },
        ],
        'generationConfig': <String, dynamic>{
          'responseMimeType': 'application/json',
          'temperature': 0.1,
        },
      });

      final response = await httpClient
          .post(
            _endpoint,
            headers: <String, String>{
              'Content-Type': 'application/json',
              'x-goog-api-key': trimmedKey,
            },
            body: requestBody,
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        return GeminiProofreadResult(
          tokens: tokens,
          applied: false,
          fallbackReason:
              'Gemini unavailable (${response.statusCode}); using raw Groq text.',
        );
      }

      final envelope = jsonDecode(utf8.decode(response.bodyBytes));
      final candidateText = _extractCandidateText(envelope);
      if (candidateText == null || candidateText.trim().isEmpty) {
        return GeminiProofreadResult(
          tokens: tokens,
          applied: false,
          fallbackReason: 'Gemini returned empty content; using raw Groq text.',
        );
      }

      final updated = applyGeminiResponse(tokens, candidateText);
      if (updated == null) {
        return GeminiProofreadResult(
          tokens: tokens,
          applied: false,
          fallbackReason:
              'Gemini output count mismatch; safely kept original timestamps.',
        );
      }

      return GeminiProofreadResult(tokens: updated, applied: true);
    } on TimeoutException {
      return GeminiProofreadResult(
        tokens: tokens,
        applied: false,
        fallbackReason: 'Gemini timed out; using raw Groq text.',
      );
    } catch (_) {
      return GeminiProofreadResult(
        tokens: tokens,
        applied: false,
        fallbackReason: 'Gemini proofreading skipped; using raw Groq text.',
      );
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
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
    final part0 = parts.first;
    if (part0 is! Map) return null;
    return part0['text']?.toString();
  }

  /// Validates that Gemini returned an array of exact length `original.length`
  /// with matching indices `i` and maps corrected `"w"` values back onto
  /// [original] without altering timestamps or line-break flags.
  /// Returns `null` if validation fails.
  static List<WordToken>? applyGeminiResponse(
    List<WordToken> original,
    String responseText,
  ) {
    final cleaned = _stripMarkdownCodeFences(responseText.trim());
    dynamic decoded;
    try {
      decoded = jsonDecode(cleaned);
    } catch (_) {
      return null;
    }

    if (decoded is! List || decoded.length != original.length) {
      return null;
    }

    final correctedByIndex = <int, String>{};
    for (final item in decoded) {
      if (item is! Map) return null;
      final rawIndex = item['i'];
      if (rawIndex is! num) return null;
      final idx = rawIndex.toInt();
      if (rawIndex != idx) return null;
      final rawWord = item['w'];
      if (rawWord is! String) return null;
      correctedByIndex[idx] = rawWord;
    }

    if (correctedByIndex.length != original.length) {
      return null;
    }

    final result = <WordToken>[];
    for (final token in original) {
      final candidate = correctedByIndex[token.index];
      if (candidate == null) {
        return null;
      }
      final trimmed = candidate.trim();
      result.add(
        token.copyWith(text: trimmed.isEmpty ? token.text : trimmed),
      );
    }

    return result;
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
