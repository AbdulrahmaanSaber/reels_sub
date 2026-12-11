import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';

/// Pure Dart post-processor that cleans Whisper hallucination tokens, converts
/// spoken Egyptian numbers/fractions/percentages safely, normalizes digits,
/// and fixes high-confidence Egyptian Arabic spellings without inventing words.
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

  static const Map<String, String> _westernToArabicDigits = {
    '0': '٠',
    '1': '١',
    '2': '٢',
    '3': '٣',
    '4': '٤',
    '5': '٥',
    '6': '٦',
    '7': '٧',
    '8': '٨',
    '9': '٩',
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

  static const Map<String, int> _unitsAndTeens = {
    'واحد': 1,
    'اتنين': 2,
    'اثنين': 2,
    'تلاتة': 3,
    'ثلاثة': 3,
    'تلات': 3,
    'ثلاث': 3,
    'أربعة': 4,
    'اربعة': 4,
    'أربع': 4,
    'اربع': 4,
    'خمسة': 5,
    'خمس': 5,
    'ستة': 6,
    'ست': 6,
    'سبعة': 7,
    'سبع': 7,
    'تمانية': 8,
    'ثمانية': 8,
    'تمن': 8,
    'تسعة': 9,
    'تسع': 9,
    'عشرة': 10,
    'عشر': 10,
    'حداشر': 11,
    'إحداشر': 11,
    'اتناشر': 12,
    'اثناشر': 12,
    'تلتاشر': 13,
    'ثلاثة عشر': 13,
    'أربعتاشر': 14,
    'اربعتاشر': 14,
    'خمستاشر': 15,
    'ستاشر': 16,
    'سبعتاشر': 17,
    'تمنتاشر': 18,
    'تسعتاشر': 19,
  };

  static const Map<String, int> _tens = {
    'عشرين': 20,
    'تلاتين': 30,
    'ثلاثين': 30,
    'أربعين': 40,
    'اربعين': 40,
    'خمسين': 50,
    'ستين': 60,
    'سبعين': 70,
    'تمانين': 80,
    'ثمانين': 80,
    'تسعين': 90,
  };

  static const Map<String, int> _hundreds = {
    'مية': 100,
    'مائة': 100,
    'ميه': 100,
    'ميتين': 200,
    'مائتين': 200,
    'تلتمية': 300,
    'ثلاثمية': 300,
    'ثلاثمائة': 300,
    'ربعمية': 400,
    'ربعمائة': 400,
    'خمسمية': 500,
    'خمسمائة': 500,
    'ستمية': 600,
    'ستمائة': 600,
    'سبعمية': 700,
    'سبعمائة': 700,
    'تمنمية': 800,
    'ثمانمية': 800,
    'ثمانمائة': 800,
    'تسعمية': 900,
    'تسعمائة': 900,
  };

  static const Map<String, int> _thousands = {
    'ألف': 1000,
    'الف': 1000,
    'ألفين': 2000,
    'الفين': 2000,
  };

  static const Set<String> _followingUnits = {
    'جنيه',
    'جنيهات',
    'قرش',
    'قروش',
    'كيلو',
    'جرام',
    'كجم',
    'جوز',
    'أجواز',
    'اجواز',
    'جواز',
    'قطعة',
    'قطع',
    'علبة',
    'كيس',
    'أكياس',
    'طبق',
    'أطباق',
    'وجبة',
    'وجبات',
    'ريال',
    'دولار',
    'متر',
    'ساعة',
    'دقيقة',
    'يوم',
    'أيام',
  };

  static final RegExp _bracketArtifactRegex = RegExp(r'^[\[\(].*[\]\)]$');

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

  static String convertNumerals(String text, NumeralStyle style) {
    var out = text;
    if (style == NumeralStyle.western) {
      _arabicDigits.forEach((ar, en) {
        out = out.replaceAll(ar, en);
      });
    } else {
      _westernToArabicDigits.forEach((en, ar) {
        out = out.replaceAll(en, ar);
      });
    }
    return out;
  }

  static String normalizeWordText(
    String input, {
    NumeralStyle numeralStyle = NumeralStyle.western,
  }) {
    var out = convertNumerals(input.trim(), numeralStyle);

    final match = RegExp(
      r'^([^\p{L}\p{N}]*)(.+?)([^\p{L}\p{N}]*)$',
      unicode: true,
    ).firstMatch(out);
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

  static List<WordToken> normalizeTokens(
    List<WordToken> tokens, {
    NumeralStyle numeralStyle = NumeralStyle.western,
  }) {
    final result = <WordToken>[];
    var carryNewLine = false;

    for (final token in tokens) {
      if (isHallucinationToken(token.text)) {
        if (token.startsNewLine) carryNewLine = true;
        continue;
      }

      final normalizedText =
          normalizeWordText(token.text, numeralStyle: numeralStyle);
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

  /// Safely converts spoken Egyptian number phrases + fractions + percentages
  /// into compact formatted numerals while preserving exact token time ranges.
  /// Only converts 1-word numbers when followed by a unit or `%` expression so
  /// conversational Arabic (e.g. "واحد صاحبي") is never altered.
  static List<WordToken> formatSpokenEgyptianNumbers(
    List<WordToken> tokens, {
    NumeralStyle numeralStyle = NumeralStyle.western,
  }) {
    if (tokens.isEmpty) return tokens;

    final out = <WordToken>[];
    var i = 0;

    while (i < tokens.length) {
      final parsed = _tryParseSpokenNumberAt(tokens, i);
      if (parsed == null) {
        out.add(
          tokens[i].copyWith(
            index: out.length,
            text: convertNumerals(tokens[i].text, numeralStyle),
          ),
        );
        i++;
        continue;
      }

      final nextIdx = i + parsed.consumedCount;
      var hasPercentPhrase = false;
      var totalConsumed = parsed.consumedCount;

      if (nextIdx + 1 < tokens.length) {
        final w1 = _stripPunct(tokens[nextIdx].text).core;
        final w2 = _stripPunct(tokens[nextIdx + 1].text).core;
        if ((w1 == 'في' || w1 == 'فى') &&
            (w2 == 'المية' || w2 == 'الميه' || w2 == 'المئة' || w2 == 'المائة')) {
          hasPercentPhrase = true;
          totalConsumed += 2;
        }
      }

      final nextWordCore =
          nextIdx < tokens.length ? _stripPunct(tokens[nextIdx].text).core : '';
      final followedByUnit = _followingUnits.contains(nextWordCore);

      // Guard: convert only multi-word spoken numbers, decimals/fractions,
      // percentages, or 1-word numbers explicitly followed by a commercial unit.
      final shouldConvert =
          totalConsumed >= 2 || hasPercentPhrase || followedByUnit;
      if (!shouldConvert) {
        out.add(
          tokens[i].copyWith(
            index: out.length,
            text: convertNumerals(tokens[i].text, numeralStyle),
          ),
        );
        i++;
        continue;
      }

      final first = tokens[i];
      final last = tokens[i + totalConsumed - 1];
      final trailingPunct =
          hasPercentPhrase ? _stripPunct(last.text).suffix : parsed.suffix;
      final numberStr = _formatNumericValue(parsed.value);
      final formatted =
          '${parsed.prefix}$numberStr${hasPercentPhrase ? '%' : ''}$trailingPunct';

      out.add(
        WordToken(
          index: out.length,
          text: convertNumerals(formatted, numeralStyle),
          start: first.start,
          end: last.end > first.start ? last.end : first.end,
          startsNewLine: first.startsNewLine,
          isEstimatedTiming: first.isEstimatedTiming,
          confidence: first.confidence,
          highlightOverride: first.highlightOverride,
        ),
      );
      i += totalConsumed;
    }

    return out;
  }

  static ({
    double value,
    int consumedCount,
    String prefix,
    String suffix,
  })? _tryParseSpokenNumberAt(List<WordToken> tokens, int startIdx) {
    final firstParts = _stripPunct(tokens[startIdx].text);
    var prefix = firstParts.prefix;
    var firstCore = firstParts.core;
    var hadWawPrefix = false;

    int? firstVal = _lookupIntegerWord(firstCore);
    if (firstVal == null &&
        firstCore.length > 2 &&
        (firstCore.startsWith('ب') || firstCore.startsWith('ل'))) {
      final candidate = firstCore.substring(1);
      final v = _lookupIntegerWord(candidate);
      if (v != null && (v >= 100 || (startIdx + 1 < tokens.length && _startsWithConjunction(tokens[startIdx + 1].text)))) {
        prefix = '$prefix${firstCore[0]}ـ';
        firstCore = candidate;
        firstVal = v;
      }
    }

    if (firstVal == null) return null;

    var sum = firstVal.toDouble();
    var consumed = 1;
    var suffix = firstParts.suffix;

    while (startIdx + consumed < tokens.length) {
      final nextParts = _stripPunct(tokens[startIdx + consumed].text);
      var core = nextParts.core;

      if (core == 'و' && startIdx + consumed + 1 < tokens.length) {
        hadWawPrefix = true;
        consumed++;
        continue;
      }

      if (core.startsWith('و') && core.length > 1) {
        final strippedWaw = core.substring(1);
        final fraction = _lookupFractionWord(strippedWaw);
        if (fraction != null) {
          sum += fraction;
          suffix = nextParts.suffix;
          consumed++;
          break;
        }
        final addInt = _lookupIntegerWord(strippedWaw);
        if (addInt != null && _canCombine(sum, addInt)) {
          sum += addInt;
          suffix = nextParts.suffix;
          consumed++;
          continue;
        }
      }

      if (hadWawPrefix) {
        hadWawPrefix = false;
        final fraction = _lookupFractionWord(core);
        if (fraction != null) {
          sum += fraction;
          suffix = nextParts.suffix;
          consumed++;
          break;
        }
        final addInt = _lookupIntegerWord(core);
        if (addInt != null && _canCombine(sum, addInt)) {
          sum += addInt;
          suffix = nextParts.suffix;
          consumed++;
          continue;
        }
        consumed--;
        break;
      }

      // Support patterns like "تلاتة ألاف"
      if ((core == 'ألاف' || core == 'آلاف' || core == 'الاف') &&
          sum >= 3 &&
          sum <= 10) {
        sum *= 1000;
        suffix = nextParts.suffix;
        consumed++;
        continue;
      }

      // Support "إلا ربع"
      if ((core == 'إلا' || core == 'الا') &&
          startIdx + consumed + 1 < tokens.length) {
        final afterIlla = _stripPunct(tokens[startIdx + consumed + 1].text);
        if (afterIlla.core == 'ربع' && sum >= 1) {
          sum -= 0.25;
          suffix = afterIlla.suffix;
          consumed += 2;
          break;
        }
      }

      break;
    }

    return (
      value: sum,
      consumedCount: consumed,
      prefix: prefix,
      suffix: suffix,
    );
  }

  static bool _startsWithConjunction(String word) {
    final core = _stripPunct(word).core;
    return core == 'و' || core.startsWith('و');
  }

  static int? _lookupIntegerWord(String core) {
    return _unitsAndTeens[core] ??
        _tens[core] ??
        _hundreds[core] ??
        _thousands[core] ??
        int.tryParse(core);
  }

  static double? _lookupFractionWord(String core) {
    switch (core) {
      case 'نص':
      case 'نصف':
        return 0.5;
      case 'ربع':
        return 0.25;
      default:
        return null;
    }
  }

  static bool _canCombine(double currentSum, int nextPart) {
    if (currentSum >= 1000 && nextPart < 1000) return true;
    if ((currentSum % 1000) >= 100 && nextPart < 100) return true;
    if ((currentSum % 100) >= 20 && nextPart < 10) return true;
    if (currentSum < 10 && nextPart >= 20 && nextPart < 100) return true;
    return false;
  }

  static String _formatNumericValue(double value) {
    if ((value - value.roundToDouble()).abs() < 0.001) {
      return value.round().toString();
    }
    var s = value.toStringAsFixed(2);
    s = s.replaceFirst(RegExp(r'\.?0+$'), '');
    return s;
  }

  static ({String prefix, String core, String suffix}) _stripPunct(String raw) {
    final m = RegExp(
      r'^([^\p{L}\p{N}]*)(.+?)([^\p{L}\p{N}]*)$',
      unicode: true,
    ).firstMatch(raw.trim());
    if (m == null) return (prefix: '', core: raw.trim(), suffix: '');
    return (
      prefix: m.group(1) ?? '',
      core: m.group(2) ?? raw.trim(),
      suffix: m.group(3) ?? '',
    );
  }
}
