import 'package:flutter/material.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/safe_zone_config.dart';

/// Visual guide showing social platform UI overlays (IG Reels, TikTok, Shorts).
/// Strictly preview-only (`IgnorePointer`); never burned into exported video.
class SafeZoneOverlay extends StatelessWidget {
  const SafeZoneOverlay({
    super.key,
    required this.platform,
  });

  final SafeZonePlatform platform;

  @override
  Widget build(BuildContext context) {
    if (platform == SafeZonePlatform.none) {
      return const SizedBox.shrink();
    }

    final margins = SafeZoneMargins.forPlatform(platform);
    final isAr = context.l10n.isArabic;

    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          final topPx = h * margins.topFraction;
          final bottomPx = h * margins.bottomFraction;
          final leftPx = w * margins.leftFraction;
          final rightPx = w * margins.rightFraction;

          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: topPx,
                child: Container(
                  color: Colors.redAccent.withValues(alpha: 0.16),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                height: bottomPx,
                child: Container(
                  color: Colors.redAccent.withValues(alpha: 0.18),
                  alignment: Alignment.topCenter,
                  padding: const EdgeInsets.only(top: 4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isAr
                          ? 'منطقة أزرار ${platform.labelAr}'
                          : '${platform.labelEn} UI Zone',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: topPx,
                bottom: bottomPx,
                right: 0,
                width: rightPx,
                child: Container(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                ),
              ),
              Positioned(
                top: topPx,
                bottom: bottomPx,
                left: leftPx,
                right: rightPx,
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: const Color(0xFF00E676).withValues(alpha: 0.55),
                      width: 1.2,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
