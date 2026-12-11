import 'package:flutter/material.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';

enum OverlayType {
  openingHook,
  promoBadge,
  contactInfo,
  logoWatermark;

  static OverlayType fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return OverlayType.openingHook;
  }
}

/// Independent graphic or promotional text overlay layered separately from speech.
@immutable
class OverlayLayer {
  const OverlayLayer({
    required this.id,
    required this.type,
    this.text = '',
    this.imagePath,
    this.startSeconds = 0.0,
    this.endSeconds,
    this.posX = 0.5,
    this.posY = 0.16,
    this.fontSize = 54.0,
    this.font = SubtitleFont.cairo,
    this.textColorArgb = 0xFFFFFFFF,
    this.outlineColorArgb = 0xFF000000,
    this.outlineThickness = 5.5,
    this.backgroundColorArgb,
    this.opacity = 1.0,
    this.scale = 1.0,
    this.isVisible = true,
    this.hasEntranceAnim = true,
  });

  final String id;
  final OverlayType type;
  final String text;
  final String? imagePath;
  final double startSeconds;

  /// Null means visible until end of video.
  final double? endSeconds;

  /// Normalized `[0.0, 1.0]` center X/Y relative to video frame.
  final double posX;
  final double posY;

  final double fontSize;
  final SubtitleFont font;
  final int textColorArgb;
  final int outlineColorArgb;
  final double outlineThickness;
  final int? backgroundColorArgb;
  final double opacity;
  final double scale;
  final bool isVisible;
  final bool hasEntranceAnim;

  Color get textColor => Color(textColorArgb);
  Color get outlineColor => Color(outlineColorArgb);
  Color? get backgroundColor =>
      backgroundColorArgb == null ? null : Color(backgroundColorArgb!);

  bool isActiveAt(double positionSeconds) {
    if (!isVisible) return false;
    if (positionSeconds < startSeconds) return false;
    if (endSeconds != null && positionSeconds > endSeconds!) return false;
    return true;
  }

  static const List<String> hookSuggestionsAr = [
    'POV: لما تلاقي عروض فراخ بالسعر ده 🔥',
    'أسعار النهاردة مش هتتكرر تاني 👀',
    'شوف العرض قبل ما الكمية تخلص ⏳',
    'أحلى جودة وأقل سعر في السوق 💯',
  ];

  static const List<String> promoBadgeOptionsAr = [
    'عرض النهارده',
    'توصيل مجاني',
    'عرض محدود',
    'سعر خاص',
    'الكمية محدودة',
  ];

  factory OverlayLayer.openingHook({
    required String text,
    double durationSeconds = 5.0,
    bool entireVideo = false,
    SubtitleFont font = SubtitleFont.cairo,
    int textColorArgb = 0xFFFFFFFF,
    int outlineColorArgb = 0xFF000000,
    int? backgroundColorArgb,
  }) {
    return OverlayLayer(
      id: 'overlay_hook',
      type: OverlayType.openingHook,
      text: text,
      startSeconds: 0.0,
      endSeconds: entireVideo ? null : durationSeconds,
      posX: 0.5,
      posY: 0.17,
      fontSize: 54.0,
      font: font,
      textColorArgb: textColorArgb,
      outlineColorArgb: outlineColorArgb,
      outlineThickness: 6.0,
      backgroundColorArgb: backgroundColorArgb,
    );
  }

  factory OverlayLayer.promoBadge({
    required String id,
    required String text,
    int backgroundColorArgb = 0xE6FF3B30,
  }) {
    return OverlayLayer(
      id: id,
      type: OverlayType.promoBadge,
      text: text,
      startSeconds: 0.0,
      endSeconds: null,
      posX: 0.22,
      posY: 0.11,
      fontSize: 40.0,
      font: SubtitleFont.alexandria,
      textColorArgb: 0xFFFFFFFF,
      outlineColorArgb: 0xFF000000,
      outlineThickness: 2.0,
      backgroundColorArgb: backgroundColorArgb,
    );
  }

  factory OverlayLayer.contactInfo({
    required String text,
  }) {
    return OverlayLayer(
      id: 'overlay_contact',
      type: OverlayType.contactInfo,
      text: text,
      startSeconds: 0.0,
      endSeconds: null,
      posX: 0.5,
      posY: 0.88,
      fontSize: 38.0,
      font: SubtitleFont.cairo,
      textColorArgb: 0xFFFFD600,
      outlineColorArgb: 0xFF000000,
      outlineThickness: 4.5,
      backgroundColorArgb: 0xB3000000,
      hasEntranceAnim: false,
    );
  }

  factory OverlayLayer.logoWatermark({
    required String imagePath,
    double posX = 0.82,
    double posY = 0.11,
    double scale = 0.18,
    double opacity = 0.90,
  }) {
    return OverlayLayer(
      id: 'overlay_logo',
      type: OverlayType.logoWatermark,
      imagePath: imagePath,
      startSeconds: 0.0,
      endSeconds: null,
      posX: posX,
      posY: posY,
      scale: scale,
      opacity: opacity,
      hasEntranceAnim: false,
    );
  }

  OverlayLayer copyWith({
    String? id,
    OverlayType? type,
    String? text,
    String? imagePath,
    double? startSeconds,
    double? endSeconds,
    bool clearEndSeconds = false,
    double? posX,
    double? posY,
    double? fontSize,
    SubtitleFont? font,
    int? textColorArgb,
    int? outlineColorArgb,
    double? outlineThickness,
    int? backgroundColorArgb,
    bool clearBackground = false,
    double? opacity,
    double? scale,
    bool? isVisible,
    bool? hasEntranceAnim,
  }) {
    return OverlayLayer(
      id: id ?? this.id,
      type: type ?? this.type,
      text: text ?? this.text,
      imagePath: imagePath ?? this.imagePath,
      startSeconds: startSeconds ?? this.startSeconds,
      endSeconds: clearEndSeconds ? null : (endSeconds ?? this.endSeconds),
      posX: posX ?? this.posX,
      posY: posY ?? this.posY,
      fontSize: fontSize ?? this.fontSize,
      font: font ?? this.font,
      textColorArgb: textColorArgb ?? this.textColorArgb,
      outlineColorArgb: outlineColorArgb ?? this.outlineColorArgb,
      outlineThickness: outlineThickness ?? this.outlineThickness,
      backgroundColorArgb: clearBackground
          ? null
          : (backgroundColorArgb ?? this.backgroundColorArgb),
      opacity: opacity ?? this.opacity,
      scale: scale ?? this.scale,
      isVisible: isVisible ?? this.isVisible,
      hasEntranceAnim: hasEntranceAnim ?? this.hasEntranceAnim,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.name,
      'text': text,
      if (imagePath != null) 'imagePath': imagePath,
      'startSeconds': startSeconds,
      if (endSeconds != null) 'endSeconds': endSeconds,
      'posX': posX,
      'posY': posY,
      'fontSize': fontSize,
      'font': font.name,
      'textColorArgb': textColorArgb,
      'outlineColorArgb': outlineColorArgb,
      'outlineThickness': outlineThickness,
      if (backgroundColorArgb != null)
        'backgroundColorArgb': backgroundColorArgb,
      'opacity': opacity,
      'scale': scale,
      'isVisible': isVisible,
      'hasEntranceAnim': hasEntranceAnim,
    };
  }

  factory OverlayLayer.fromJson(Map<String, dynamic> json) {
    return OverlayLayer(
      id: (json['id'] ?? 'overlay').toString(),
      type: OverlayType.fromName(json['type']?.toString()),
      text: (json['text'] ?? '').toString(),
      imagePath: json['imagePath']?.toString(),
      startSeconds: (json['startSeconds'] as num?)?.toDouble() ?? 0.0,
      endSeconds: (json['endSeconds'] as num?)?.toDouble(),
      posX: (json['posX'] as num?)?.toDouble() ?? 0.5,
      posY: (json['posY'] as num?)?.toDouble() ?? 0.16,
      fontSize: (json['fontSize'] as num?)?.toDouble() ?? 54.0,
      font: SubtitleFont.fromName(json['font']?.toString()),
      textColorArgb: (json['textColorArgb'] as num?)?.toInt() ?? 0xFFFFFFFF,
      outlineColorArgb:
          (json['outlineColorArgb'] as num?)?.toInt() ?? 0xFF000000,
      outlineThickness: (json['outlineThickness'] as num?)?.toDouble() ?? 5.5,
      backgroundColorArgb: (json['backgroundColorArgb'] as num?)?.toInt(),
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      isVisible: json['isVisible'] as bool? ?? true,
      hasEntranceAnim: json['hasEntranceAnim'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OverlayLayer &&
        other.id == id &&
        other.type == type &&
        other.text == text &&
        other.imagePath == imagePath &&
        other.startSeconds == startSeconds &&
        other.endSeconds == endSeconds &&
        other.posX == posX &&
        other.posY == posY &&
        other.fontSize == fontSize &&
        other.font == font &&
        other.textColorArgb == textColorArgb &&
        other.outlineColorArgb == outlineColorArgb &&
        other.outlineThickness == outlineThickness &&
        other.backgroundColorArgb == backgroundColorArgb &&
        other.opacity == opacity &&
        other.scale == scale &&
        other.isVisible == isVisible &&
        other.hasEntranceAnim == hasEntranceAnim;
  }

  @override
  int get hashCode => Object.hash(
        id,
        type,
        text,
        imagePath,
        startSeconds,
        endSeconds,
        posX,
        posY,
        fontSize,
        font,
        textColorArgb,
        outlineColorArgb,
        outlineThickness,
        backgroundColorArgb,
        opacity,
        scale,
        isVisible,
        hasEntranceAnim,
      );
}
