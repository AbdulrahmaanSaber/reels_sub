import 'package:flutter/material.dart';

/// Display mode for how timed captions appear in preview and burned ASS output.
enum TemplateType {
  cumulative(
    label: 'Cumulative',
    description: 'Words build up line-by-line inside each block',
  ),
  karaokeHighlight(
    label: 'Karaoke Glow',
    description: 'Full block shown while active word pops in highlight color',
  ),
  wordByWord(
    label: 'Word-by-Word',
    description: 'Single bold word pop synced to speech',
  ),
  boxHighlight(
    label: 'Hormozi Box',
    description: 'Bold background box with active spoken word highlight',
  ),
  focusFade(
    label: 'Focus Dim',
    description: 'Soft dimmed words with crisp glowing active spoken word',
  ),
  fullBlock(
    label: 'Full Block',
    description: 'Entire block shown at once with custom line breaks',
  );

  const TemplateType({required this.label, required this.description});

  final String label;
  final String description;
}

/// Entrance transition applied when a subtitle event appears.
enum CaptionAnimation {
  pop(label: 'Pop'),
  bounce(label: 'Bounce'),
  fade(label: 'Fade'),
  slideUp(label: 'Slide Up'),
  zoomIn(label: 'Zoom Blur'),
  none(label: 'None');

  const CaptionAnimation({required this.label});

  final String label;
}

/// Bundled Arabic Bold fonts registered in pubspec and copied for libass.
enum SubtitleFont {
  cairo(
    displayName: 'Cairo',
    fontFamily: 'Cairo',
    assetFileName: 'Cairo-Bold.ttf',
  ),
  tajawal(
    displayName: 'Tajawal',
    fontFamily: 'Tajawal',
    assetFileName: 'Tajawal-Bold.ttf',
  ),
  alexandria(
    displayName: 'Alexandria',
    fontFamily: 'Alexandria',
    assetFileName: 'Alexandria-Bold.ttf',
  );

  const SubtitleFont({
    required this.displayName,
    required this.fontFamily,
    required this.assetFileName,
  });

  final String displayName;
  final String fontFamily;
  final String assetFileName;
}

/// One-tap visual presets for Reels subtitles.
enum SubtitleStylePreset {
  redOffers(
    label: 'Red Offers',
    font: SubtitleFont.cairo,
    fontSize: 82.0,
    textColorArgb: 0xFFFF1414,
    outlineColorArgb: 0xFFFFFFFF,
    highlightColorArgb: 0xFFFF0000,
    outlineThickness: 7.0,
    marginV: 380,
    templateType: TemplateType.cumulative,
    animation: CaptionAnimation.pop,
  ),
  hormoziGold(
    label: 'Hormozi Gold',
    font: SubtitleFont.cairo,
    fontSize: 76.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFFFFD600,
    outlineThickness: 6.0,
    marginV: 360,
    templateType: TemplateType.karaokeHighlight,
    animation: CaptionAnimation.bounce,
  ),
  podcastBox(
    label: 'Podcast Box',
    font: SubtitleFont.tajawal,
    fontSize: 70.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFF00E676,
    outlineThickness: 4.0,
    marginV: 340,
    templateType: TemplateType.boxHighlight,
    animation: CaptionAnimation.fade,
    boxColorArgb: 0xCC000000,
  ),
  neonCyber(
    label: 'Neon Cyber',
    font: SubtitleFont.alexandria,
    fontSize: 74.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF3A0CA3,
    highlightColorArgb: 0xFF00E5FF,
    outlineThickness: 6.0,
    marginV: 360,
    templateType: TemplateType.focusFade,
    animation: CaptionAnimation.zoomIn,
  ),
  yellowStreet(
    label: 'Yellow Street',
    font: SubtitleFont.alexandria,
    fontSize: 76.0,
    textColorArgb: 0xFFFFD600,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFFFF3B30,
    outlineThickness: 6.0,
    marginV: 340,
    templateType: TemplateType.cumulative,
    animation: CaptionAnimation.pop,
  ),
  cleanMinimal(
    label: 'Clean Minimal',
    font: SubtitleFont.tajawal,
    fontSize: 68.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF111111,
    highlightColorArgb: 0xFF38BDF8,
    outlineThickness: 3.5,
    marginV: 320,
    templateType: TemplateType.fullBlock,
    animation: CaptionAnimation.slideUp,
  );

  const SubtitleStylePreset({
    required this.label,
    required this.font,
    required this.fontSize,
    required this.textColorArgb,
    required this.outlineColorArgb,
    required this.highlightColorArgb,
    required this.outlineThickness,
    required this.marginV,
    required this.templateType,
    required this.animation,
    this.boxColorArgb = 0xCC000000,
  });

  final String label;
  final SubtitleFont font;
  final double fontSize;
  final int textColorArgb;
  final int outlineColorArgb;
  final int highlightColorArgb;
  final double outlineThickness;
  final int marginV;
  final TemplateType templateType;
  final CaptionAnimation animation;
  final int boxColorArgb;
}

/// Visual styling and grouping configuration for subtitles.
@immutable
class SubtitleStyleConfig {
  const SubtitleStyleConfig({
    this.templateType = TemplateType.cumulative,
    this.animation = CaptionAnimation.pop,
    this.font = SubtitleFont.cairo,
    this.fontSize = 82.0,
    this.textColorArgb = 0xFFFF1414,
    this.outlineColorArgb = 0xFFFFFFFF,
    this.highlightColorArgb = 0xFFFF0000,
    this.boxColorArgb = 0xCC000000,
    this.outlineThickness = 7.0,
    this.marginV = 380,
    this.maxWordsPerBlock = 7,
  });

  final TemplateType templateType;
  final CaptionAnimation animation;
  final SubtitleFont font;
  final double fontSize;
  final int textColorArgb;
  final int outlineColorArgb;
  final int highlightColorArgb;
  final int boxColorArgb;
  final double outlineThickness;
  final int marginV;
  final int maxWordsPerBlock;

  Color get textColor => Color(textColorArgb);
  Color get outlineColor => Color(outlineColorArgb);
  Color get highlightColor => Color(highlightColorArgb);
  Color get boxColor => Color(boxColorArgb);

  SubtitleStyleConfig applyPreset(SubtitleStylePreset preset) {
    return copyWith(
      templateType: preset.templateType,
      animation: preset.animation,
      font: preset.font,
      fontSize: preset.fontSize,
      textColorArgb: preset.textColorArgb,
      outlineColorArgb: preset.outlineColorArgb,
      highlightColorArgb: preset.highlightColorArgb,
      boxColorArgb: preset.boxColorArgb,
      outlineThickness: preset.outlineThickness,
      marginV: preset.marginV,
    );
  }

  SubtitleStyleConfig copyWith({
    TemplateType? templateType,
    CaptionAnimation? animation,
    SubtitleFont? font,
    double? fontSize,
    int? textColorArgb,
    int? outlineColorArgb,
    int? highlightColorArgb,
    int? boxColorArgb,
    double? outlineThickness,
    int? marginV,
    int? maxWordsPerBlock,
  }) {
    return SubtitleStyleConfig(
      templateType: templateType ?? this.templateType,
      animation: animation ?? this.animation,
      font: font ?? this.font,
      fontSize: fontSize ?? this.fontSize,
      textColorArgb: textColorArgb ?? this.textColorArgb,
      outlineColorArgb: outlineColorArgb ?? this.outlineColorArgb,
      highlightColorArgb: highlightColorArgb ?? this.highlightColorArgb,
      boxColorArgb: boxColorArgb ?? this.boxColorArgb,
      outlineThickness: outlineThickness ?? this.outlineThickness,
      marginV: marginV ?? this.marginV,
      maxWordsPerBlock: maxWordsPerBlock ?? this.maxWordsPerBlock,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SubtitleStyleConfig &&
        other.templateType == templateType &&
        other.animation == animation &&
        other.font == font &&
        other.fontSize == fontSize &&
        other.textColorArgb == textColorArgb &&
        other.outlineColorArgb == outlineColorArgb &&
        other.highlightColorArgb == highlightColorArgb &&
        other.boxColorArgb == boxColorArgb &&
        other.outlineThickness == outlineThickness &&
        other.marginV == marginV &&
        other.maxWordsPerBlock == maxWordsPerBlock;
  }

  @override
  int get hashCode => Object.hash(
        templateType,
        animation,
        font,
        fontSize,
        textColorArgb,
        outlineColorArgb,
        highlightColorArgb,
        boxColorArgb,
        outlineThickness,
        marginV,
        maxWordsPerBlock,
      );
}
