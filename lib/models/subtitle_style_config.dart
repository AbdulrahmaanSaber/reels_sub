import 'package:flutter/material.dart';

/// Display mode for how timed captions appear in preview and burned ASS output.
enum TemplateType {
  cumulative(
    label: 'Cumulative',
    labelAr: 'تراكمي',
    description: 'Words build up line-by-line inside each block',
  ),
  karaokeHighlight(
    label: 'Karaoke Glow',
    labelAr: 'كاريوكي متوهج',
    description: 'Full block shown while active word pops in highlight color',
  ),
  wordByWord(
    label: 'Word-by-Word',
    labelAr: 'كلمة بكلمة',
    description: 'Single bold word pop synced to speech',
  ),
  boxHighlight(
    label: 'Hormozi Box',
    labelAr: 'صندوق خلفي',
    description: 'Bold background box with active spoken word highlight',
  ),
  focusFade(
    label: 'Focus Dim',
    labelAr: 'تركيز الكلمة',
    description: 'Soft dimmed words with crisp glowing active spoken word',
  ),
  fullBlock(
    label: 'Full Block',
    labelAr: 'جملة كاملة',
    description: 'Entire block shown at once with custom line breaks',
  );

  const TemplateType({
    required this.label,
    required this.labelAr,
    required this.description,
  });

  final String label;
  final String labelAr;
  final String description;

  static TemplateType fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return TemplateType.cumulative;
  }
}

/// Entrance transition applied when a subtitle event appears.
enum CaptionAnimation {
  pop(label: 'Pop', labelAr: 'بروز سريع'),
  bounce(label: 'Bounce', labelAr: 'ارتداد مرن'),
  fade(label: 'Fade', labelAr: 'تلاشي ناعم'),
  slideUp(label: 'Slide Up', labelAr: 'انزلاق لأعلى'),
  zoomIn(label: 'Zoom Blur', labelAr: 'تكبير وضوح'),
  none(label: 'None', labelAr: 'بدون');

  const CaptionAnimation({required this.label, required this.labelAr});

  final String label;
  final String labelAr;

  static CaptionAnimation fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return CaptionAnimation.pop;
  }
}

/// Bundled Arabic TTF fonts registered in `pubspec.yaml` and copied for libass.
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
  ),
  lalezar(
    displayName: 'Lalezar',
    fontFamily: 'Lalezar',
    assetFileName: 'Lalezar-Regular.ttf',
  ),
  arefRuqaa(
    displayName: 'Aref Ruqaa',
    fontFamily: 'Aref Ruqaa',
    assetFileName: 'ArefRuqaa-Bold.ttf',
  ),
  ibmPlexArabic(
    displayName: 'IBM Plex Arabic',
    fontFamily: 'IBM Plex Sans Arabic',
    assetFileName: 'IBMPlexSansArabic-Bold.ttf',
  );

  const SubtitleFont({
    required this.displayName,
    required this.fontFamily,
    required this.assetFileName,
  });

  final String displayName;
  final String fontFamily;
  final String assetFileName;

  static SubtitleFont fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return SubtitleFont.cairo;
  }
}

enum EmphasisLevel {
  subtle(labelEn: 'Subtle', labelAr: 'هادئ'),
  balanced(labelEn: 'Balanced', labelAr: 'متوازن'),
  strong(labelEn: 'Strong', labelAr: 'قوي');

  const EmphasisLevel({required this.labelEn, required this.labelAr});
  final String labelEn;
  final String labelAr;

  static EmphasisLevel fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return EmphasisLevel.balanced;
  }
}

enum GroupingMode {
  smart(labelEn: 'Smart', labelAr: 'ذكي'),
  fixed(labelEn: 'Fixed', labelAr: 'ثابت'),
  manual(labelEn: 'Manual', labelAr: 'يدوي');

  const GroupingMode({required this.labelEn, required this.labelAr});
  final String labelEn;
  final String labelAr;

  static GroupingMode fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return GroupingMode.smart;
  }
}

enum NumeralStyle {
  western(labelEn: '123 Western', labelAr: '123 إنجليزية'),
  arabicIndic(labelEn: '١٢٣ Arabic', labelAr: '١٢٣ عربية');

  const NumeralStyle({required this.labelEn, required this.labelAr});
  final String labelEn;
  final String labelAr;

  static NumeralStyle fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return NumeralStyle.western;
  }
}

enum CaptionAlignment {
  left,
  center,
  right;

  static CaptionAlignment fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return CaptionAlignment.center;
  }
}

/// 14 curated commercial presets for Egyptian Arabic short-form reels.
enum SubtitleStylePreset {
  orangeStickerPop(
    id: 'orange_sticker_pop',
    label: 'Orange Sticker Pop',
    labelAr: 'ستيكر برتقالي متحرك',
    font: SubtitleFont.lalezar,
    fontSize: 88.0,
    textColorArgb: 0xFFFF7A00,
    outlineColorArgb: 0xFFFFFFFF,
    highlightColorArgb: 0xFFFFD600,
    outlineThickness: 7.5,
    shadowDepth: 4.5,
    marginV: 420,
    templateType: TemplateType.wordByWord,
    animation: CaptionAnimation.bounce,
    enableRotation: true,
    rotationMaxDeg: 4.0,
    recommendedMaxWords: 2,
    emphasisLevel: EmphasisLevel.strong,
  ),
  goldenKaraokeFocus(
    id: 'golden_karaoke_focus',
    label: 'Golden Karaoke Focus',
    labelAr: 'كاريوكي ذهبي متدرج',
    font: SubtitleFont.cairo,
    fontSize: 74.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF101010,
    highlightColorArgb: 0xFFFF8C00,
    inactiveColorArgb: 0xFFFFFFFF,
    inactiveOpacity: 0.45,
    outlineThickness: 5.5,
    shadowDepth: 3.5,
    marginV: 360,
    templateType: TemplateType.focusFade,
    animation: CaptionAnimation.pop,
    recommendedMaxWords: 4,
    emphasisLevel: EmphasisLevel.balanced,
  ),
  boldWhiteSticker(
    id: 'bold_white_sticker',
    label: 'Bold White Sticker',
    labelAr: 'ستيكر أبيض بارز',
    font: SubtitleFont.cairo,
    fontSize: 80.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFFFFD600,
    outlineThickness: 7.5,
    shadowDepth: 4.0,
    marginV: 380,
    templateType: TemplateType.cumulative,
    animation: CaptionAnimation.pop,
    recommendedMaxWords: 3,
    emphasisLevel: EmphasisLevel.balanced,
  ),
  commercialPriceImpact(
    id: 'commercial_price_impact',
    label: 'Commercial Price Impact',
    labelAr: 'إبراز الأسعار والعروض',
    font: SubtitleFont.alexandria,
    fontSize: 76.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF0A0A14,
    highlightColorArgb: 0xFFFFD600,
    outlineThickness: 6.5,
    shadowDepth: 4.5,
    marginV: 380,
    templateType: TemplateType.cumulative,
    animation: CaptionAnimation.bounce,
    recommendedMaxWords: 5,
    emphasisLevel: EmphasisLevel.strong,
  ),
  modernStreetPromo(
    id: 'modern_street_promo',
    label: 'Modern Street Promo',
    labelAr: 'إعلان الشارع السريع',
    font: SubtitleFont.lalezar,
    fontSize: 82.0,
    textColorArgb: 0xFFFFEA00,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFFFF3B30,
    outlineThickness: 7.0,
    shadowDepth: 4.5,
    marginV: 360,
    templateType: TemplateType.karaokeHighlight,
    animation: CaptionAnimation.bounce,
    recommendedMaxWords: 4,
    emphasisLevel: EmphasisLevel.strong,
  ),
  minimalCommercial(
    id: 'minimal_commercial',
    label: 'Minimal Commercial',
    labelAr: 'تجاري نظيف وهادئ',
    font: SubtitleFont.ibmPlexArabic,
    fontSize: 64.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF14141C,
    highlightColorArgb: 0xFF38BDF8,
    outlineThickness: 3.0,
    shadowDepth: 3.0,
    marginV: 320,
    templateType: TemplateType.fullBlock,
    animation: CaptionAnimation.fade,
    recommendedMaxWords: 7,
    emphasisLevel: EmphasisLevel.subtle,
  ),
  redOffers(
    id: 'red_offers',
    label: 'Red Offers',
    labelAr: 'عروض الأحمر والأبيض',
    font: SubtitleFont.cairo,
    fontSize: 82.0,
    textColorArgb: 0xFFFF1414,
    outlineColorArgb: 0xFFFFFFFF,
    highlightColorArgb: 0xFFFF0000,
    outlineThickness: 7.0,
    shadowDepth: 4.0,
    marginV: 380,
    templateType: TemplateType.cumulative,
    animation: CaptionAnimation.pop,
    recommendedMaxWords: 7,
    emphasisLevel: EmphasisLevel.balanced,
  ),
  hormoziGold(
    id: 'hormozi_gold',
    label: 'Hormozi Gold',
    labelAr: 'ذهبي هورموزي',
    font: SubtitleFont.cairo,
    fontSize: 76.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFFFFD600,
    outlineThickness: 6.0,
    shadowDepth: 4.0,
    marginV: 360,
    templateType: TemplateType.karaokeHighlight,
    animation: CaptionAnimation.bounce,
    recommendedMaxWords: 5,
    emphasisLevel: EmphasisLevel.strong,
  ),
  podcastBox(
    id: 'podcast_box',
    label: 'Podcast Box',
    labelAr: 'صندوق البودكاست',
    font: SubtitleFont.tajawal,
    fontSize: 70.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFF00E676,
    boxColorArgb: 0xCC000000,
    outlineThickness: 4.0,
    shadowDepth: 0.0,
    marginV: 340,
    templateType: TemplateType.boxHighlight,
    animation: CaptionAnimation.fade,
    recommendedMaxWords: 6,
    emphasisLevel: EmphasisLevel.balanced,
  ),
  neonCyber(
    id: 'neon_cyber',
    label: 'Neon Cyber',
    labelAr: 'نيون عصري',
    font: SubtitleFont.alexandria,
    fontSize: 74.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF3A0CA3,
    highlightColorArgb: 0xFF00E5FF,
    outlineThickness: 6.0,
    shadowDepth: 4.0,
    marginV: 360,
    templateType: TemplateType.focusFade,
    animation: CaptionAnimation.zoomIn,
    recommendedMaxWords: 5,
    emphasisLevel: EmphasisLevel.balanced,
  ),
  yellowStreet(
    id: 'yellow_street',
    label: 'Yellow Street',
    labelAr: 'أصفر سوقي واضح',
    font: SubtitleFont.alexandria,
    fontSize: 76.0,
    textColorArgb: 0xFFFFD600,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFFFF3B30,
    outlineThickness: 6.0,
    shadowDepth: 4.0,
    marginV: 340,
    templateType: TemplateType.cumulative,
    animation: CaptionAnimation.pop,
    recommendedMaxWords: 6,
    emphasisLevel: EmphasisLevel.balanced,
  ),
  freshMarketGreen(
    id: 'fresh_market_green',
    label: 'Fresh Market',
    labelAr: 'طازج أخضر',
    font: SubtitleFont.tajawal,
    fontSize: 72.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF0B3B24,
    highlightColorArgb: 0xFF00E676,
    boxColorArgb: 0xCC0A2E1A,
    outlineThickness: 5.5,
    shadowDepth: 3.0,
    marginV: 350,
    templateType: TemplateType.karaokeHighlight,
    animation: CaptionAnimation.slideUp,
    recommendedMaxWords: 6,
    emphasisLevel: EmphasisLevel.balanced,
  ),
  classicGold(
    id: 'classic_gold',
    label: 'Classic Calligraphy',
    labelAr: 'رقعة كلاسيك ذهبي',
    font: SubtitleFont.arefRuqaa,
    fontSize: 76.0,
    textColorArgb: 0xFFFFF8E7,
    outlineColorArgb: 0xFF1F140A,
    highlightColorArgb: 0xFFFFB300,
    outlineThickness: 5.5,
    shadowDepth: 4.0,
    marginV: 340,
    templateType: TemplateType.fullBlock,
    animation: CaptionAnimation.fade,
    recommendedMaxWords: 6,
    emphasisLevel: EmphasisLevel.balanced,
  ),
  royalOfferBadge(
    id: 'royal_offer_badge',
    label: 'Royal Offer Box',
    labelAr: 'صندوق العرض الملكي',
    font: SubtitleFont.cairo,
    fontSize: 68.0,
    textColorArgb: 0xFFFFFFFF,
    outlineColorArgb: 0xFF000000,
    highlightColorArgb: 0xFFFFD600,
    boxColorArgb: 0xD96D1B00,
    outlineThickness: 4.0,
    shadowDepth: 0.0,
    marginV: 350,
    templateType: TemplateType.boxHighlight,
    animation: CaptionAnimation.pop,
    recommendedMaxWords: 5,
    emphasisLevel: EmphasisLevel.strong,
  );

  const SubtitleStylePreset({
    required this.id,
    required this.label,
    required this.labelAr,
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
    this.inactiveColorArgb = 0xFFFFFFFF,
    this.inactiveOpacity = 0.45,
    this.shadowDepth = 4.0,
    this.enableRotation = false,
    this.rotationMaxDeg = 3.0,
    this.recommendedMaxWords = 6,
    this.emphasisLevel = EmphasisLevel.balanced,
  });

  final String id;
  final String label;
  final String labelAr;
  final SubtitleFont font;
  final double fontSize;
  final int textColorArgb;
  final int outlineColorArgb;
  final int highlightColorArgb;
  final int boxColorArgb;
  final int inactiveColorArgb;
  final double inactiveOpacity;
  final double outlineThickness;
  final double shadowDepth;
  final int marginV;
  final TemplateType templateType;
  final CaptionAnimation animation;
  final bool enableRotation;
  final double rotationMaxDeg;
  final int recommendedMaxWords;
  final EmphasisLevel emphasisLevel;

  static SubtitleStylePreset? fromId(String? id) {
    for (final p in values) {
      if (p.id == id || p.name == id) return p;
    }
    return null;
  }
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
    this.inactiveColorArgb = 0xFFFFFFFF,
    this.inactiveOpacity = 0.45,
    this.outlineThickness = 7.0,
    this.shadowDepth = 4.0,
    this.shadowColorArgb = 0x90000000,
    this.marginV = 380,
    this.posXPercent = 0.5,
    this.enableRotation = false,
    this.rotationMaxDeg = 3.0,
    this.maxWordsPerBlock = 7,
    this.alignment = CaptionAlignment.center,
    this.emphasisLevel = EmphasisLevel.balanced,
    this.groupingMode = GroupingMode.smart,
    this.numeralStyle = NumeralStyle.western,
  });

  final TemplateType templateType;
  final CaptionAnimation animation;
  final SubtitleFont font;
  final double fontSize;
  final int textColorArgb;
  final int outlineColorArgb;
  final int highlightColorArgb;
  final int boxColorArgb;
  final int inactiveColorArgb;
  final double inactiveOpacity;
  final double outlineThickness;
  final double shadowDepth;
  final int shadowColorArgb;
  final int marginV;
  final double posXPercent;
  final bool enableRotation;
  final double rotationMaxDeg;
  final int maxWordsPerBlock;
  final CaptionAlignment alignment;
  final EmphasisLevel emphasisLevel;
  final GroupingMode groupingMode;
  final NumeralStyle numeralStyle;

  Color get textColor => Color(textColorArgb);
  Color get outlineColor => Color(outlineColorArgb);
  Color get highlightColor => Color(highlightColorArgb);
  Color get boxColor => Color(boxColorArgb);
  Color get inactiveColor => Color(inactiveColorArgb);
  Color get shadowColor => Color(shadowColorArgb);

  SubtitleStyleConfig applyPreset(
    SubtitleStylePreset preset, {
    bool updateMaxWords = false,
  }) {
    return copyWith(
      templateType: preset.templateType,
      animation: preset.animation,
      font: preset.font,
      fontSize: preset.fontSize,
      textColorArgb: preset.textColorArgb,
      outlineColorArgb: preset.outlineColorArgb,
      highlightColorArgb: preset.highlightColorArgb,
      boxColorArgb: preset.boxColorArgb,
      inactiveColorArgb: preset.inactiveColorArgb,
      inactiveOpacity: preset.inactiveOpacity,
      outlineThickness: preset.outlineThickness,
      shadowDepth: preset.shadowDepth,
      marginV: preset.marginV,
      enableRotation: preset.enableRotation,
      rotationMaxDeg: preset.rotationMaxDeg,
      emphasisLevel: preset.emphasisLevel,
      maxWordsPerBlock: updateMaxWords ? preset.recommendedMaxWords : null,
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
    int? inactiveColorArgb,
    double? inactiveOpacity,
    double? outlineThickness,
    double? shadowDepth,
    int? shadowColorArgb,
    int? marginV,
    double? posXPercent,
    bool? enableRotation,
    double? rotationMaxDeg,
    int? maxWordsPerBlock,
    CaptionAlignment? alignment,
    EmphasisLevel? emphasisLevel,
    GroupingMode? groupingMode,
    NumeralStyle? numeralStyle,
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
      inactiveColorArgb: inactiveColorArgb ?? this.inactiveColorArgb,
      inactiveOpacity: inactiveOpacity ?? this.inactiveOpacity,
      outlineThickness: outlineThickness ?? this.outlineThickness,
      shadowDepth: shadowDepth ?? this.shadowDepth,
      shadowColorArgb: shadowColorArgb ?? this.shadowColorArgb,
      marginV: marginV ?? this.marginV,
      posXPercent: posXPercent ?? this.posXPercent,
      enableRotation: enableRotation ?? this.enableRotation,
      rotationMaxDeg: rotationMaxDeg ?? this.rotationMaxDeg,
      maxWordsPerBlock: maxWordsPerBlock ?? this.maxWordsPerBlock,
      alignment: alignment ?? this.alignment,
      emphasisLevel: emphasisLevel ?? this.emphasisLevel,
      groupingMode: groupingMode ?? this.groupingMode,
      numeralStyle: numeralStyle ?? this.numeralStyle,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'templateType': templateType.name,
      'animation': animation.name,
      'font': font.name,
      'fontSize': fontSize,
      'textColorArgb': textColorArgb,
      'outlineColorArgb': outlineColorArgb,
      'highlightColorArgb': highlightColorArgb,
      'boxColorArgb': boxColorArgb,
      'inactiveColorArgb': inactiveColorArgb,
      'inactiveOpacity': inactiveOpacity,
      'outlineThickness': outlineThickness,
      'shadowDepth': shadowDepth,
      'shadowColorArgb': shadowColorArgb,
      'marginV': marginV,
      'posXPercent': posXPercent,
      'enableRotation': enableRotation,
      'rotationMaxDeg': rotationMaxDeg,
      'maxWordsPerBlock': maxWordsPerBlock,
      'alignment': alignment.name,
      'emphasisLevel': emphasisLevel.name,
      'groupingMode': groupingMode.name,
      'numeralStyle': numeralStyle.name,
    };
  }

  factory SubtitleStyleConfig.fromJson(Map<String, dynamic> json) {
    return SubtitleStyleConfig(
      templateType: TemplateType.fromName(json['templateType']?.toString()),
      animation: CaptionAnimation.fromName(json['animation']?.toString()),
      font: SubtitleFont.fromName(json['font']?.toString()),
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 82.0,
      textColorArgb: (json['textColorArgb'] as num?)?.toInt() ?? 0xFFFF1414,
      outlineColorArgb:
          (json['outlineColorArgb'] as num?)?.toInt() ?? 0xFFFFFFFF,
      highlightColorArgb:
          (json['highlightColorArgb'] as num?)?.toInt() ?? 0xFFFF0000,
      boxColorArgb: (json['boxColorArgb'] as num?)?.toInt() ?? 0xCC000000,
      inactiveColorArgb:
          (json['inactiveColorArgb'] as num?)?.toInt() ?? 0xFFFFFFFF,
      inactiveOpacity:
          (json['inactiveOpacity'] as num?)?.toDouble() ?? 0.45,
      outlineThickness:
          (json['outlineThickness'] as num?)?.toDouble() ?? 7.0,
      shadowDepth: (json['shadowDepth'] as num?)?.toDouble() ?? 4.0,
      shadowColorArgb:
          (json['shadowColorArgb'] as num?)?.toInt() ?? 0x90000000,
      marginV: (json['marginV'] as num?)?.toInt() ?? 380,
      posXPercent: (json['posXPercent'] as num?)?.toDouble() ?? 0.5,
      enableRotation: json['enableRotation'] as bool? ?? false,
      rotationMaxDeg: (json['rotationMaxDeg'] as num?)?.toDouble() ?? 3.0,
      maxWordsPerBlock: (json['maxWordsPerBlock'] as num?)?.toInt() ?? 7,
      alignment: CaptionAlignment.fromName(json['alignment']?.toString()),
      emphasisLevel: EmphasisLevel.fromName(json['emphasisLevel']?.toString()),
      groupingMode: GroupingMode.fromName(json['groupingMode']?.toString()),
      numeralStyle: NumeralStyle.fromName(json['numeralStyle']?.toString()),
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
        other.inactiveColorArgb == inactiveColorArgb &&
        other.inactiveOpacity == inactiveOpacity &&
        other.outlineThickness == outlineThickness &&
        other.shadowDepth == shadowDepth &&
        other.shadowColorArgb == shadowColorArgb &&
        other.marginV == marginV &&
        other.posXPercent == posXPercent &&
        other.enableRotation == enableRotation &&
        other.rotationMaxDeg == rotationMaxDeg &&
        other.maxWordsPerBlock == maxWordsPerBlock &&
        other.alignment == alignment &&
        other.emphasisLevel == emphasisLevel &&
        other.groupingMode == groupingMode &&
        other.numeralStyle == numeralStyle;
  }

  @override
  int get hashCode => Object.hashAll([
        templateType,
        animation,
        font,
        fontSize,
        textColorArgb,
        outlineColorArgb,
        highlightColorArgb,
        boxColorArgb,
        inactiveColorArgb,
        inactiveOpacity,
        outlineThickness,
        shadowDepth,
        shadowColorArgb,
        marginV,
        posXPercent,
        enableRotation,
        rotationMaxDeg,
        maxWordsPerBlock,
        alignment,
        emphasisLevel,
        groupingMode,
        numeralStyle,
      ]);
}

/// User-saved custom caption template persisted across projects.
@immutable
class CustomCaptionTemplate {
  const CustomCaptionTemplate({
    required this.id,
    required this.name,
    required this.style,
    required this.createdAtMs,
  });

  final String id;
  final String name;
  final SubtitleStyleConfig style;
  final int createdAtMs;

  CustomCaptionTemplate copyWith({
    String? id,
    String? name,
    SubtitleStyleConfig? style,
    int? createdAtMs,
  }) {
    return CustomCaptionTemplate(
      id: id ?? this.id,
      name: name ?? this.name,
      style: style ?? this.style,
      createdAtMs: createdAtMs ?? this.createdAtMs,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'style': style.toJson(),
      'createdAtMs': createdAtMs,
    };
  }

  factory CustomCaptionTemplate.fromJson(Map<String, dynamic> json) {
    final rawStyle = json['style'];
    return CustomCaptionTemplate(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Custom Template').toString(),
      style: rawStyle is Map<String, dynamic>
          ? SubtitleStyleConfig.fromJson(rawStyle)
          : (rawStyle is Map
              ? SubtitleStyleConfig.fromJson(
                  Map<String, dynamic>.from(rawStyle),
                )
              : const SubtitleStyleConfig()),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}
