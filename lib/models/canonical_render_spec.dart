import 'dart:math' as math;

import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';

/// Represents a single canonical active-word display interval shared identically
/// by both [LiveCaptionOverlay] (preview) and [AssGenerator] (FFmpeg burn-in).
class CanonicalWordEvent {
  const CanonicalWordEvent({
    required this.start,
    required this.end,
    required this.activeWordPos,
    required this.activeTokenIndex,
  });

  final double start;
  final double end;

  /// Zero-based position inside `block.words`.
  final int activeWordPos;

  /// Logical `WordToken.index` for exact identity matching.
  final int activeTokenIndex;
}

/// Single canonical layout, coordinate, active-word sequence, and deterministic
/// rotation specification shared between the live Flutter preview
/// (`LiveCaptionOverlay`) and the burned FFmpeg/libass renderer (`AssGenerator`).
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

  /// Canonical contiguous active-word event sequence inside [block], ordered
  /// strictly by logical spoken word position (`0 .. words.length - 1`).
  /// Guaranteed non-negative and contained within `[block.start, block.end]`.
  static List<CanonicalWordEvent> buildActiveWordEvents(CaptionBlock block) {
    final words = block.words;
    if (words.isEmpty) return const [];
    final events = <CanonicalWordEvent>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      final start = math.max(0.0, w.start);
      final rawEnd = (i + 1 < words.length && words[i + 1].start > start)
          ? words[i + 1].start
          : (w.end > start ? w.end : start + 0.15);
      final end = math.max(start + 0.04, rawEnd);
      events.add(
        CanonicalWordEvent(
          start: start,
          end: end,
          activeWordPos: i,
          activeTokenIndex: w.index,
        ),
      );
    }
    return events;
  }

  /// Resolves the canonical active-word event at [positionSeconds] inside [block],
  /// matching the exact boundaries used when emitting ASS Dialogue events.
  static CanonicalWordEvent? resolveActiveWordEventAt(
    CaptionBlock block,
    double positionSeconds,
  ) {
    final events = buildActiveWordEvents(block);
    if (events.isEmpty) return null;
    for (final ev in events) {
      if (positionSeconds >= ev.start && positionSeconds < ev.end) {
        return ev;
      }
    }
    if (positionSeconds >= events.last.start) {
      return events.last;
    }
    return events.first;
  }

  /// Active highlighted word scale multiplier by [EmphasisLevel].
  static double activeScaleForEmphasis(
    EmphasisLevel level, {
    required bool isActiveWordMode,
    bool isFocusFade = false,
  }) {
    if (isFocusFade) {
      switch (level) {
        case EmphasisLevel.subtle:
          return 1.03;
        case EmphasisLevel.balanced:
          return 1.06;
        case EmphasisLevel.strong:
          return 1.10;
      }
    }
    switch (level) {
      case EmphasisLevel.subtle:
        return isActiveWordMode ? 1.08 : 1.12;
      case EmphasisLevel.balanced:
        return isActiveWordMode ? 1.14 : 1.24;
      case EmphasisLevel.strong:
        return isActiveWordMode ? 1.20 : 1.32;
    }
  }
}
