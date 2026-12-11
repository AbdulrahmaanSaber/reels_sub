import 'package:flutter/material.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/ass_generator.dart';

/// Real-time Flutter overlay rendering the active caption at [positionSeconds]
/// with exact `\n` line breaks, 6 viral templates, 6 live entrance animations,
/// Arabic RTL direction, outline, highlight/box colors, and drag-to-reposition.
class LiveCaptionOverlay extends StatelessWidget {
  const LiveCaptionOverlay({
    super.key,
    required this.blocks,
    required this.style,
    required this.positionSeconds,
    required this.videoWidth,
    required this.videoHeight,
    required this.onMarginVChanged,
  });

  final List<CaptionBlock> blocks;
  final SubtitleStyleConfig style;
  final double positionSeconds;
  final int videoWidth;
  final int videoHeight;
  final ValueChanged<int> onMarginVChanged;

  @override
  Widget build(BuildContext context) {
    final isVertical = videoHeight >= videoWidth;
    final playResY = isVertical ? 1920.0 : 1080.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final previewHeight = constraints.maxHeight;
        final scale = previewHeight / playResY;
        final bottomOffset = (style.marginV * scale).clamp(
          12.0,
          (previewHeight - 48.0).clamp(12.0, previewHeight),
        );

        final activeSlice = _resolveVisibleSlice();
        if (activeSlice == null) {
          return const SizedBox.shrink();
        }

        final scaledFontSize = (style.fontSize * scale).clamp(12.0, 64.0);
        final scaledStroke = style.templateType == TemplateType.boxHighlight
            ? 0.0
            : (style.outlineThickness * scale * 2.0).clamp(0.0, 12.0);

        Widget captionBody = _OutlinedSubtitleLines(
          lines: activeSlice.lines,
          blockHighlighted: activeSlice.blockHighlighted,
          activeTokenIndex: activeSlice.activeTokenIndex,
          style: style,
          fontSize: scaledFontSize,
          strokeWidth: scaledStroke,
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

        captionBody = _applyPreviewAnimation(
          child: captionBody,
          animation: style.animation,
          elapsedSeconds: activeSlice.eventElapsedSeconds,
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 16,
              right: 16,
              bottom: bottomOffset,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: (details) {
                  final deltaMarginV = (-details.delta.dy / scale).round();
                  if (deltaMarginV != 0) {
                    onMarginVChanged(style.marginV + deltaMarginV);
                  }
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
            ),
          ],
        );
      },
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

  ({
    List<List<WordToken>> lines,
    bool blockHighlighted,
    int? activeTokenIndex,
    double eventElapsedSeconds,
  })? _resolveVisibleSlice() {
    for (final block in blocks) {
      if (block.words.isEmpty) continue;
      if (positionSeconds < block.start || positionSeconds > block.end) {
        continue;
      }

      final activeWord = _findActiveWord(block.words);
      final elapsed = (positionSeconds - block.start).clamp(0.0, 10.0);

      switch (style.templateType) {
        case TemplateType.fullBlock:
          return (
            lines: _splitWordsIntoLines(block.words),
            blockHighlighted: block.isHighlighted,
            activeTokenIndex: null,
            eventElapsedSeconds: elapsed,
          );
        case TemplateType.karaokeHighlight:
        case TemplateType.boxHighlight:
        case TemplateType.focusFade:
          return (
            lines: _splitWordsIntoLines(block.words),
            blockHighlighted: block.isHighlighted,
            activeTokenIndex: activeWord.index,
            eventElapsedSeconds: elapsed,
          );
        case TemplateType.wordByWord:
          return (
            lines: [
              [activeWord],
            ],
            blockHighlighted: block.isHighlighted,
            activeTokenIndex: activeWord.index,
            eventElapsedSeconds:
                (positionSeconds - activeWord.start).clamp(0.0, 10.0),
          );
        case TemplateType.cumulative:
          final visible = <WordToken>[];
          for (final w in block.words) {
            if (positionSeconds >= w.start) {
              visible.add(w);
            }
          }
          if (visible.isEmpty) {
            visible.add(block.words.first);
          }
          return (
            lines: _splitWordsIntoLines(visible),
            blockHighlighted: block.isHighlighted,
            activeTokenIndex: null,
            eventElapsedSeconds: elapsed,
          );
      }
    }
    return null;
  }

  WordToken _findActiveWord(List<WordToken> words) {
    for (final w in words) {
      if (positionSeconds >= w.start && positionSeconds <= w.end) {
        return w;
      }
    }
    return words.lastWhere(
      (w) => positionSeconds >= w.start,
      orElse: () => words.first,
    );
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

class _OutlinedSubtitleLines extends StatelessWidget {
  const _OutlinedSubtitleLines({
    required this.lines,
    required this.blockHighlighted,
    required this.activeTokenIndex,
    required this.style,
    required this.fontSize,
    required this.strokeWidth,
  });

  final List<List<WordToken>> lines;
  final bool blockHighlighted;
  final int? activeTokenIndex;
  final SubtitleStyleConfig style;
  final double fontSize;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: lines.map((lineWords) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (strokeWidth > 0)
                RichText(
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  text: _buildLineSpan(lineWords, isStroke: true),
                ),
              RichText(
                textAlign: TextAlign.center,
                textDirection: TextDirection.rtl,
                text: _buildLineSpan(lineWords, isStroke: false),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  TextSpan _buildLineSpan(
    List<WordToken> lineWords, {
    required bool isStroke,
  }) {
    final isActiveWordMode = activeTokenIndex != null &&
        style.templateType != TemplateType.wordByWord;
    final isFocusFade = style.templateType == TemplateType.focusFade;

    final children = <InlineSpan>[];
    for (var i = 0; i < lineWords.length; i++) {
      final w = lineWords[i];
      final isSpokenWord = activeTokenIndex == w.index;
      final isAutoHighlight =
          !isActiveWordMode &&
          (blockHighlighted || AssGenerator.isWordAutoHighlighted(w.text));

      final isHighlighted = isActiveWordMode ? isSpokenWord : isAutoHighlight;
      final effectiveSize = isHighlighted
          ? fontSize * (isActiveWordMode ? 1.16 : 1.24)
          : fontSize;

      Color fillColor = isHighlighted ? style.highlightColor : style.textColor;
      Color strokeColor = style.outlineColor;
      if (isFocusFade && !isSpokenWord) {
        fillColor = fillColor.withValues(alpha: 0.45);
        strokeColor = strokeColor.withValues(alpha: 0.45);
      }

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
        shadows: isStroke || style.templateType == TemplateType.boxHighlight
            ? null
            : [
                Shadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  offset: const Offset(0, 1.5),
                  blurRadius: 3,
                ),
              ],
      );

      children.add(
        TextSpan(
          text: i + 1 < lineWords.length ? '${w.text} ' : w.text,
          style: textStyle,
        ),
      );
    }

    return TextSpan(children: children);
  }
}
