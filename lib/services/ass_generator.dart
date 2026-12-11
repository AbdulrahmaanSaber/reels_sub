import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';

/// Pure Dart engine that generates UTF-8 Advanced SubStation Alpha (`.ass`)
/// files with RTL shaping hints, custom `\N` line breaks, pop-in scale
/// animations, 3 template modes, and Egyptian Arabic promotional keyword
/// auto-highlighting.
class AssGenerator {
  const AssGenerator._();

  /// Matches numbers and common Egyptian Reels promotional/measurement keywords.
  static final RegExp highlightRegex =
      RegExp(r'\d+|جنيه|كيلو|أجواز|عرض|خصم|بلاش|بدل');

  static final RegExp _arabicCharRegex = RegExp(r'[\u0600-\u06FF]');

  static const String _defaultPopAnimTag =
      r'{\fscx95\fscy95\t(0,60,\fscx100\fscy100)}';
  static const String _highlightPopAnimTag =
      r'{\fscx90\fscy90\t(0,70,\fscx104\fscy104)\t(70,130,\fscx100\fscy100)}';

  static bool isWordAutoHighlighted(String word) =>
      highlightRegex.hasMatch(word);

  /// Converts a Flutter ARGB `int` (0xAARRGGBB) to ASS BGR hex `&HAABBGGRR`
  /// where ASS alpha `00` = opaque and `FF` = transparent.
  static String argbToAssColor(int argb) {
    final a = (argb >> 24) & 0xFF;
    final r = (argb >> 16) & 0xFF;
    final g = (argb >> 8) & 0xFF;
    final b = argb & 0xFF;
    final assAlpha = 255 - a;

    String hex(int v) => v.toRadixString(16).padLeft(2, '0').toUpperCase();
    return '&H${hex(assAlpha)}${hex(b)}${hex(g)}${hex(r)}';
  }

  /// Formats [seconds] into ASS timestamp `H:MM:SS.cc`.
  static String formatAssTimestamp(double seconds) {
    final safeSeconds = seconds < 0 ? 0.0 : seconds;
    final totalCs = (safeSeconds * 100).round();
    final cs = totalCs % 100;
    final totalSec = totalCs ~/ 100;
    final sec = totalSec % 60;
    final totalMin = totalSec ~/ 60;
    final min = totalMin % 60;
    final hr = totalMin ~/ 60;

    return '$hr:${min.toString().padLeft(2, '0')}:'
        '${sec.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
  }

  /// Escapes ASS special characters (`\`, `{`, `}`) inside user text.
  static String escapeAssText(String text) {
    return text
        .replaceAll(r'\', r'\\')
        .replaceAll('{', r'\{')
        .replaceAll('}', r'\}');
  }

  /// Generates a complete `.ass` document adapting `PlayResX`/`PlayResY` to
  /// vertical (`1080x1920`) or horizontal (`1920x1080`) video orientation.
  static String generateAss({
    required List<CaptionBlock> blocks,
    required SubtitleStyleConfig style,
    required int videoWidth,
    required int videoHeight,
  }) {
    final isVertical = videoHeight >= videoWidth;
    final playResX = isVertical ? 1080 : 1920;
    final playResY = isVertical ? 1920 : 1080;

    final primaryAss = argbToAssColor(style.textColorArgb);
    final outlineAss = argbToAssColor(style.outlineColorArgb);
    final highlightAss = argbToAssColor(style.highlightColorArgb);

    final baseFontSize = style.fontSize.round();
    final highlightFontSize = (style.fontSize * 1.24).round();
    final baseOutline = style.outlineThickness.toStringAsFixed(1);
    final highlightOutline = (style.outlineThickness + 2.0).toStringAsFixed(1);
    final marginV = style.marginV.clamp(20, playResY - 60);

    final buf = StringBuffer();

    buf.writeln('[Script Info]');
    buf.writeln('Title: ReelsSub Arabic Subtitles');
    buf.writeln('ScriptType: v4.00+');
    buf.writeln('PlayResX: $playResX');
    buf.writeln('PlayResY: $playResY');
    buf.writeln('WrapStyle: 2');
    buf.writeln('ScaledBorderAndShadow: yes');
    buf.writeln('');

    buf.writeln('[V4+ Styles]');
    buf.writeln(
      'Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, '
      'OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, '
      'ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, '
      'MarginL, MarginR, MarginV, Encoding',
    );
    buf.writeln(
      'Style: Default,${style.font.fontFamily},$baseFontSize,$primaryAss,'
      '$primaryAss,$outlineAss,&H90000000,-1,0,0,0,100,100,0,0,1,'
      '$baseOutline,4.0,2,45,45,$marginV,1',
    );
    buf.writeln(
      'Style: Highlight,${style.font.fontFamily},$highlightFontSize,'
      '$highlightAss,$highlightAss,$outlineAss,&HA0000000,-1,0,0,0,100,100,0,'
      '0,1,$highlightOutline,5.0,2,45,45,$marginV,1',
    );
    buf.writeln('');

    buf.writeln('[Events]');
    buf.writeln(
      'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, '
      'Effect, Text',
    );

    for (final block in blocks) {
      if (block.words.isEmpty) continue;
      switch (style.templateType) {
        case TemplateType.cumulative:
          _emitCumulativeBlock(
            buf: buf,
            block: block,
            primaryAss: primaryAss,
            highlightAss: highlightAss,
            baseFontSize: baseFontSize,
            highlightFontSize: highlightFontSize,
          );
          break;
        case TemplateType.wordByWord:
          _emitWordByWordBlock(buf: buf, block: block);
          break;
        case TemplateType.fullBlock:
          _emitFullBlock(
            buf: buf,
            block: block,
            primaryAss: primaryAss,
            highlightAss: highlightAss,
            baseFontSize: baseFontSize,
            highlightFontSize: highlightFontSize,
          );
          break;
      }
    }

    return buf.toString();
  }

  static void _emitCumulativeBlock({
    required StringBuffer buf,
    required CaptionBlock block,
    required String primaryAss,
    required String highlightAss,
    required int baseFontSize,
    required int highlightFontSize,
  }) {
    final words = block.words;
    final styleName = block.isHighlighted ? 'Highlight' : 'Default';

    for (var i = 0; i < words.length; i++) {
      final start = words[i].start;
      final end = (i + 1 < words.length)
          ? (words[i + 1].start > start ? words[i + 1].start : words[i].end)
          : (words[i].end > start ? words[i].end : start + 0.15);

      final visibleWords = words.sublist(0, i + 1);
      final formattedText = _formatWordsWithLines(
        visibleWords,
        blockHighlighted: block.isHighlighted,
        primaryAss: primaryAss,
        highlightAss: highlightAss,
        baseFontSize: baseFontSize,
        highlightFontSize: highlightFontSize,
      );

      final animPrefix = i == 0
          ? (block.isHighlighted ? _highlightPopAnimTag : _defaultPopAnimTag)
          : '';

      buf.writeln(
        'Dialogue: 0,${formatAssTimestamp(start)},${formatAssTimestamp(end)},'
        '$styleName,,0,0,0,,$animPrefix$formattedText',
      );
    }
  }

  static void _emitWordByWordBlock({
    required StringBuffer buf,
    required CaptionBlock block,
  }) {
    for (final word in block.words) {
      final start = word.start;
      final end = word.end > start ? word.end : start + 0.15;
      final highlighted =
          block.isHighlighted || isWordAutoHighlighted(word.text);
      final styleName = highlighted ? 'Highlight' : 'Default';
      final animPrefix = highlighted ? _highlightPopAnimTag : _defaultPopAnimTag;
      final escaped = _applyRtlHintIfArabic(escapeAssText(word.text));
      buf.writeln(
        'Dialogue: 0,${formatAssTimestamp(start)},${formatAssTimestamp(end)},'
        '$styleName,,0,0,0,,$animPrefix$escaped',
      );
    }
  }

  static void _emitFullBlock({
    required StringBuffer buf,
    required CaptionBlock block,
    required String primaryAss,
    required String highlightAss,
    required int baseFontSize,
    required int highlightFontSize,
  }) {
    final start = block.start;
    final end = block.end > start ? block.end : start + 0.25;
    final styleName = block.isHighlighted ? 'Highlight' : 'Default';
    final animPrefix =
        block.isHighlighted ? _highlightPopAnimTag : _defaultPopAnimTag;
    final formattedText = _formatWordsWithLines(
      block.words,
      blockHighlighted: block.isHighlighted,
      primaryAss: primaryAss,
      highlightAss: highlightAss,
      baseFontSize: baseFontSize,
      highlightFontSize: highlightFontSize,
    );

    buf.writeln(
      'Dialogue: 0,${formatAssTimestamp(start)},${formatAssTimestamp(end)},'
      '$styleName,,0,0,0,,$animPrefix$formattedText',
    );
  }

  static String _formatWordsWithLines(
    List<WordToken> words, {
    required bool blockHighlighted,
    required String primaryAss,
    required String highlightAss,
    required int baseFontSize,
    required int highlightFontSize,
  }) {
    final lines = <List<WordToken>>[];
    var currentLine = <WordToken>[];
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (i > 0 && word.startsNewLine && currentLine.isNotEmpty) {
        lines.add(currentLine);
        currentLine = <WordToken>[];
      }
      currentLine.add(word);
    }
    if (currentLine.isNotEmpty) {
      lines.add(currentLine);
    }

    final sameColor = primaryAss == highlightAss;

    final formattedLines = lines.map((lineWords) {
      final hasArabic =
          lineWords.any((w) => _arabicCharRegex.hasMatch(w.text));
      final startsWithDigit = lineWords.isNotEmpty &&
          lineWords.first.text.isNotEmpty &&
          RegExp(r'^\d').hasMatch(lineWords.first.text);
      final renderedWords = lineWords.map((w) {
        final escaped = escapeAssText(w.text);
        if (!blockHighlighted && isWordAutoHighlighted(w.text)) {
          if (sameColor) {
            return '{\\fs$highlightFontSize}$escaped{\\fs$baseFontSize}';
          }
          return '{\\c$highlightAss\\fs$highlightFontSize}$escaped'
              '{\\c$primaryAss\\fs$baseFontSize}';
        }
        return escaped;
      }).join(' ');

      return (hasArabic || startsWithDigit)
          ? '\u200F$renderedWords'
          : renderedWords;
    }).toList();

    return formattedLines.join(r'\N');
  }

  static String _applyRtlHintIfArabic(String text) {
    final needsRtl =
        _arabicCharRegex.hasMatch(text) || RegExp(r'^\d').hasMatch(text);
    return needsRtl ? '\u200F$text' : text;
  }
}
