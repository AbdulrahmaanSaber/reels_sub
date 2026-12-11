import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:reels_sub/services/local_whisper_service.dart';

void main() {
  test('normalizeTokens converts Arabic digits, fixes Egyptian spelling, and strips hallucinations', () {
    const raw = [
      WordToken(index: 0, text: '[BLANK_AUDIO]', start: 0.0, end: 0.2),
      WordToken(index: 1, text: 'كيلوا', start: 0.2, end: 0.6),
      WordToken(index: 2, text: 'اعلى다는', start: 0.6, end: 0.8, startsNewLine: true),
      WordToken(index: 3, text: '١٤٠٠', start: 0.8, end: 1.2),
      WordToken(index: 4, text: 'جنية', start: 1.2, end: 1.6),
      WordToken(index: 5, text: 'النهارده!', start: 1.6, end: 2.0),
    ];

    final cleaned = EgyptianDialectNormalizer.normalizeTokens(raw);

    expect(cleaned.map((w) => w.text).toList(), [
      'كيلو',
      '1400',
      'جنيه',
      'النهاردة!',
    ]);
    // Line break carried forward when hallucination token was removed.
    expect(cleaned[1].startsNewLine, isTrue);
    expect(cleaned[0].index, 0);
    expect(cleaned[3].index, 3);
    expect(cleaned[1].start, 0.8);
  });

  test('LocalWhisperService.segmentsToWordTokens splits multi-word segments and normalizes', () {
    final tokens = LocalWhisperService.segmentsToWordTokens([
      (
        from: const Duration(milliseconds: 500),
        to: const Duration(milliseconds: 2500),
        text: '10 كيلوا بـ ١٤٠٠ جنية',
      ),
    ]);

    expect(tokens.map((t) => t.text).toList(), [
      '10',
      'كيلو',
      'بـ',
      '1400',
      'جنيه',
    ]);
    expect(tokens.first.start, closeTo(0.5, 0.001));
    expect(tokens.last.end, closeTo(2.5, 0.001));
    // Final word receives 1.35x reading hold weight compared to earlier words.
    final firstDur = tokens.first.end - tokens.first.start;
    final lastDur = tokens.last.end - tokens.last.start;
    expect(lastDur, greaterThan(firstDur));
  });

  test('formatSpokenEgyptianNumbers formats commercial prices, quantities, fractions, and discounts accurately', () {
    List<WordToken> makeTokens(List<String> words) {
      return List.generate(
        words.length,
        (i) => WordToken(
          index: i,
          text: words[i],
          start: i * 0.4,
          end: (i + 1) * 0.4,
        ),
      );
    }

    final price = EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
      makeTokens(['مية', 'وخمسين', 'جنيه']),
    );
    expect(price.map((t) => t.text).toList(), ['150', 'جنيه']);

    final qty = EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
      makeTokens(['تلاتة', 'كيلو']),
    );
    expect(qty.map((t) => t.text).toList(), ['3', 'كيلو']);

    final decimal = EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
      makeTokens(['اتنين', 'ونص', 'كيلو']),
    );
    expect(decimal.map((t) => t.text).toList(), ['2.5', 'كيلو']);

    final discount = EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
      makeTokens(['خصم', 'خمسة', 'وعشرين', 'في', 'المية']),
    );
    expect(discount.map((t) => t.text).toList(), ['خصم', '25%']);

    // Conversational "واحد" must not become "1" when not paired with currency/unit.
    final conversational = EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
      makeTokens(['واحد', 'صاحبي', 'جه']),
    );
    expect(conversational.map((t) => t.text).toList(), ['واحد', 'صاحبي', 'جه']);
  });

  test('convertNumerals switches cleanly between Western and Arabic-Indic numerals', () {
    expect(
      EgyptianDialectNormalizer.convertNumerals(
        'عرض 150 جنيه على 3 كيلو',
        NumeralStyle.arabicIndic,
      ),
      'عرض ١٥٠ جنيه على ٣ كيلو',
    );
    expect(
      EgyptianDialectNormalizer.convertNumerals(
        'عرض ١٥٠ جنيه على ٣ كيلو',
        NumeralStyle.western,
      ),
      'عرض 150 جنيه على 3 كيلو',
    );
  });
}
