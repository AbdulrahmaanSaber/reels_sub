import 'package:flutter/foundation.dart';

enum SafeZonePlatform {
  none(labelEn: 'Off', labelAr: 'إيقاف'),
  instagramReels(labelEn: 'IG Reels', labelAr: 'إنستجرام ريلز'),
  facebookReels(labelEn: 'FB Reels', labelAr: 'فيسبوك ريلز'),
  tiktok(labelEn: 'TikTok', labelAr: 'تيك توك'),
  youtubeShorts(labelEn: 'YT Shorts', labelAr: 'يوتيوب شورتس');

  const SafeZonePlatform({required this.labelEn, required this.labelAr});

  final String labelEn;
  final String labelAr;

  static SafeZonePlatform fromName(String? name) {
    for (final v in values) {
      if (v.name == name) return v;
    }
    return SafeZonePlatform.none;
  }
}

/// Configurable platform UI overlay safe-zone fractions (percentage of 9:16 frame).
@immutable
class SafeZoneMargins {
  const SafeZoneMargins({
    required this.topFraction,
    required this.bottomFraction,
    required this.leftFraction,
    required this.rightFraction,
  });

  final double topFraction;
  final double bottomFraction;
  final double leftFraction;
  final double rightFraction;

  static SafeZoneMargins forPlatform(SafeZonePlatform platform) {
    switch (platform) {
      case SafeZonePlatform.none:
        return const SafeZoneMargins(
          topFraction: 0.05,
          bottomFraction: 0.05,
          leftFraction: 0.04,
          rightFraction: 0.04,
        );
      case SafeZonePlatform.instagramReels:
        return const SafeZoneMargins(
          topFraction: 0.13,
          bottomFraction: 0.22,
          leftFraction: 0.05,
          rightFraction: 0.15,
        );
      case SafeZonePlatform.facebookReels:
        return const SafeZoneMargins(
          topFraction: 0.12,
          bottomFraction: 0.24,
          leftFraction: 0.05,
          rightFraction: 0.14,
        );
      case SafeZonePlatform.tiktok:
        return const SafeZoneMargins(
          topFraction: 0.12,
          bottomFraction: 0.23,
          leftFraction: 0.05,
          rightFraction: 0.16,
        );
      case SafeZonePlatform.youtubeShorts:
        return const SafeZoneMargins(
          topFraction: 0.11,
          bottomFraction: 0.21,
          leftFraction: 0.05,
          rightFraction: 0.14,
        );
    }
  }

  /// Recommended default ASS `marginV` (in 1080x1920 units) inside the safe area.
  int recommendedMarginV({int playResY = 1920}) {
    return ((bottomFraction + 0.02) * playResY).round();
  }
}
