import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/caption_text_sanitizer.dart';

/// Stage 1 speech-to-text service powered by Groq Whisper, plus offline Demo & SRT import.
class SttService {
  static final Uri _groqTranscriptionsUri =
      Uri.parse('https://api.groq.com/openai/v1/audio/transcriptions');

  static const String _egyptianPrompt =
      'كلام باللهجة المصرية العامية لريلز سوشيال ميديا، أوزان وأسعار مثل كيلو و800، 1200 جنيه، عرض، خصم، ببلاش، يا جماعة.';

  /// Uploads 16 kHz mono MP3 [audioPath] to Groq `whisper-large-v3-turbo` and
  /// parses word-level timestamps into [List<WordToken>].
  Future<List<WordToken>> transcribeAudio({
    required String audioPath,
    required String apiKey,
    List<String> vocabularyHints = const [],
    http.Client? client,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw ArgumentError('Groq API Key is required for transcription.');
    }

    final promptText = vocabularyHints.isEmpty
        ? _egyptianPrompt
        : '$_egyptianPrompt مصطلحات المحل: ${vocabularyHints.take(15).join('، ')}.';

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    try {
      final request = http.MultipartRequest('POST', _groqTranscriptionsUri)
        ..headers['Authorization'] = 'Bearer $trimmedKey'
        ..fields['model'] = 'whisper-large-v3-turbo'
        ..fields['language'] = 'ar'
        ..fields['response_format'] = 'verbose_json'
        ..fields['timestamp_granularities[]'] = 'word'
        ..fields['prompt'] = promptText
        ..files.add(await http.MultipartFile.fromPath('file', audioPath));

      final streamed = await httpClient
          .send(request)
          .timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Groq API error (${response.statusCode}): ${utf8.decode(response.bodyBytes, allowMalformed: true)}',
        );
      }

      final tokens = parseGroqVerboseJson(utf8.decode(response.bodyBytes));
      if (tokens.isEmpty) {
        throw Exception('Groq returned no recognizable speech words.');
      }
      return tokens;
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Parses Groq Whisper `verbose_json` response body into timed [WordToken]s.
  static List<WordToken> parseGroqVerboseJson(String responseBody) {
    final decoded = jsonDecode(responseBody);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Groq response must be a JSON object.');
    }

    final rawWords = decoded['words'];
    if (rawWords is List && rawWords.isNotEmpty) {
      final tokens = <WordToken>[];
      for (final item in rawWords) {
        if (item is! Map) continue;
        final text = (item['word'] ?? item['text'] ?? '').toString().trim();
        if (text.isEmpty) continue;
        final start = (item['start'] as num?)?.toDouble() ?? 0.0;
        final rawEnd = (item['end'] as num?)?.toDouble() ?? start;
        final end = rawEnd <= start ? start + 0.08 : rawEnd;
        tokens.add(
          WordToken(
            index: tokens.length,
            text: text,
            start: start,
            end: end,
          ),
        );
      }
      if (tokens.isNotEmpty) return tokens;
    }

    // Fallback: distribute segment duration across whitespace-separated words.
    final rawSegments = decoded['segments'];
    if (rawSegments is List) {
      final tokens = <WordToken>[];
      for (final seg in rawSegments) {
        if (seg is! Map) continue;
        final segText = (seg['text'] ?? '').toString().trim();
        if (segText.isEmpty) continue;
        final segStart = (seg['start'] as num?)?.toDouble() ?? 0.0;
        final rawSegEnd = (seg['end'] as num?)?.toDouble() ?? (segStart + 1.0);
        final segEnd = rawSegEnd <= segStart ? segStart + 0.5 : rawSegEnd;
        final parts =
            segText.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
        if (parts.isEmpty) continue;
        final step = (segEnd - segStart) / parts.length;
        for (var i = 0; i < parts.length; i++) {
          tokens.add(
            WordToken(
              index: tokens.length,
              text: parts[i],
              start: segStart + i * step,
              end: segStart + (i + 1) * step,
            ),
          );
        }
      }
      return tokens;
    }

    return const [];
  }

  /// Generates offline Egyptian Arabic demo tokens for testing preview & burn-in
  /// without requiring API keys.
  static List<WordToken> loadDemoTokens({double videoDurationSeconds = 12.0}) {
    const sampleWords = <String>[
      'يا',
      'جماعة',
      'النهاردة',
      'عندنا',
      'عرض',
      'مش',
      'طبيعي',
      'كيلو',
      'و800',
      'بـ',
      '1200',
      'جنيه',
      'بس',
      'يعني',
      'خصم',
      'جامد',
      'أوي',
      'والتوصيل',
      'بلاش',
      'لحد',
      'البيت',
    ];

    final effectiveDuration =
        videoDurationSeconds > 1.5 ? math.min(videoDurationSeconds, 14.0) : 10.5;
    final usableSpan = math.max(2.0, effectiveDuration - 0.6);
    final slot = usableSpan / sampleWords.length;

    return List<WordToken>.generate(sampleWords.length, (i) {
      final start = 0.25 + i * slot;
      final end = start + slot * 0.88;
      return WordToken(
        index: i,
        text: sampleWords[i],
        start: double.parse(start.toStringAsFixed(2)),
        end: double.parse(end.toStringAsFixed(2)),
      );
    });
  }

  /// Parses an `.srt` subtitle file into [List<WordToken>], preserving line
  /// breaks inside each cue with `startsNewLine = true`.
  static List<WordToken> parseSrt(String srtContent) {
    final normalized =
        srtContent.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (normalized.isEmpty) return const [];

    final blocks = normalized.split(RegExp(r'\n{2,}'));
    final tokens = <WordToken>[];

    final timeRegex = RegExp(
      r'(\d{1,2}:\d{2}:\d{2}[,\.]\d{1,3})\s*-->\s*(\d{1,2}:\d{2}:\d{2}[,\.]\d{1,3})',
    );

    for (final rawBlock in blocks) {
      final lines = rawBlock
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.length < 2) continue;

      var timeLineIdx = lines.indexWhere((l) => timeRegex.hasMatch(l));
      if (timeLineIdx == -1) continue;

      final match = timeRegex.firstMatch(lines[timeLineIdx]);
      if (match == null) continue;

      final start = _parseSrtTimestamp(match.group(1)!);
      final rawEnd = _parseSrtTimestamp(match.group(2)!);
      final end = rawEnd <= start ? start + 0.5 : rawEnd;

      final textLines = lines.sublist(timeLineIdx + 1);
      if (textLines.isEmpty) continue;

      final cueWords = <({String word, bool startsNewLine})>[];
      for (var lineIdx = 0; lineIdx < textLines.length; lineIdx++) {
        final cleanedLine = CaptionTextSanitizer.stripBidiControls(
          textLines[lineIdx].replaceAll(RegExp(r'<[^>]+>'), ''),
        ).trim();
        final words = cleanedLine
            .split(RegExp(r'\s+'))
            .where((w) => w.isNotEmpty)
            .toList();
        for (var wIdx = 0; wIdx < words.length; wIdx++) {
          cueWords.add((
            word: words[wIdx],
            startsNewLine: lineIdx > 0 && wIdx == 0,
          ));
        }
      }

      if (cueWords.isEmpty) continue;
      final step = (end - start) / cueWords.length;
      for (var i = 0; i < cueWords.length; i++) {
        tokens.add(
          WordToken(
            index: tokens.length,
            text: cueWords[i].word,
            start: start + i * step,
            end: start + (i + 1) * step,
            startsNewLine: cueWords[i].startsNewLine,
          ),
        );
      }
    }

    return tokens;
  }

  static double _parseSrtTimestamp(String raw) {
    final cleaned = raw.trim().replaceAll(',', '.');
    final parts = cleaned.split(':');
    if (parts.length != 3) return 0.0;
    final hours = int.tryParse(parts[0]) ?? 0;
    final minutes = int.tryParse(parts[1]) ?? 0;
    final seconds = double.tryParse(parts[2]) ?? 0.0;
    return hours * 3600.0 + minutes * 60.0 + seconds;
  }
}
