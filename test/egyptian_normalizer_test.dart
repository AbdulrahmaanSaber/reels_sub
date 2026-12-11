import 'package:flutter_test/flutter_test.dart';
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
}
