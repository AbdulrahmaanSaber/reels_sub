import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// 7 non-destructive commercial video color enhancement presets.
enum VideoFilterPreset {
  original(
    id: 'original',
    labelEn: 'Original',
    labelAr: 'الأصلي',
    subtitleAr: 'بدون تعديل ألوان',
    contrastDelta: 0.0,
    brightnessDelta: 0.0,
    saturationDelta: 0.0,
    gammaDelta: 0.0,
    warmth: 0.0,
    sharpen: 0.0,
  ),
  vibrantShop(
    id: 'vibrant_shop',
    labelEn: 'Vibrant Shop',
    labelAr: 'ألوان المحل الزاهية',
    subtitleAr: 'ممتاز للإضاءة النهارية والمنتجات',
    contrastDelta: 0.08,
    brightnessDelta: 0.03,
    saturationDelta: 0.25,
    gammaDelta: 0.02,
    warmth: 0.01,
    sharpen: 0.8,
  ),
  warmFresh(
    id: 'warm_fresh',
    labelEn: 'Warm Fresh',
    labelAr: 'دافئ للأكل والطيور',
    subtitleAr: 'يبرز طزاجة الدواجن والأكل بدون بهتان',
    contrastDelta: 0.06,
    brightnessDelta: 0.02,
    saturationDelta: 0.18,
    gammaDelta: 0.01,
    warmth: 0.05,
    sharpen: 0.45,
  ),
  naturalClean(
    id: 'natural_clean',
    labelEn: 'Natural Clean',
    labelAr: 'طبيعي صافي',
    subtitleAr: 'تفتيح خفيف وتوازن ألوان',
    contrastDelta: 0.04,
    brightnessDelta: 0.04,
    saturationDelta: 0.08,
    gammaDelta: 0.02,
    warmth: 0.0,
    sharpen: 0.35,
  ),
  outdoorClarity(
    id: 'outdoor_clarity',
    labelEn: 'Outdoor Clarity',
    labelAr: 'وضوح التصوير الخارجي',
    subtitleAr: 'يحسّن التفاصيل والظلال في الشمس',
    contrastDelta: 0.10,
    brightnessDelta: -0.01,
    saturationDelta: 0.14,
    gammaDelta: 0.04,
    warmth: 0.0,
    sharpen: 0.7,
  ),
  cinematicWarm(
    id: 'cinematic_warm',
    labelEn: 'Cinematic Warm',
    labelAr: 'سينمائي دافئ',
    subtitleAr: 'طابع فخم للبراندات والمطاعم',
    contrastDelta: 0.09,
    brightnessDelta: 0.0,
    saturationDelta: 0.06,
    gammaDelta: -0.02,
    warmth: 0.04,
    sharpen: 0.3,
  ),
  lowLightBoost(
    id: 'low_light_boost',
    labelEn: 'Low-Light Boost',
    labelAr: 'تفتيح الإضاءة الضعيفة',
    subtitleAr: 'يوضح المناطق الداكنة بدون حرق',
    contrastDelta: 0.04,
    brightnessDelta: 0.07,
    saturationDelta: 0.10,
    gammaDelta: 0.12,
    warmth: 0.01,
    sharpen: 0.2,
  );

  const VideoFilterPreset({
    required this.id,
    required this.labelEn,
    required this.labelAr,
    required this.subtitleAr,
    required this.contrastDelta,
    required this.brightnessDelta,
    required this.saturationDelta,
    required this.gammaDelta,
    required this.warmth,
    required this.sharpen,
  });

  final String id;
  final String labelEn;
  final String labelAr;
  final String subtitleAr;
  final double contrastDelta;
  final double brightnessDelta;
  final double saturationDelta;
  final double gammaDelta;
  final double warmth;
  final double sharpen;

  static VideoFilterPreset fromId(String? id) {
    for (final v in values) {
      if (v.id == id || v.name == id) return v;
    }
    return VideoFilterPreset.original;
  }
}

/// Optional lightweight motion effects applied strictly at video level.
enum VideoMotionEffect {
  none(labelEn: 'None', labelAr: 'بدون حركة'),
  subtlePunchZoom(labelEn: 'Subtle Punch Zoom', labelAr: 'نبضة تكبير خفيفة'),
  gradualProductZoom(labelEn: 'Gradual Product Zoom', labelAr: 'زوم تدريجي للمنتج');

  const VideoMotionEffect({required this.labelEn, required this.labelAr});

  final String labelEn;
  final String labelAr;

  static VideoMotionEffect fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return VideoMotionEffect.none;
  }
}

/// Non-destructive video color enhancement & optional motion configuration.
@immutable
class VideoFilterConfig {
  const VideoFilterConfig({
    this.preset = VideoFilterPreset.original,
    this.intensity = 0.85,
    this.brightnessOffset = 0.0,
    this.contrastOffset = 0.0,
    this.saturationOffset = 0.0,
    this.warmthOffset = 0.0,
    this.gammaOffset = 0.0,
    this.sharpnessOffset = 0.0,
    this.motionEffect = VideoMotionEffect.none,
  });

  final VideoFilterPreset preset;

  /// Filter strength in `[0.0, 1.0]`. Zero intensity yields identity output.
  final double intensity;

  /// Optional advanced manual offsets around preset values.
  final double brightnessOffset;
  final double contrastOffset;
  final double saturationOffset;
  final double warmthOffset;
  final double gammaOffset;
  final double sharpnessOffset;

  final VideoMotionEffect motionEffect;

  double get effectiveIntensity =>
      preset == VideoFilterPreset.original ? 0.0 : intensity.clamp(0.0, 1.0);

  double get effectiveBrightness =>
      (preset.brightnessDelta * effectiveIntensity + brightnessOffset)
          .clamp(-0.35, 0.35);

  double get effectiveContrast =>
      (1.0 + preset.contrastDelta * effectiveIntensity + contrastOffset)
          .clamp(0.65, 1.45);

  double get effectiveSaturation =>
      (1.0 + preset.saturationDelta * effectiveIntensity + saturationOffset)
          .clamp(0.4, 1.65);

  double get effectiveGamma =>
      (1.0 + preset.gammaDelta * effectiveIntensity + gammaOffset)
          .clamp(0.75, 1.35);

  double get effectiveWarmth =>
      (preset.warmth * effectiveIntensity + warmthOffset).clamp(-0.2, 0.2);

  double get effectiveSharpness =>
      (preset.sharpen * effectiveIntensity + sharpnessOffset).clamp(0.0, 1.2);

  bool get isIdentity {
    return effectiveBrightness.abs() < 0.001 &&
        (effectiveContrast - 1.0).abs() < 0.001 &&
        (effectiveSaturation - 1.0).abs() < 0.001 &&
        (effectiveGamma - 1.0).abs() < 0.001 &&
        effectiveWarmth.abs() < 0.001 &&
        effectiveSharpness < 0.02;
  }

  /// Generates non-cumulative FFmpeg `vf` filter segments for color grading.
  List<String> buildFfmpegColorFilters() {
    if (isIdentity) return const [];
    final filters = <String>[];

    if (effectiveWarmth.abs() >= 0.004) {
      final rs = effectiveWarmth.toStringAsFixed(3);
      final gs = (effectiveWarmth * 0.4).toStringAsFixed(3);
      final bs = (-effectiveWarmth).toStringAsFixed(3);
      filters.add('colorbalance=rs=$rs:gs=$gs:bs=$bs');
    }

    filters.add(
      'eq=contrast=${effectiveContrast.toStringAsFixed(3)}'
      ':brightness=${effectiveBrightness.toStringAsFixed(3)}'
      ':saturation=${effectiveSaturation.toStringAsFixed(3)}'
      ':gamma=${effectiveGamma.toStringAsFixed(3)}',
    );

    if (effectiveSharpness >= 0.05) {
      filters.add(
        'unsharp=5:5:${effectiveSharpness.toStringAsFixed(2)}:5:5:0.0',
      );
    }

    return filters;
  }

  /// Generates a 5x4 color matrix for real-time Flutter `ColorFiltered` preview
  /// approximating the FFmpeg `eq` + `colorbalance` grade without re-encoding.
  List<double> buildFlutterColorMatrix() {
    if (isIdentity) {
      return const [
        1, 0, 0, 0, 0,
        0, 1, 0, 0, 0,
        0, 0, 1, 0, 0,
        0, 0, 0, 1, 0,
      ];
    }

    final c = effectiveContrast;
    final s = effectiveSaturation;
    // Approximate gamma lift into mild brightness lift so shadow detail updates live.
    final b = (effectiveBrightness + (effectiveGamma - 1.0) * 0.25) * 255.0;
    final t = (1.0 - c) * 128.0 + b;

    // Rec. 709 luma weights for saturation matrix.
    const lr = 0.2126;
    const lg = 0.7152;
    const lb = 0.0722;
    final sr = (1.0 - s) * lr;
    final sg = (1.0 - s) * lg;
    final sb = (1.0 - s) * lb;

    final rGain = (1.0 + effectiveWarmth * 1.4).clamp(0.7, 1.3);
    final gGain = (1.0 + effectiveWarmth * 0.4).clamp(0.8, 1.2);
    final bGain = (1.0 - effectiveWarmth * 1.4).clamp(0.7, 1.3);

    return [
      c * rGain * (sr + s), c * rGain * sg, c * rGain * sb, 0, t,
      c * gGain * sr, c * gGain * (sg + s), c * gGain * sb, 0, t,
      c * bGain * sr, c * bGain * sg, c * bGain * (sb + s), 0, t,
      0, 0, 0, 1, 0,
    ];
  }

  /// Optional lightweight video zoom filter scaled cleanly back to `[targetW]x[targetH]`.
  String? buildFfmpegMotionFilter({
    required int targetW,
    required int targetH,
    double fps = 30.0,
  }) {
    if (motionEffect == VideoMotionEffect.none) return null;
    final safeW = math.max(320, targetW - (targetW % 2));
    final safeH = math.max(320, targetH - (targetH % 2));
    switch (motionEffect) {
      case VideoMotionEffect.none:
        return null;
      case VideoMotionEffect.subtlePunchZoom:
        // Gentle 1.0 -> 1.06 zoom on first ~1.5s, preserving audio sync & aspect.
        return "zoompan=z='if(lt(in,45),1+0.0013*in,1.06)':"
            "x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:"
            "s=${safeW}x$safeH:fps=${fps.round()}";
      case VideoMotionEffect.gradualProductZoom:
        // Very smooth slow creep up to 1.08x across reel duration.
        return "zoompan=z='min(zoom+0.0004,1.08)':"
            "x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:"
            "s=${safeW}x$safeH:fps=${fps.round()}";
    }
  }

  VideoFilterConfig copyWith({
    VideoFilterPreset? preset,
    double? intensity,
    double? brightnessOffset,
    double? contrastOffset,
    double? saturationOffset,
    double? warmthOffset,
    double? gammaOffset,
    double? sharpnessOffset,
    VideoMotionEffect? motionEffect,
  }) {
    return VideoFilterConfig(
      preset: preset ?? this.preset,
      intensity: intensity ?? this.intensity,
      brightnessOffset: brightnessOffset ?? this.brightnessOffset,
      contrastOffset: contrastOffset ?? this.contrastOffset,
      saturationOffset: saturationOffset ?? this.saturationOffset,
      warmthOffset: warmthOffset ?? this.warmthOffset,
      gammaOffset: gammaOffset ?? this.gammaOffset,
      sharpnessOffset: sharpnessOffset ?? this.sharpnessOffset,
      motionEffect: motionEffect ?? this.motionEffect,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'preset': preset.id,
      'intensity': intensity,
      'brightnessOffset': brightnessOffset,
      'contrastOffset': contrastOffset,
      'saturationOffset': saturationOffset,
      'warmthOffset': warmthOffset,
      'gammaOffset': gammaOffset,
      'sharpnessOffset': sharpnessOffset,
      'motionEffect': motionEffect.name,
    };
  }

  factory VideoFilterConfig.fromJson(Map<String, dynamic> json) {
    return VideoFilterConfig(
      preset: VideoFilterPreset.fromId(json['preset']?.toString()),
      intensity: (json['intensity'] as num?)?.toDouble() ?? 0.85,
      brightnessOffset: (json['brightnessOffset'] as num?)?.toDouble() ?? 0.0,
      contrastOffset: (json['contrastOffset'] as num?)?.toDouble() ?? 0.0,
      saturationOffset: (json['saturationOffset'] as num?)?.toDouble() ?? 0.0,
      warmthOffset: (json['warmthOffset'] as num?)?.toDouble() ?? 0.0,
      gammaOffset: (json['gammaOffset'] as num?)?.toDouble() ?? 0.0,
      sharpnessOffset: (json['sharpnessOffset'] as num?)?.toDouble() ?? 0.0,
      motionEffect: VideoMotionEffect.fromName(json['motionEffect']?.toString()),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VideoFilterConfig &&
        other.preset == preset &&
        other.intensity == intensity &&
        other.brightnessOffset == brightnessOffset &&
        other.contrastOffset == contrastOffset &&
        other.saturationOffset == saturationOffset &&
        other.warmthOffset == warmthOffset &&
        other.gammaOffset == gammaOffset &&
        other.sharpnessOffset == sharpnessOffset &&
        other.motionEffect == motionEffect;
  }

  @override
  int get hashCode => Object.hash(
        preset,
        intensity,
        brightnessOffset,
        contrastOffset,
        saturationOffset,
        warmthOffset,
        gammaOffset,
        sharpnessOffset,
        motionEffect,
      );
}
