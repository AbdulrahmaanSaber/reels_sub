import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';

/// Single canonical layout, coordinate, and deterministic rotation specification
/// shared between the live Flutter preview (`LiveCaptionOverlay`) and the
/// burned FFmpeg/libass renderer (`AssGenerator`).
class CanonicalRenderSpec {
  const CanonicalRenderSpec._();

  static ({int playResX, int playResY}) resolutionForVideo({
    required int videoWidth,
    required int videoHeight,
  }) {
    final isVertical = videoHeight >= videoWidth;
    return (
      playResX: isVertical ? 1080 : 1920,
      playResY: isVertical ? 1920 : 1080,
    );
  }

  /// Deterministic FNV-1a rotation in `[-maxDeg, +maxDeg]` from [block.id],
  /// ensuring identical tilt across playback, seeking, rebuilds, project reopen,
  /// and FFmpeg export.
  static double deterministicRotationDeg(
    CaptionBlock block,
    SubtitleStyleConfig style,
  ) {
    if (block.customRotationDeg != null) {
      return block.customRotationDeg!;
    }
    if (!style.enableRotation || style.rotationMaxDeg <= 0) {
      return 0.0;
    }
    var hash = 2166136261;
    for (final unit in block.id.codeUnits) {
      hash ^= unit;
      hash = (hash * 16777619) & 0xFFFFFFFF;
    }
    // Map hash deterministically into [-maxDeg, +maxDeg], biased away from 0.
    final normalized = (hash % 1001) / 500.0 - 1.0; // [-1.0, +1.0]
    final mag = style.rotationMaxDeg.clamp(0.5, 6.0);
    final angle = normalized * mag;
    return double.parse(angle.toStringAsFixed(2));
  }

  /// Canonical ASS `\pos(x, y)` coordinates in PlayRes space when horizontal
  /// offset (`posXPercent != 0.5`) or rotation requires explicit positioning.
  static ({int x, int y}) canonicalPosition({
    required int playResX,
    required int playResY,
    required SubtitleStyleConfig style,
  }) {
    final safeX = (style.posXPercent.clamp(0.1, 0.9) * playResX).round();
    final marginV = style.marginV.clamp(20, playResY - 60);
    final safeY = playResY - marginV;
    return (x: safeX, y: safeY);
  }

  /// Active highlighted word scale multiplier by [EmphasisLevel].
  static double activeScaleForEmphasis(
    EmphasisLevel level, {
    required bool isActiveWordMode,
  }) {
    switch (level) {
      case EmphasisLevel.subtle:
        return isActiveWordMode ? 1.08 : 1.12;
      case EmphasisLevel.balanced:
        return isActiveWordMode ? 1.16 : 1.24;
      case EmphasisLevel.strong:
        return isActiveWordMode ? 1.22 : 1.32;
    }
  }
}
