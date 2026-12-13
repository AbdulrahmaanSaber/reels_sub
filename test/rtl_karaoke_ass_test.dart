import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/models/canonical_render_spec.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/ass_generator.dart';
import 'package:reels_sub/services/caption_editor_logic.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';

CaptionBlock _makeBlock(
  String id,
  List<String> words, {
  Set<int> newlineAt = const {},
  double step = 0.5,
  double offset = 0.0,
}) {
  return CaptionBlock(
    id: id,
    words: List<WordToken>.generate(words.length, (i) {
      return WordToken(
        index: i,
        text: words[i],
        start: offset + i * step,
        end: offset + (i + 1) * step,
        startsNewLine: newlineAt.contains(i),
      );
    }),
  );
}

void main() {
  group('RTL Karaoke Export & Canonical Word Event Parity', () {
    final goldenStyle = const SubtitleStyleConfig().applyPreset(
      SubtitleStylePreset.goldenKaraokeFocus,
    );

    test('all ASS styles emit Encoding = -1 for unified libass FriBidi RTL paragraph layout', () {
      final ass = AssGenerator.generateAss(
        blocks: [
          _makeBlock('b0', ['عندنا', 'النهارده', 'أفضل', 'عروض']),
        ],
        style: goldenStyle,
        videoWidth: 1080,
        videoHeight: 1920,
      );

      final styleLines = ass
          .split('\n')
          .where((l) => l.startsWith('Style: '))
          .toList();
      expect(styleLines, isNotEmpty);
      for (final line in styleLines) {
        expect(line, endsWith(',-1'));
      }
    });

    test('CanonicalRenderSpec.buildActiveWordEvents & resolveActiveWordEventAt match ASS event progression', () {
      final block = _makeBlock('b0', ['وربع', 'ما', 'شاء', 'الله']);
      final events = CanonicalRenderSpec.buildActiveWordEvents(block);
      expect(events.length, 4);
      expect(events.map((e) => e.activeWordPos).toList(), [0, 1, 2, 3]);

      expect(
        CanonicalRenderSpec.resolveActiveWordEventAt(block, 0.2)?.activeWordPos,
        0,
      );
      expect(
        CanonicalRenderSpec.resolveActiveWordEventAt(block, 0.7)?.activeWordPos,
        1,
      );
      expect(
        CanonicalRenderSpec.resolveActiveWordEventAt(block, 1.2)?.activeWordPos,
        2,
      );
      expect(
        CanonicalRenderSpec.resolveActiveWordEventAt(block, 1.7)?.activeWordPos,
        3,
      );

      final ass = AssGenerator.generateAss(
        blocks: [block],
        style: goldenStyle,
        videoWidth: 1080,
        videoHeight: 1920,
      );
      final dialogues = ass
          .split('\n')
          .where((l) => l.startsWith('Dialogue: 0,'))
          .toList();
      expect(dialogues.length, 4);

      // Each event keeps full logical Arabic text intact while moving active highlight sequentially
      expect(dialogues[0], contains(r'\c&H00008CFF\fs78}وربع{'));
      expect(dialogues[1], contains(r'\c&H00008CFF\fs78}ما{'));
      expect(dialogues[2], contains(r'\c&H00008CFF\fs78}شاء{'));
      expect(dialogues[3], contains(r'\c&H00008CFF\fs78}الله{'));
      for (final d in dialogues) {
        expect(d, contains('وربع'));
        expect(d, contains('ما'));
        expect(d, contains('شاء'));
        expect(d, contains('الله'));
      }
    });

    test('all 11 Arabic & mixed RTL regression cases render valid logical highlight events', () {
      final cases = <String, ({List<CaptionBlock> blocks, SubtitleStyleConfig style})>{
        '1_pure_arabic': (
          blocks: [
            _makeBlock('c1', ['عندنا', 'النهارده', 'أفضل', 'عروض', 'الفراخ']),
          ],
          style: goldenStyle,
        ),
        '2_western_numerals': (
          blocks: [
            _makeBlock('c2', ['كيلو', 'البانيه', 'بـ', '150', 'جنيه']),
          ],
          style: goldenStyle,
        ),
        '3_arabic_indic_numerals': (
          blocks: [
            _makeBlock('c3', ['3', 'كيلو', 'فراخ', 'بسعر', '250', 'جنيه']),
          ],
          style: goldenStyle.copyWith(numeralStyle: NumeralStyle.arabicIndic),
        ),
        '4_arabic_and_english_mid': (
          blocks: [
            _makeBlock('c4', ['عرض', 'النهارده', 'Fresh', 'Chicken']),
          ],
          style: goldenStyle,
        ),
        '5_leading_english_pov': (
          blocks: [
            _makeBlock('c5', ['POV:', 'لما', 'تلاقي', 'السعر', 'ده']),
          ],
          style: goldenStyle,
        ),
        '6_multiline': (
          blocks: [
            _makeBlock(
              'c6',
              ['عندنا', 'النهارده', 'كيلو', 'البانيه', 'بـ150', 'جنيه'],
              newlineAt: {2},
            ),
          ],
          style: goldenStyle,
        ),
        '7_repeated_words': (
          blocks: [
            _makeBlock('c7', ['كيلو', 'على', 'كيلو']),
          ],
          style: goldenStyle,
        ),
        '8_single_word': (
          blocks: [
            _makeBlock('c8', ['جنيه']),
          ],
          style: goldenStyle,
        ),
        '9_two_to_four_words': (
          blocks: [
            _makeBlock('c9', ['وربع', 'ما', 'شاء', 'الله']),
          ],
          style: goldenStyle,
        ),
        '10_manual_adjusted_timing': (
          blocks: CaptionEditorLogic.updateBlockTiming(
            [_makeBlock('c10', ['السلام', 'عليكم', 'ورحمة', 'الله'])],
            0,
            1.20,
            3.60,
          ),
          style: goldenStyle,
        ),
        '11_cumulative_template': (
          blocks: [
            _makeBlock('c11', ['أقوى', 'عرض', 'في', 'مصر']),
          ],
          style: const SubtitleStyleConfig(
            templateType: TemplateType.cumulative,
          ),
        ),
      };

      for (final entry in cases.entries) {
        final ass = AssGenerator.generateAss(
          blocks: entry.value.blocks,
          style: entry.value.style,
          videoWidth: 1080,
          videoHeight: 1920,
        );
        final dialogues = ass
            .split('\n')
            .where((l) => l.startsWith('Dialogue: 0,'))
            .toList();
        final expectedCount = entry.value.blocks.first.words.length;
        expect(
          dialogues.length,
          expectedCount,
          reason: 'Case ${entry.key} must emit one event per spoken word',
        );
        expect(ass, contains(',-1\n'));

        if (entry.key == '3_arabic_indic_numerals') {
          expect(ass, contains('٣'));
          expect(ass, contains('٢٥٠'));
        }
        if (entry.key == '5_leading_english_pov') {
          for (final d in dialogues) {
            expect(d, contains('\u200F\u2067\u2066POV:\u2069'));
          }
        }
        if (entry.key == '6_multiline') {
          for (final d in dialogues) {
            expect(d, contains(r'\N'));
            // Dimmed color/alpha must re-initialize on each line of multi-line focusFade
            expect(RegExp(r'\\alpha&H8C&').allMatches(d).length, greaterThanOrEqualTo(2));
          }
        }
        if (entry.key == '10_manual_adjusted_timing') {
          expect(dialogues.first, startsWith('Dialogue: 0,0:00:01.20,'));
          expect(dialogues.last, contains(',0:00:03.60,Default,'));
        }
      }
    });
  });
}
