import 'package:reels_sub/models/word_token.dart';

/// Pure Dart offline post-processor that cleans Whisper hallucination tokens,
/// normalizes digits, and fixes high-confidence Egyptian Arabic typos while
/// keeping exact word timestamps intact.
class EgyptianDialectNormalizer {
  const EgyptianDialectNormalizer._();

  static const Map<String, String> _arabicDigits = {
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
  };

  static const Map<String, String> _colloquialReplacements = {
    'جنية': 'جنيه',
    'جنيهاً': 'جنيه',
    'جنيها': 'جنيه',
    'كيلوا': 'كيلو',
    'النهارده': 'النهاردة',
    'انهارده': 'النهاردة',
    'انهادرة': 'النهاردة',
    'علشان': 'عشان',
    'برضة': 'برضو',
    'برضه': 'برضو',
    'طازا': 'طازة',
    'فريش': 'فريش',
    'إنشاء': 'إن',
  };

  static final RegExp _bracketArtifactRegex =
      RegExp(r'^[\[\(].*[\]\)]$');

  /// Matches CJK, Hangul, Katakana, Hiragana, or Cyrillic characters that
  /// Whisper occasionally hallucinates on noisy Arabic outdoor audio.
  static final RegExp _nonArabicNoiseRegex = RegExp(
    r'[\u1100-\u11FF\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF\u0400-\u04FF]',
  );

  static bool isHallucinationToken(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return true;
    if (_bracketArtifactRegex.hasMatch(trimmed)) return true;
    if (_nonArabicNoiseRegex.hasMatch(trimmed)) return true;
    if (trimmed == '♪' || trimmed == '♫' || trimmed == '...') return true;
    return false;
  }

  static String normalizeWordText(String input) {
    var out = input.trim();
    _arabicDigits.forEach((ar, en) {
      out = out.replaceAll(ar, en);
    });

    // Separate leading/trailing Arabic punctuation for dictionary matching.
    final match = RegExp(r'^([^\p{L}\p{N}]*)(.+?)([^\p{L}\p{N}]*)$', unicode: true)
        .firstMatch(out);
    if (match != null) {
      final prefix = match.group(1) ?? '';
      final core = match.group(2) ?? out;
      final suffix = match.group(3) ?? '';
      final replaced = _colloquialReplacements[core];
      if (replaced != null) {
        out = '$prefix$replaced$suffix';
      }
    }
    return out;
  }

  static List<WordToken> normalizeTokens(List<WordToken> tokens) {
    final result = <WordToken>[];
    var carryNewLine = false;

    for (final token in tokens) {
      if (isHallucinationToken(token.text)) {
        if (token.startsNewLine) carryNewLine = true;
        continue;
      }

      final normalizedText = normalizeWordText(token.text);
      if (normalizedText.isEmpty) {
        if (token.startsNewLine) carryNewLine = true;
        continue;
      }

      result.add(
        token.copyWith(
          index: result.length,
          text: normalizedText,
          startsNewLine: token.startsNewLine || carryNewLine,
        ),
      );
      carryNewLine = false;
    }

    return result;
  }
}
