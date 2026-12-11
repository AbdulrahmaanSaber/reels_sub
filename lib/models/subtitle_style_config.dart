import 'package:flutter/material.dart';

/// Display mode for how timed captions appear in preview and burned ASS output.
enum TemplateType {
  cumulative(
    label: 'Cumulative',
    description: 'Words build up line-by-line inside each block',
  ),
  wordByWord(
    label: 'Word-by-Word',
    description: 'Single bold word pop synced to speech',
  ),
  fullBlock(
    label: 'Full Block',
    description: 'Entire block shown at once with custom line breaks',
  );

  const TemplateType({required this.label, required this.description});

  final String label;
  final String description;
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
  ),
  classicWhiteGold(
    label: 'White & Gold',
    font: SubtitleFont.cairo,
    fontSize: 72.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFFFFD600,
    outlineThickness: 5.5,
    marginV: 320,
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
  });

  final String label;
  final SubtitleFont font;
  final double fontSize;
  final int textColorArgb;
  final int outlineColorArgb;
  final int highlightColorArgb;
  final double outlineThickness;
  final int marginV;
}

/// Visual styling and grouping configuration for subtitles.
@immutable
class SubtitleStyleConfig {
  const SubtitleStyleConfig({
    this.templateType = TemplateType.cumulative,
    this.font = SubtitleFont.cairo,
    this.fontSize = 82.0,
    this.textColorArgb = 0xFFFF1414,
    this.outlineColorArgb = 0xFFFFFFFF,
    this.highlightColorArgb = 0xFFFF0000,
    this.outlineThickness = 7.0,
    this.marginV = 380,
    this.maxWordsPerBlock = 7,
  });

  final TemplateType templateType;
  final SubtitleFont font;
  final double fontSize;
  final int textColorArgb;
  final int outlineColorArgb;
  final int highlightColorArgb;
  final double outlineThickness;
  final int marginV;
  final int maxWordsPerBlock;

  Color get textColor => Color(textColorArgb);
  Color get outlineColor => Color(outlineColorArgb);
  Color get highlightColor => Color(highlightColorArgb);

  SubtitleStyleConfig applyPreset(SubtitleStylePreset preset) {
    return copyWith(
      font: preset.font,
      fontSize: preset.fontSize,
      textColorArgb: preset.textColorArgb,
      outlineColorArgb: preset.outlineColorArgb,
      highlightColorArgb: preset.highlightColorArgb,
      outlineThickness: preset.outlineThickness,
      marginV: preset.marginV,
    );
  }

  SubtitleStyleConfig copyWith({
    TemplateType? templateType,
    SubtitleFont? font,
    double? fontSize,
    int? textColorArgb,
    int? outlineColorArgb,
    int? highlightColorArgb,
    double? outlineThickness,
    int? marginV,
    int? maxWordsPerBlock,
  }) {
    return SubtitleStyleConfig(
      templateType: templateType ?? this.templateType,
      font: font ?? this.font,
      fontSize: fontSize ?? this.fontSize,
      textColorArgb: textColorArgb ?? this.textColorArgb,
      outlineColorArgb: outlineColorArgb ?? this.outlineColorArgb,
      highlightColorArgb: highlightColorArgb ?? this.highlightColorArgb,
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
        other.font == font &&
        other.fontSize == fontSize &&
        other.textColorArgb == textColorArgb &&
        other.outlineColorArgb == outlineColorArgb &&
        other.highlightColorArgb == highlightColorArgb &&
        other.outlineThickness == outlineThickness &&
        other.marginV == marginV &&
        other.maxWordsPerBlock == maxWordsPerBlock;
  }

  @override
  int get hashCode => Object.hash(
        templateType,
        font,
        fontSize,
        textColorArgb,
        outlineColorArgb,
        highlightColorArgb,
        outlineThickness,
        marginV,
        maxWordsPerBlock,
      );
}
