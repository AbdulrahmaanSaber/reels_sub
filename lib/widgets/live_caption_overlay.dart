import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reels_sub/models/canonical_render_spec.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:reels_sub/services/smart_highlight_service.dart';

/// Real-time Flutter overlay rendering both speech captions (via
/// [CanonicalRenderSpec]) and independent [OverlayLayer] graphics/text layers
/// with deterministic tilt, horizontal/vertical drag, snap guides, pinch
/// resize, double-tap editing, and per-word tap selection.
class LiveCaptionOverlay extends StatefulWidget {
  const LiveCaptionOverlay({
    super.key,
    required this.blocks,
    required this.style,
    required this.positionSeconds,
    required this.videoWidth,
    required this.videoHeight,
    required this.onMarginVChanged,
    this.overlays = const [],
    this.onPositionChanged,
    this.onFontSizeChanged,
    this.onDoubleTapBlock,
    this.onTapWord,
    this.onOverlayMoved,
  });

  final List<CaptionBlock> blocks;
  final SubtitleStyleConfig style;
  final double positionSeconds;
  final int videoWidth;
  final int videoHeight;
  final ValueChanged<int> onMarginVChanged;
  final List<OverlayLayer> overlays;
  final void Function(double posXPercent, int marginV)? onPositionChanged;
  final ValueChanged<double>? onFontSizeChanged;
  final ValueChanged<int>? onDoubleTapBlock;
  final void Function(int blockIndex, WordToken token)? onTapWord;
  final void Function(String overlayId, double posX, double posY)? onOverlayMoved;

  @override
  State<LiveCaptionOverlay> createState() => _LiveCaptionOverlayState();
}

class _LiveCaptionOverlayState extends State<LiveCaptionOverlay> {
  double? _pinchBaseFontSize;
  bool _showCenterGuides = false;

  @override
  Widget build(BuildContext context) {
    final res = CanonicalRenderSpec.resolutionForVideo(
      videoWidth: widget.videoWidth,
      videoHeight: widget.videoHeight,
    );
    final playResY = res.playResY.toDouble();

    return LayoutBuilder(
      builder: (context, constraints) {
        final previewWidth = constraints.maxWidth;
        final previewHeight = constraints.maxHeight;
        final scale = previewHeight / playResY;

        final activeSlice = _resolveVisibleSlice();

        return Stack(
          fit: StackFit.expand,
          children: [
            // Snap-to-center alignment guide shown while dragging captions.
            if (_showCenterGuides) ...[
              Positioned(
                top: 0,
                bottom: 0,
                left: previewWidth / 2 - 0.5,
                child: IgnorePointer(
                  child: Container(
                    width: 1,
                    color: const Color(0xFFFFD600).withValues(alpha: 0.7),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: previewHeight / 2 - 0.5,
                child: IgnorePointer(
                  child: Container(
                    height: 1,
                    color: const Color(0xFFFFD600).withValues(alpha: 0.4),
                  ),
                ),
              ),
            ],

            // 1. Independent Text & Logo Overlays
            for (final overlay in widget.overlays)
              if (overlay.isActiveAt(widget.positionSeconds))
                _buildOverlayWidget(
                  overlay: overlay,
                  previewWidth: previewWidth,
                  previewHeight: previewHeight,
                  scale: scale,
                ),

            // 2. Active Speech Caption
            if (activeSlice != null)
              _buildCaptionWidget(
                slice: activeSlice,
                previewWidth: previewWidth,
                previewHeight: previewHeight,
                scale: scale,
              ),
          ],
        );
      },
    );
  }

  Widget _buildOverlayWidget({
    required OverlayLayer overlay,
    required double previewWidth,
    required double previewHeight,
    required double scale,
  }) {
    final centerX = overlay.posX.clamp(0.08, 0.92) * previewWidth;
    final centerY = overlay.posY.clamp(0.06, 0.94) * previewHeight;

    Widget content;
    if (overlay.type == OverlayType.logoWatermark &&
        overlay.imagePath != null &&
        overlay.imagePath!.isNotEmpty) {
      final imgWidth =
          (overlay.scale.clamp(0.06, 0.5) * previewWidth).clamp(24.0, 220.0);
      content = Opacity(
        opacity: overlay.opacity.clamp(0.1, 1.0),
        child: Image.file(
          File(overlay.imagePath!),
          width: imgWidth,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      );
    } else if (overlay.text.trim().isNotEmpty) {
      final fSize = (overlay.fontSize * overlay.scale * scale).clamp(10.0, 48.0);
      final stroke = overlay.backgroundColorArgb != null
          ? 0.0
          : (overlay.outlineThickness * scale * 2.0).clamp(0.0, 10.0);
      final display = EgyptianDialectNormalizer.convertNumerals(
        overlay.text.trim(),
        widget.style.numeralStyle,
      );

      content = Stack(
        alignment: Alignment.center,
        children: [
          if (stroke > 0)
            Text(
              display,
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: overlay.font.fontFamily,
                fontWeight: FontWeight.w700,
                fontSize: fSize,
                height: 1.25,
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = stroke
                  ..strokeJoin = StrokeJoin.round
                  ..color = overlay.outlineColor,
              ),
            ),
          Text(
            display,
            textAlign: TextAlign.center,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: overlay.font.fontFamily,
              fontWeight: FontWeight.w700,
              fontSize: fSize,
              height: 1.25,
              color: overlay.textColor,
            ),
          ),
        ],
      );

      if (overlay.backgroundColor != null) {
        content = Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: overlay.backgroundColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: content,
        );
      }
    } else {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: (centerX - previewWidth * 0.42).clamp(4.0, previewWidth - 40.0),
      width: previewWidth * 0.84,
      top: (centerY - 28).clamp(4.0, previewHeight - 32.0),
      child: Center(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: widget.onOverlayMoved == null
              ? null
              : (details) {
                  final nextX =
                      (overlay.posX + details.delta.dx / previewWidth)
                          .clamp(0.08, 0.92);
                  final nextY =
                      (overlay.posY + details.delta.dy / previewHeight)
                          .clamp(0.06, 0.94);
                  widget.onOverlayMoved!(overlay.id, nextX, nextY);
                },
          child: content,
        ),
      ),
    );
  }

  Widget _buildCaptionWidget({
    required _CaptionSlice slice,
    required double previewWidth,
    required double previewHeight,
    required double scale,
  }) {
    final style = widget.style;
    final bottomOffset = (style.marginV * scale).clamp(
      12.0,
      (previewHeight - 48.0).clamp(12.0, previewHeight),
    );

    final scaledFontSize = (style.fontSize * scale).clamp(12.0, 64.0);
    final scaledStroke = style.templateType == TemplateType.boxHighlight
        ? 0.0
        : (style.outlineThickness * scale * 2.0).clamp(0.0, 12.0);

    Widget captionBody = _OutlinedSubtitleLines(
      lines: slice.lines,
      blockHighlighted: slice.blockHighlighted,
      activeWordPos: slice.activeWordPos,
      style: style,
      fontSize: scaledFontSize,
      strokeWidth: scaledStroke,
      scale: scale,
    );

    if (style.templateType == TemplateType.boxHighlight) {
      captionBody = Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: style.boxColor,
          borderRadius: BorderRadius.circular(10),
        ),
        child: captionBody,
      );
    }

    if (slice.rotationDeg.abs() >= 0.05) {
      captionBody = Transform.rotate(
        angle: slice.rotationDeg * math.pi / 180.0,
        child: captionBody,
      );
    }

    captionBody = _applyPreviewAnimation(
      child: captionBody,
      animation: style.animation,
      elapsedSeconds: slice.eventElapsedSeconds,
    );

    final horizontalShiftPx = (style.posXPercent - 0.5) * previewWidth;

    return Positioned(
      left: 14 + horizontalShiftPx,
      right: 14 - horizontalShiftPx,
      bottom: bottomOffset,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: widget.onDoubleTapBlock != null
            ? () => widget.onDoubleTapBlock!(slice.blockIndex)
            : null,
        onScaleStart: (_) {
          _pinchBaseFontSize = style.fontSize;
          if (mounted) setState(() => _showCenterGuides = true);
        },
        onScaleUpdate: (details) {
          if ((details.scale - 1.0).abs() > 0.03 &&
              _pinchBaseFontSize != null &&
              widget.onFontSizeChanged != null) {
            final nextSize =
                (_pinchBaseFontSize! * details.scale).clamp(36.0, 120.0);
            widget.onFontSizeChanged!(nextSize);
          }
          final deltaMarginV = (-details.focalPointDelta.dy / scale).round();
          final deltaX = details.focalPointDelta.dx / (previewWidth > 0 ? previewWidth : 1.0);
          var nextX = (style.posXPercent + deltaX).clamp(0.15, 0.85);
          if ((nextX - 0.5).abs() < 0.025) {
            nextX = 0.5;
          }
          final nextMarginV = style.marginV + deltaMarginV;
          if (widget.onPositionChanged != null) {
            if (deltaMarginV != 0 || deltaX.abs() > 0.001) {
              widget.onPositionChanged!(nextX, nextMarginV);
            }
          } else if (deltaMarginV != 0) {
            widget.onMarginVChanged(nextMarginV);
          }
        },
        onScaleEnd: (_) {
          _pinchBaseFontSize = null;
          if (mounted) setState(() => _showCenterGuides = false);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            captionBody,
            const SizedBox(height: 2),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 1,
              ),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.drag_handle,
                size: 14,
                color: Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _applyPreviewAnimation({
    required Widget child,
    required CaptionAnimation animation,
    required double elapsedSeconds,
  }) {
    final elapsedMs = (elapsedSeconds * 1000.0).clamp(0.0, 500.0);
    switch (animation) {
      case CaptionAnimation.none:
        return child;
      case CaptionAnimation.pop:
        final t = (elapsedMs / 70.0).clamp(0.0, 1.0);
        final scale = 0.92 + (0.08 * t);
        return Transform.scale(scale: scale, child: child);
      case CaptionAnimation.bounce:
        double scale;
        if (elapsedMs < 80) {
          scale = 0.75 + 0.37 * (elapsedMs / 80.0);
        } else if (elapsedMs < 140) {
          scale = 1.12 - 0.16 * ((elapsedMs - 80.0) / 60.0);
        } else {
          final t = ((elapsedMs - 140.0) / 50.0).clamp(0.0, 1.0);
          scale = 0.96 + 0.04 * t;
        }
        return Transform.scale(scale: scale, child: child);
      case CaptionAnimation.fade:
        final opacity = (elapsedMs / 120.0).clamp(0.0, 1.0);
        return Opacity(opacity: opacity, child: child);
      case CaptionAnimation.slideUp:
        final t = (elapsedMs / 140.0).clamp(0.0, 1.0);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 14.0 * (1.0 - t)),
            child: child,
          ),
        );
      case CaptionAnimation.zoomIn:
        final t = (elapsedMs / 110.0).clamp(0.0, 1.0);
        final scale = 1.22 - (0.22 * t);
        return Transform.scale(scale: scale, child: child);
    }
  }

  _CaptionSlice? _resolveVisibleSlice() {
    for (var bIdx = 0; bIdx < widget.blocks.length; bIdx++) {
      final block = widget.blocks[bIdx];
      if (block.words.isEmpty) continue;
      if (widget.positionSeconds < block.start ||
          widget.positionSeconds > block.end) {
        continue;
      }

      final activeEvent = CanonicalRenderSpec.resolveActiveWordEventAt(
        block,
        widget.positionSeconds,
      );
      final activePos = activeEvent?.activeWordPos ?? 0;
      final activeWord = block.words[activePos];
      final elapsed = (widget.positionSeconds - block.start).clamp(0.0, 10.0);
      final rotDeg =
          CanonicalRenderSpec.deterministicRotationDeg(block, widget.style);

      switch (widget.style.templateType) {
        case TemplateType.fullBlock:
          return _CaptionSlice(
            blockIndex: bIdx,
            lines: _splitWordsIntoLines(block.words),
            blockHighlighted: block.isHighlighted,
            activeWordPos: null,
            eventElapsedSeconds: elapsed,
            rotationDeg: rotDeg,
          );
        case TemplateType.karaokeHighlight:
        case TemplateType.boxHighlight:
        case TemplateType.focusFade:
          return _CaptionSlice(
            blockIndex: bIdx,
            lines: _splitWordsIntoLines(block.words),
            blockHighlighted: block.isHighlighted,
            activeWordPos: activePos,
            eventElapsedSeconds: elapsed,
            rotationDeg: rotDeg,
          );
        case TemplateType.wordByWord:
          return _CaptionSlice(
            blockIndex: bIdx,
            lines: [
              [activeWord],
            ],
            blockHighlighted: block.isHighlighted,
            activeWordPos: activePos,
            eventElapsedSeconds:
                (widget.positionSeconds - activeWord.start).clamp(0.0, 10.0),
            rotationDeg: rotDeg,
          );
        case TemplateType.cumulative:
          final visible = <WordToken>[];
          for (var wIdx = 0; wIdx < block.words.length; wIdx++) {
            final w = block.words[wIdx];
            if (widget.positionSeconds >= w.start || wIdx == 0) {
              visible.add(w);
            }
          }
          return _CaptionSlice(
            blockIndex: bIdx,
            lines: _splitWordsIntoLines(visible),
            blockHighlighted: block.isHighlighted,
            activeWordPos: null,
            eventElapsedSeconds: elapsed,
            rotationDeg: rotDeg,
          );
      }
    }
    return null;
  }

  List<List<WordToken>> _splitWordsIntoLines(List<WordToken> words) {
    final lines = <List<WordToken>>[];
    var current = <WordToken>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (i > 0 && w.startsNewLine && current.isNotEmpty) {
        lines.add(current);
        current = <WordToken>[];
      }
      current.add(w);
    }
    if (current.isNotEmpty) {
      lines.add(current);
    }
    return lines;
  }
}

class _CaptionSlice {
  const _CaptionSlice({
    required this.blockIndex,
    required this.lines,
    required this.blockHighlighted,
    required this.activeWordPos,
    required this.eventElapsedSeconds,
    required this.rotationDeg,
  });

  final int blockIndex;
  final List<List<WordToken>> lines;
  final bool blockHighlighted;
  final int? activeWordPos;
  final double eventElapsedSeconds;
  final double rotationDeg;
}

class _OutlinedSubtitleLines extends StatelessWidget {
  const _OutlinedSubtitleLines({
    required this.lines,
    required this.blockHighlighted,
    required this.activeWordPos,
    required this.style,
    required this.fontSize,
    required this.strokeWidth,
    required this.scale,
  });

  final List<List<WordToken>> lines;
  final bool blockHighlighted;
  final int? activeWordPos;
  final SubtitleStyleConfig style;
  final double fontSize;
  final double strokeWidth;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final textAlign = switch (style.alignment) {
      CaptionAlignment.left => TextAlign.left,
      CaptionAlignment.center => TextAlign.center,
      CaptionAlignment.right => TextAlign.right,
    };

    var globalOffset = 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: lines.map((lineWords) {
        final lineStartOffset = globalOffset;
        globalOffset += lineWords.length;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (strokeWidth > 0)
                RichText(
                  textAlign: textAlign,
                  textDirection: TextDirection.rtl,
                  text: _buildLineSpan(
                    lineWords,
                    lineStartOffset: lineStartOffset,
                    isStroke: true,
                  ),
                ),
              RichText(
                textAlign: textAlign,
                textDirection: TextDirection.rtl,
                text: _buildLineSpan(
                  lineWords,
                  lineStartOffset: lineStartOffset,
                  isStroke: false,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  TextSpan _buildLineSpan(
    List<WordToken> lineWords, {
    required int lineStartOffset,
    required bool isStroke,
  }) {
    final isActiveWordMode = activeWordPos != null &&
        style.templateType != TemplateType.wordByWord;
    final isFocusFade = style.templateType == TemplateType.focusFade;
    final activeMult = CanonicalRenderSpec.activeScaleForEmphasis(
      style.emphasisLevel,
      isActiveWordMode: isActiveWordMode,
      isFocusFade: isFocusFade,
    );

    final children = <InlineSpan>[];
    for (var i = 0; i < lineWords.length; i++) {
      final w = lineWords[i];
      final wordPosInBlock = lineStartOffset + i;
      final next = i + 1 < lineWords.length ? lineWords[i + 1].text : null;
      final isSpokenWord = activeWordPos == wordPosInBlock;
      final isAutoHighlight = !isActiveWordMode &&
          SmartHighlightService.shouldHighlightWord(
            w,
            level: style.emphasisLevel,
            blockHighlighted: blockHighlighted,
            nextWord: next,
          );

      final isHighlighted = isActiveWordMode ? isSpokenWord : isAutoHighlight;
      final effectiveSize = isHighlighted ? fontSize * activeMult : fontSize;

      Color fillColor = isHighlighted
          ? style.highlightColor
          : (isFocusFade ? style.inactiveColor : style.textColor);
      Color strokeColor = style.outlineColor;
      if (isFocusFade && !isSpokenWord) {
        final alpha = style.inactiveOpacity.clamp(0.1, 1.0);
        fillColor = fillColor.withValues(alpha: alpha);
        strokeColor = strokeColor.withValues(alpha: alpha);
      }

      final displayWord = EgyptianDialectNormalizer.convertNumerals(
        w.text,
        style.numeralStyle,
      );

      final shadowBlur = (style.shadowDepth * scale * 1.4).clamp(0.0, 6.0);
      final shadowOffset = (style.shadowDepth * scale * 0.8).clamp(0.0, 4.0);

      final textStyle = TextStyle(
        fontFamily: style.font.fontFamily,
        fontWeight: FontWeight.w700,
        fontSize: effectiveSize,
        height: 1.25,
        color: isStroke ? null : fillColor,
        foreground: isStroke
            ? (Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth
              ..strokeJoin = StrokeJoin.round
              ..color = strokeColor)
            : null,
        shadows: (isStroke ||
                style.templateType == TemplateType.boxHighlight ||
                style.shadowDepth <= 0.1)
            ? null
            : [
                Shadow(
                  color: Colors.black.withValues(alpha: 0.48),
                  offset: Offset(0, shadowOffset),
                  blurRadius: shadowBlur,
                ),
              ],
      );

      children.add(
        TextSpan(
          text: i + 1 < lineWords.length ? '$displayWord ' : displayWord,
          style: textStyle,
        ),
      );
    }

    return TextSpan(children: children);
  }
}
