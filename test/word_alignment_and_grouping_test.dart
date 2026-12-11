import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/caption_editor_logic.dart';
import 'package:reels_sub/services/word_alignment_service.dart';

void main() {
  group('WordAlignmentService', () {
    test('preserves exact timestamps when word count matches', () {
      const original = [
        WordToken(index: 0, text: 'كيلو', start: 0.2, end: 0.7),
        WordToken(index: 1, text: 'البنية', start: 0.7, end: 1.3),
        WordToken(index: 2, text: 'بمية', start: 1.3, end: 1.8),
      ];

      final aligned = WordAlignmentService.alignCorrectedWords(
        original,
        const ['كيلو', 'البانيه', 'بمية'],
      );

      expect(aligned.length, 3);
      expect(aligned[1].text, 'البانيه');
      expect(aligned[1].start, 0.7);
      expect(aligned[1].end, 1.3);
      expect(aligned.every((w) => !w.isEstimatedTiming), isTrue);
    });

    test('anchors unchanged downstream timings when a span is merged or split', () {
      const original = [
        WordToken(index: 0, text: 'عرض', start: 0.0, end: 0.5),
        WordToken(index: 1, text: 'مية', start: 0.5, end: 1.0),
        WordToken(index: 2, text: 'وخمسين', start: 1.0, end: 1.6),
        WordToken(index: 3, text: 'جنيه', start: 1.6, end: 2.2),
        WordToken(index: 4, text: 'النهاردة', start: 2.2, end: 2.9),
      ];

      final aligned = WordAlignmentService.alignCorrectedWords(
        original,
        const ['عرض', '150', 'جنيه', 'النهاردة'],
      );

      expect(aligned.map((w) => w.text).toList(), ['عرض', '150', 'جنيه', 'النهاردة']);
      // Anchors before & after the merged span remain intact without shifting!
      expect(aligned[0].start, 0.0);
      expect(aligned[0].end, 0.5);
      expect(aligned[0].isEstimatedTiming, isFalse);

      expect(aligned[1].text, '150');
      expect(aligned[1].start, closeTo(0.5, 0.01));
      expect(aligned[1].end, closeTo(1.6, 0.01));
      expect(aligned[1].isEstimatedTiming, isTrue);

      expect(aligned[2].start, 1.6);
      expect(aligned[2].end, 2.2);
      expect(aligned[2].isEstimatedTiming, isFalse);

      expect(aligned[3].start, 2.2);
      expect(aligned[3].end, 2.9);
    });
  });

  group('CaptionEditorLogic Smart Grouping & Timeline Operations', () {
    test('smart grouping keeps price+currency, quantity+unit, and negation phrases together', () {
      const tokens = [
        WordToken(index: 0, text: 'عندنا', start: 0.0, end: 0.3),
        WordToken(index: 1, text: 'عرض', start: 0.3, end: 0.6),
        WordToken(index: 2, text: '3', start: 0.6, end: 0.9),
        WordToken(index: 3, text: 'كيلو', start: 0.9, end: 1.2),
        WordToken(index: 4, text: 'البانيه', start: 1.2, end: 1.5),
        WordToken(index: 5, text: 'بـ', start: 1.5, end: 1.7),
        WordToken(index: 6, text: '150', start: 1.7, end: 2.0),
        WordToken(index: 7, text: 'جنيه', start: 2.0, end: 2.4),
        // Natural pause after جنيه
        WordToken(index: 8, text: 'ومش', start: 3.3, end: 3.6),
        WordToken(index: 9, text: 'تلاقي', start: 3.6, end: 3.9),
        WordToken(index: 10, text: 'كده', start: 3.9, end: 4.2),
      ];

      final blocks = CaptionEditorLogic.autoGroupTokens(
        tokens,
        maxWordsPerBlock: 4,
        groupingMode: GroupingMode.smart,
      );

      // Should never split "150" from "جنيه" or "3" from "كيلو" across blocks.
      for (final block in blocks) {
        final words = block.words.map((w) => w.text).toList();
        if (words.contains('3')) {
          expect(words.contains('كيلو'), isTrue);
        }
        if (words.contains('150')) {
          expect(words.contains('جنيه'), isTrue);
        }
      }
    });

    test('shiftAllTimings clamps to >= 0 and <= videoDurationSeconds', () {
      const blocks = [
        CaptionBlock(
          id: 'b1',
          words: [
            WordToken(index: 0, text: 'أول', start: 0.2, end: 0.8),
            WordToken(index: 1, text: 'سطر', start: 0.8, end: 1.5),
          ],
        ),
        CaptionBlock(
          id: 'b2',
          words: [
            WordToken(index: 2, text: 'تاني', start: 3.5, end: 4.5),
          ],
        ),
      ];

      final shiftedBack = CaptionEditorLogic.shiftAllTimings(
        blocks,
        -0.5,
        videoDurationSeconds: 5.0,
      );
      expect(shiftedBack.first.start, 0.0);
      expect(shiftedBack.first.words.first.start, greaterThanOrEqualTo(0.0));

      final shiftedForward = CaptionEditorLogic.shiftAllTimings(
        blocks,
        1.0,
        videoDurationSeconds: 5.0,
      );
      expect(shiftedForward.last.end, 5.0);
    });

    test('updateBlockTiming clamps overlaps when allowOverlap is false and blocks inversion', () {
      const blocks = [
        CaptionBlock(
          id: 'b1',
          words: [WordToken(index: 0, text: 'أول', start: 0.5, end: 1.5)],
        ),
        CaptionBlock(
          id: 'b2',
          words: [WordToken(index: 1, text: 'تاني', start: 1.6, end: 2.6)],
        ),
      ];

      // Attempt to extend b1 past b2.start (1.6)
      final nonOverlap = CaptionEditorLogic.updateBlockTiming(
        blocks,
        0,
        0.5,
        2.4,
        videoDurationSeconds: 5.0,
        allowOverlap: false,
      );
      expect(nonOverlap[0].end, lessThanOrEqualTo(1.6));

      // Inverted start/end collapses safely to minDuration
      final inverted = CaptionEditorLogic.updateBlockTiming(
        blocks,
        1,
        3.0,
        2.0,
        videoDurationSeconds: 5.0,
      );
      expect(inverted[1].end, greaterThan(inverted[1].start));
    });
  });
}
