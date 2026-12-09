import 'package:flutter/material.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/ass_generator.dart';

/// Real-time Flutter overlay rendering the active caption at [positionSeconds]
/// with exact `\n` line breaks, template build mode, Arabic RTL direction,
/// outline, highlight color, and vertical drag positioning for `marginV`.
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
        final scaledStroke =
            (style.outlineThickness * scale * 2.0).clamp(0.0, 12.0);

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
                    _OutlinedSubtitleLines(
                      lines: activeSlice.lines,
                      blockHighlighted: activeSlice.blockHighlighted,
                      style: style,
                      fontSize: scaledFontSize,
                      strokeWidth: scaledStroke,
                    ),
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

  ({List<List<WordToken>> lines, bool blockHighlighted})?
      _resolveVisibleSlice() {
    for (final block in blocks) {
      if (block.words.isEmpty) continue;
      if (positionSeconds < block.start || positionSeconds > block.end) {
        continue;
      }

      switch (style.templateType) {
        case TemplateType.fullBlock:
          return (
            lines: _splitWordsIntoLines(block.words),
            blockHighlighted: block.isHighlighted,
          );
        case TemplateType.wordByWord:
          WordToken? currentWord;
          for (final w in block.words) {
            if (positionSeconds >= w.start && positionSeconds <= w.end) {
              currentWord = w;
              break;
            }
          }
          currentWord ??= block.words.lastWhere(
            (w) => positionSeconds >= w.start,
            orElse: () => block.words.first,
          );
          return (
            lines: [
              [currentWord],
            ],
            blockHighlighted: block.isHighlighted,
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

class _OutlinedSubtitleLines extends StatelessWidget {
  const _OutlinedSubtitleLines({
    required this.lines,
    required this.blockHighlighted,
    required this.style,
    required this.fontSize,
    required this.strokeWidth,
  });

  final List<List<WordToken>> lines;
  final bool blockHighlighted;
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
    final children = <InlineSpan>[];
    for (var i = 0; i < lineWords.length; i++) {
      final w = lineWords[i];
      final isHighlighted =
          blockHighlighted || AssGenerator.isWordAutoHighlighted(w.text);
      final effectiveSize = isHighlighted ? fontSize * 1.18 : fontSize;
      final fillColor = isHighlighted ? style.highlightColor : style.textColor;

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
              ..color = style.outlineColor)
            : null,
        shadows: isStroke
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
