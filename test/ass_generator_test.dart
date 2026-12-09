import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/ass_generator.dart';

void main() {
  test('argbToAssColor converts Flutter ARGB to ASS BGR hex', () {
    expect(AssGenerator.argbToAssColor(0xFFFFFFFF), '&H00FFFFFF');
    expect(AssGenerator.argbToAssColor(0xFFFF0000), '&H000000FF');
    expect(AssGenerator.argbToAssColor(0xFFFFD600), '&H0000D6FF');
    expect(AssGenerator.argbToAssColor(0x80000000), '&H7F000000');
  });

  test('formatAssTimestamp formats H:MM:SS.cc correctly', () {
    expect(AssGenerator.formatAssTimestamp(0.0), '0:00:00.00');
    expect(AssGenerator.formatAssTimestamp(65.25), '0:01:05.25');
    expect(AssGenerator.formatAssTimestamp(3661.5), '1:01:01.50');
  });

  test('generateAss adapts PlayRes to vertical/horizontal and emits \\N + highlight tags', () {
    const blocks = [
      CaptionBlock(
        id: 'b0',
        words: [
          WordToken(index: 0, text: 'كيلو', start: 0.2, end: 0.6),
          WordToken(
            index: 1,
            text: '1200',
            start: 0.6,
            end: 1.0,
            startsNewLine: true,
          ),
          WordToken(index: 2, text: 'جنيه', start: 1.0, end: 1.5),
        ],
      ),
    ];

    const style = SubtitleStyleConfig(
      templateType: TemplateType.cumulative,
      font: SubtitleFont.cairo,
      fontSize: 70,
      marginV: 300,
    );

    final verticalAss = AssGenerator.generateAss(
      blocks: blocks,
      style: style,
      videoWidth: 1080,
      videoHeight: 1920,
    );

    expect(verticalAss, contains('PlayResX: 1080'));
    expect(verticalAss, contains('PlayResY: 1920'));
    expect(verticalAss, contains('Style: Default,Cairo,70,'));
    expect(verticalAss, contains(r'\N'));
    expect(verticalAss, contains(r'{\c&H0000D6FF\fs83}'));
    expect(verticalAss, contains('\u200F'));

    final horizontalAss = AssGenerator.generateAss(
      blocks: blocks,
      style: style.copyWith(templateType: TemplateType.wordByWord),
      videoWidth: 1920,
      videoHeight: 1080,
    );
    expect(horizontalAss, contains('PlayResX: 1920'));
    expect(horizontalAss, contains('PlayResY: 1080'));
    expect(horizontalAss, contains('Dialogue: 0,0:00:00.20,0:00:00.60,Highlight,'));

    final fullBlockAss = AssGenerator.generateAss(
      blocks: [blocks.first.copyWith(isHighlighted: true)],
      style: style.copyWith(templateType: TemplateType.fullBlock),
      videoWidth: 1080,
      videoHeight: 1920,
    );
    expect(fullBlockAss, contains('Dialogue: 0,0:00:00.20,0:00:01.50,Highlight,'));
    expect(fullBlockAss, contains(r'\N'));
  });
}
