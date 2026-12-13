import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/ass_generator.dart';

void main() {
  test('argbToAssColor converts Flutter ARGB to ASS BGR hex', () {
    expect(AssGenerator.argbToAssColor(0xFFFFFFFF), '&H00FFFFFF');
    expect(AssGenerator.argbToAssColor(0xFFFF1414), '&H001414FF');
    expect(AssGenerator.argbToAssColor(0xFFFF0000), '&H000000FF');
    expect(AssGenerator.argbToAssColor(0xFFFFD600), '&H0000D6FF');
    expect(AssGenerator.argbToAssColor(0x80000000), '&H7F000000');
  });

  test('formatAssTimestamp formats H:MM:SS.cc correctly', () {
    expect(AssGenerator.formatAssTimestamp(0.0), '0:00:00.00');
    expect(AssGenerator.formatAssTimestamp(65.25), '0:01:05.25');
    expect(AssGenerator.formatAssTimestamp(3661.5), '1:01:01.50');
  });

  test('generateAss uses 2ed63c2f default style, pop-in animations, RLM on digit lines, and PlayRes', () {
    const blocks = [
      CaptionBlock(
        id: 'b0',
        words: [
          WordToken(index: 0, text: '10', start: 0.2, end: 0.6),
          WordToken(
            index: 1,
            text: 'كيلو',
            start: 0.6,
            end: 1.0,
            startsNewLine: true,
          ),
          WordToken(index: 2, text: 'بـ1400', start: 1.0, end: 1.5),
        ],
      ),
    ];

    const defaultStyle = SubtitleStyleConfig();
    final verticalAss = AssGenerator.generateAss(
      blocks: blocks,
      style: defaultStyle,
      videoWidth: 1080,
      videoHeight: 1920,
    );

    expect(verticalAss, contains('PlayResX: 1080'));
    expect(verticalAss, contains('PlayResY: 1920'));
    expect(
      verticalAss,
      contains('Style: Default,Cairo,82,&H001414FF,&H001414FF,&H00FFFFFF,&H90000000,-1,0,0,0,100,100,0,0,1,7.0,4.0,2,45,45,380,-1'),
    );
    expect(
      verticalAss,
      contains('Style: Highlight,Cairo,102,&H000000FF,&H000000FF,&H00FFFFFF,&HA0000000,-1,0,0,0,100,100,0,0,1,9.0,5.0,2,45,45,380,-1'),
    );
    expect(verticalAss, contains(r'{\fscx95\fscy95\t(0,60,\fscx100\fscy100)}'));
    expect(verticalAss, contains(r'\N'));
    expect(verticalAss, contains('\u200F'));

    final horizontalAss = AssGenerator.generateAss(
      blocks: blocks,
      style: defaultStyle.copyWith(templateType: TemplateType.wordByWord),
      videoWidth: 1920,
      videoHeight: 1080,
    );
    expect(horizontalAss, contains('PlayResX: 1920'));
    expect(horizontalAss, contains('PlayResY: 1080'));
    expect(horizontalAss, contains('Dialogue: 0,0:00:00.20,0:00:00.60,Highlight,'));
    expect(
      horizontalAss,
      contains(r'{\fscx90\fscy90\t(0,70,\fscx104\fscy104)\t(70,130,\fscx100\fscy100)}'),
    );

    final fullBlockAss = AssGenerator.generateAss(
      blocks: [blocks.first.copyWith(isHighlighted: true)],
      style: defaultStyle.copyWith(templateType: TemplateType.fullBlock),
      videoWidth: 1080,
      videoHeight: 1920,
    );
    expect(fullBlockAss, contains('Dialogue: 0,0:00:00.20,0:00:01.50,Highlight,'));
    expect(fullBlockAss, contains(r'\N'));
  });

  test('generateAss supports karaokeHighlight, boxHighlight BorderStyle=3, focusFade, and new animations', () {
    const blocks = [
      CaptionBlock(
        id: 'b0',
        words: [
          WordToken(index: 0, text: 'عرض', start: 0.0, end: 0.4),
          WordToken(
            index: 1,
            text: 'كيلو',
            start: 0.4,
            end: 0.9,
            startsNewLine: true,
          ),
        ],
      ),
    ];

    const base = SubtitleStyleConfig();

    final karaokeAss = AssGenerator.generateAss(
      blocks: blocks,
      style: base.copyWith(
        templateType: TemplateType.karaokeHighlight,
        animation: CaptionAnimation.bounce,
      ),
      videoWidth: 1080,
      videoHeight: 1920,
    );
    expect(karaokeAss, contains(r'\fscx75\fscy75\t(0,80,\fscx112\fscy112)'));
    expect(karaokeAss, contains(r'\c&H000000FF\fs'));

    final boxAss = AssGenerator.generateAss(
      blocks: blocks,
      style: base.copyWith(
        templateType: TemplateType.boxHighlight,
        animation: CaptionAnimation.fade,
        boxColorArgb: 0xCC000000,
      ),
      videoWidth: 1080,
      videoHeight: 1920,
    );
    // BorderStyle 3 = opaque box in ASS
    expect(boxAss, contains(',3,10.0,0.0,2,'));
    expect(boxAss, contains(r'{\fad(120,80)}'));

    final focusAss = AssGenerator.generateAss(
      blocks: blocks,
      style: base.copyWith(
        templateType: TemplateType.focusFade,
        animation: CaptionAnimation.zoomIn,
      ),
      videoWidth: 1080,
      videoHeight: 1920,
    );
    expect(focusAss, contains(r'\alpha&H8C&'));
    expect(focusAss, contains(r'\alpha&H00&'));
    expect(focusAss, contains(r'\fscx122\fscy122\blur3'));

    final slideAss = AssGenerator.generateAss(
      blocks: blocks,
      style: base.copyWith(
        templateType: TemplateType.fullBlock,
        animation: CaptionAnimation.slideUp,
      ),
      videoWidth: 1080,
      videoHeight: 1920,
    );
    expect(slideAss, contains(r'\move(540,1578,540,1540,0,140)'));
  });

  test('orangeStickerPop uses Lalezar, #FF7A00, white outline, and deterministic rotation', () {
    final style = const SubtitleStyleConfig().applyPreset(
      SubtitleStylePreset.orangeStickerPop,
    );
    const blocks = [
      CaptionBlock(
        id: 'b_pop',
        words: [
          WordToken(index: 0, text: 'عروض', start: 0.2, end: 0.6),
          WordToken(index: 1, text: 'النهاردة', start: 0.6, end: 1.1),
        ],
      ),
      CaptionBlock(
        id: 'b_pop_2',
        words: [
          WordToken(index: 2, text: '150', start: 1.2, end: 1.6),
          WordToken(index: 3, text: 'جنيه', start: 1.6, end: 2.0),
        ],
      ),
    ];

    final ass1 = AssGenerator.generateAss(
      blocks: blocks,
      style: style,
      videoWidth: 1080,
      videoHeight: 1920,
    );
    final ass2 = AssGenerator.generateAss(
      blocks: blocks,
      style: style,
      videoWidth: 1080,
      videoHeight: 1920,
    );

    expect(ass1, ass2);
    expect(ass1, contains('Style: Default,Lalezar,'));
    expect(ass1, contains('&H00007AFF')); // #FF7A00 in ASS BGR
    expect(ass1, contains('&H00FFFFFF')); // White outline
    expect(ass1, contains(r'\frz'));
  });

  test('goldenKaraokeFocus dims inactive words to 45% opacity and highlights active in #FF8C00', () {
    final style = const SubtitleStyleConfig().applyPreset(
      SubtitleStylePreset.goldenKaraokeFocus,
    );
    const blocks = [
      CaptionBlock(
        id: 'b_gk',
        words: [
          WordToken(index: 0, text: 'عرض', start: 0.0, end: 0.5),
          WordToken(index: 1, text: 'طازة', start: 0.5, end: 1.0),
          WordToken(index: 2, text: 'جدا', start: 1.0, end: 1.5),
        ],
      ),
    ];

    final ass = AssGenerator.generateAss(
      blocks: blocks,
      style: style,
      videoWidth: 1080,
      videoHeight: 1920,
    );

    expect(ass, contains(r'\alpha&H8C&'));
    expect(ass, contains(r'\c&H00008CFF\fs')); // #FF8C00 in ASS BGR
    expect(ass, contains(r'\alpha&H00&'));
  });

  test('commercialPriceImpact highlights price and renders opening hook on Layer 1', () {
    final style = const SubtitleStyleConfig().applyPreset(
      SubtitleStylePreset.commercialPriceImpact,
    );
    const blocks = [
      CaptionBlock(
        id: 'b_price',
        words: [
          WordToken(index: 0, text: '100%', start: 0.0, end: 0.4),
          WordToken(index: 1, text: 'Fresh', start: 0.4, end: 0.8),
          WordToken(index: 2, text: 'عرض', start: 0.8, end: 1.2),
          WordToken(index: 3, text: '1300', start: 1.2, end: 1.6),
          WordToken(index: 4, text: 'جنيه', start: 1.6, end: 2.0),
        ],
      ),
    ];
    final hook = OverlayLayer.openingHook(
      text: 'POV: لما تلاقي عروض فراخ بالسعر ده',
      durationSeconds: 3.5,
    );

    final ass = AssGenerator.generateAss(
      blocks: blocks,
      style: style,
      videoWidth: 1080,
      videoHeight: 1920,
      overlays: [hook],
      videoDurationSeconds: 10.0,
    );

    expect(ass, contains('Style: Highlight,'));
    expect(ass, contains('100%'));
    expect(ass, contains('Fresh'));
    expect(ass, contains('1300'));
    expect(ass, contains('Dialogue: 0,'));
    expect(ass, contains('Dialogue: 1,0:00:00.00,0:00:03.50,'));
    expect(ass, contains('\u2067\u2066POV:\u2069 لما تلاقي عروض فراخ بالسعر ده\u2069'));
    expect(ass, isNot(contains('\u200FPOV:')));
  });

  test('leading Latin word inside Arabic caption line uses RLI/LRI isolate instead of RLM', () {
    const blocks = [
      CaptionBlock(
        id: 'b_mix',
        words: [
          WordToken(index: 0, text: 'Fresh', start: 0.0, end: 0.4),
          WordToken(index: 1, text: 'عرض', start: 0.4, end: 0.8),
          WordToken(index: 2, text: 'اليوم', start: 0.8, end: 1.2),
        ],
      ),
    ];

    final ass = AssGenerator.generateAss(
      blocks: blocks,
      style: const SubtitleStyleConfig(templateType: TemplateType.fullBlock),
      videoWidth: 1080,
      videoHeight: 1920,
    );

    expect(ass, contains('\u2067\u2066Fresh\u2069'));
    expect(ass, isNot(contains('\u200FFresh')));
  });

  test('generateSrt produces valid SRT cues preserving line breaks and numeral style', () {
    const blocks = [
      CaptionBlock(
        id: 'b1',
        words: [
          WordToken(index: 0, text: 'كيلو', start: 0.0, end: 0.5),
          WordToken(index: 1, text: 'البانيه', start: 0.5, end: 1.0),
          WordToken(
            index: 2,
            text: '150',
            start: 1.0,
            end: 1.5,
            startsNewLine: true,
          ),
          WordToken(index: 3, text: 'جنيه', start: 1.5, end: 2.0),
        ],
      ),
    ];

    final westernSrt = AssGenerator.generateSrt(blocks);
    expect(westernSrt, contains('1\n00:00:00,000 --> 00:00:02,000\n'));
    expect(westernSrt, contains('كيلو البانيه\n150 جنيه'));

    final arabicSrt = AssGenerator.generateSrt(
      blocks,
      numeralStyle: NumeralStyle.arabicIndic,
    );
    expect(arabicSrt, contains('١٥٠ جنيه'));
  });
}
