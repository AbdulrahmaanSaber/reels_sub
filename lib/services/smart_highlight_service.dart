import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';

enum HighlightCategory {
  none,
  price,
  discount,
  quantityUnit,
  deliveryCta,
  keywordOrNumber,
}

/// Classifies Egyptian Arabic commercial entities cleanly and decides emphasis
/// per word according to [EmphasisLevel] and manual overrides without
/// over-highlighting entire sentences.
class SmartHighlightService {
  const SmartHighlightService._();

  static final RegExp _numberRegex = RegExp(r'\d+|[٠-٩]+');

  static const Set<String> _currencyWords = {
    'جنيه',
    'جنيهات',
    'قرش',
    'ريال',
    'دولار',
    'ج',
    'ج.م',
  };

  static const Set<String> _discountWords = {
    'خصم',
    'تخفيض',
    'عرض',
    'عروض',
    'بلاش',
    'مجاني',
    'مجاناً',
    'هدية',
    'هدايا',
    'بدل',
  };

  static const Set<String> _quantityUnits = {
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
    'وجبة',
  };

  static const Set<String> _deliveryCtaWords = {
    'توصيل',
    'والتوصيل',
    'شحن',
    'اطلب',
    'اتصل',
    'واتساب',
    'النهاردة',
    'محدودة',
    'محدود',
  };

  static HighlightCategory classifyWord(String word, {String? nextWord}) {
    final core = _cleanCore(word);
    final nextCore = nextWord != null ? _cleanCore(nextWord) : '';

    if (core.isEmpty) return HighlightCategory.none;
    if (core.contains('%') || core.contains('٪') || _discountWords.contains(core)) {
      return HighlightCategory.discount;
    }
    if (_currencyWords.contains(core)) {
      return HighlightCategory.price;
    }
    if (_numberRegex.hasMatch(core)) {
      if (_currencyWords.contains(nextCore)) {
        return HighlightCategory.price;
      }
      if (_quantityUnits.contains(nextCore)) {
        return HighlightCategory.quantityUnit;
      }
      if (core.contains('جنيه')) return HighlightCategory.price;
      return HighlightCategory.keywordOrNumber;
    }
    if (_quantityUnits.contains(core)) {
      return HighlightCategory.quantityUnit;
    }
    if (_deliveryCtaWords.contains(core)) {
      return HighlightCategory.deliveryCta;
    }
    return HighlightCategory.none;
  }

  static bool isPriceOrDiscount(String word, {String? nextWord}) {
    final cat = classifyWord(word, nextWord: nextWord);
    return cat == HighlightCategory.price ||
        cat == HighlightCategory.discount ||
        (cat == HighlightCategory.keywordOrNumber && _numberRegex.hasMatch(word));
  }

  static bool shouldHighlightWord(
    WordToken token, {
    EmphasisLevel level = EmphasisLevel.balanced,
    bool blockHighlighted = false,
    String? nextWord,
  }) {
    if (token.highlightOverride != null) {
      return token.highlightOverride!;
    }
    if (blockHighlighted) return true;

    final cat = classifyWord(token.text, nextWord: nextWord);
    switch (level) {
      case EmphasisLevel.subtle:
        return cat == HighlightCategory.price ||
            cat == HighlightCategory.discount;
      case EmphasisLevel.balanced:
        return cat == HighlightCategory.price ||
            cat == HighlightCategory.discount ||
            cat == HighlightCategory.quantityUnit ||
            cat == HighlightCategory.keywordOrNumber;
      case EmphasisLevel.strong:
        return cat != HighlightCategory.none;
    }
  }

  static String _cleanCore(String raw) {
    return raw
        .trim()
        .replaceAll(RegExp(r'^[^\p{L}\p{N}%٪]+|[^\p{L}\p{N}%٪]+$', unicode: true), '');
  }
}
