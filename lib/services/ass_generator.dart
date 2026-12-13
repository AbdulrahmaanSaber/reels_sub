import 'package:reels_sub/models/canonical_render_spec.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:reels_sub/services/smart_highlight_service.dart';

/// Canonical Advanced SubStation Alpha (`.ass`) & `.srt` subtitle engine with
/// RTL shaping hints, custom `\N` line breaks, 6 display modes, 6 animations,
/// deterministic sticker rotation, emphasis levels, and independent text
/// overlay layers (Opening Hooks, Promo Badges, Shop Contact bars).
class AssGenerator {
  const AssGenerator._();

  /// Matches numbers and common Egyptian Reels promotional/measurement keywords.
  static final RegExp highlightRegex =
      RegExp(r'\d+|[٠-٩]+|جنيه|كيلو|أجواز|عرض|خصم|بلاش|بدل');

  static final RegExp _arabicCharRegex = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _latinStartRegex = RegExp(r'^[A-Za-z]');
  static final RegExp _leadingLatinRunRegex = RegExp(
    r'^([A-Za-z][A-Za-z0-9_+@#.:%\-]*)(\s+)(.*)$',
  );

  static const String _defaultPopAnimTag =
      r'{\fscx95\fscy95\t(0,60,\fscx100\fscy100)}';
  static const String _highlightPopAnimTag =
      r'{\fscx90\fscy90\t(0,70,\fscx104\fscy104)\t(70,130,\fscx100\fscy100)}';
  static const String _bounceAnimTag =
      r'{\fscx75\fscy75\t(0,80,\fscx112\fscy112)\t(80,140,\fscx96\fscy96)\t(140,190,\fscx100\fscy100)}';
  static const String _fadeAnimTag = r'{\fad(120,80)}';
  static const String _zoomInAnimTag =
      r'{\fscx122\fscy122\blur3\t(0,110,\fscx100\fscy100\blur0)}';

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

  /// Returns ASS `&HAA&` transparency byte from [opacity] in `[0.0, 1.0]`.
  static String opacityToAssAlphaHex(double opacity) {
    final assAlpha = ((1.0 - opacity.clamp(0.05, 1.0)) * 255).round();
    return assAlpha.toRadixString(16).padLeft(2, '0').toUpperCase();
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

  static String formatSrtTimestamp(double seconds) {
    final safeSeconds = seconds < 0 ? 0.0 : seconds;
    final totalMs = (safeSeconds * 1000).round();
    final ms = totalMs % 1000;
    final totalSec = totalMs ~/ 1000;
    final sec = totalSec % 60;
    final totalMin = totalSec ~/ 60;
    final min = totalMin % 60;
    final hr = totalMin ~/ 60;

    return '${hr.toString().padLeft(2, '0')}:'
        '${min.toString().padLeft(2, '0')}:'
        '${sec.toString().padLeft(2, '0')},'
        '${ms.toString().padLeft(3, '0')}';
  }

  /// Generates a standalone UTF-8 `.srt` subtitle file from [blocks].
  static String generateSrt(
    List<CaptionBlock> blocks, {
    NumeralStyle numeralStyle = NumeralStyle.western,
  }) {
    final buf = StringBuffer();
    var cueIndex = 1;
    for (final block in blocks) {
      if (block.words.isEmpty) continue;
      final start = formatSrtTimestamp(block.start);
      final end = formatSrtTimestamp(
        block.end > block.start ? block.end : block.start + 0.3,
      );
      final text = EgyptianDialectNormalizer.convertNumerals(
        block.editableText,
        numeralStyle,
      );
      buf.writeln(cueIndex++);
      buf.writeln('$start --> $end');
      buf.writeln(text);
      buf.writeln('');
    }
    return buf.toString();
  }

  /// Escapes ASS special characters (`\`, `{`, `}`) inside user text.
  static String escapeAssText(String text) {
    return text
        .replaceAll(r'\', r'\\')
        .replaceAll('{', r'\{')
        .replaceAll('}', r'\}');
  }

  /// Returns ASS override tags for entrance animation, optional deterministic
  /// tilt [rotationDeg], and explicit `\pos(x,y)` when horizontal alignment shifts.
  static String animationTag(
    CaptionAnimation animation, {
    bool highlighted = false,
    int playResX = 1080,
    int playResY = 1920,
    int marginV = 380,
    int? posX,
    double rotationDeg = 0.0,
  }) {
    final needsExplicitPos = posX != null && posX != playResX ~/ 2;
    final targetX = posX ?? (playResX ~/ 2);
    final targetY = playResY - marginV;

    final baseBody = switch (animation) {
      CaptionAnimation.pop =>
        highlighted ? _highlightPopAnimTag : _defaultPopAnimTag,
      CaptionAnimation.bounce => _bounceAnimTag,
      CaptionAnimation.fade => _fadeAnimTag,
      CaptionAnimation.slideUp =>
        '{\\move($targetX,${targetY + 38},$targetX,$targetY,0,140)\\fad(100,0)}',
      CaptionAnimation.zoomIn => _zoomInAnimTag,
      CaptionAnimation.none => '',
    };

    final extraTags = StringBuffer();
    if (needsExplicitPos && animation != CaptionAnimation.slideUp) {
      extraTags.write('\\pos($targetX,$targetY)');
    }
    if (rotationDeg.abs() >= 0.05) {
      // ASS \frz rotates counter-clockwise; negate to match Flutter clockwise degrees.
      extraTags.write('\\frz${(-rotationDeg).toStringAsFixed(1)}');
    }

    if (extraTags.isEmpty) {
      return baseBody;
    }
    if (baseBody.isEmpty) {
      return '{${extraTags.toString()}}';
    }
    // Merge extra static tags neatly inside the leading brace block.
    return '{${extraTags.toString()}${baseBody.substring(1)}';
  }

  /// Generates a complete `.ass` document adapting `PlayResX`/`PlayResY` to
  /// vertical (`1080x1920`) or horizontal (`1920x1080`) video orientation.
  /// Renders speech captions on Layer 0 and text [overlays] on Layer 1.
  static String generateAss({
    required List<CaptionBlock> blocks,
    required SubtitleStyleConfig style,
    required int videoWidth,
    required int videoHeight,
    List<OverlayLayer> overlays = const [],
    double videoDurationSeconds = 0.0,
  }) {
    final res = CanonicalRenderSpec.resolutionForVideo(
      videoWidth: videoWidth,
      videoHeight: videoHeight,
    );
    final playResX = res.playResX;
    final playResY = res.playResY;

    final primaryAss = argbToAssColor(style.textColorArgb);
    final outlineAss = argbToAssColor(style.outlineColorArgb);
    final highlightAss = argbToAssColor(style.highlightColorArgb);
    final boxAss = argbToAssColor(style.boxColorArgb);
    final inactiveAss = argbToAssColor(style.inactiveColorArgb);
    final inactiveAlphaHex = opacityToAssAlphaHex(style.inactiveOpacity);

    final baseFontSize = style.fontSize.round();
    final activeMultiplier = CanonicalRenderSpec.activeScaleForEmphasis(
      style.emphasisLevel,
      isActiveWordMode: style.templateType == TemplateType.karaokeHighlight ||
          style.templateType == TemplateType.boxHighlight ||
          style.templateType == TemplateType.focusFade,
      isFocusFade: style.templateType == TemplateType.focusFade,
    );
    final highlightFontSize = (style.fontSize *
            CanonicalRenderSpec.activeScaleForEmphasis(
              style.emphasisLevel,
              isActiveWordMode: false,
            ))
        .round();
    final activeKaraokeFontSize = (style.fontSize * activeMultiplier).round();
    final baseOutline = style.outlineThickness.toStringAsFixed(1);
    final highlightOutline = (style.outlineThickness + 2.0).toStringAsFixed(1);
    final baseShadow = style.shadowDepth.toStringAsFixed(1);
    final highlightShadow =
        (style.shadowDepth > 0 ? style.shadowDepth + 1.0 : 0.0)
            .toStringAsFixed(1);
    final marginV = style.marginV.clamp(20, playResY - 60);
    final pos = CanonicalRenderSpec.canonicalPosition(
      playResX: playResX,
      playResY: playResY,
      style: style,
    );

    final assAlignment = switch (style.alignment) {
      CaptionAlignment.left => 1,
      CaptionAlignment.center => 2,
      CaptionAlignment.right => 3,
    };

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

    // CRITICAL FOR ARABIC RTL IN libass 0.17.5+:
    // Emit Encoding = -1 (FRIBIDI_PAR_ON) instead of 1 (FRIBIDI_PAR_LTR) so
    // libass enables WHOLE_TEXT_LAYOUT_IMPLICIT and keeps all inline color,
    // alpha, and size runs inside ONE unified RTL FriBidi paragraph instead of
    // breaking into separate LTR-ordered runs per word!
    if (style.templateType == TemplateType.boxHighlight) {
      final boxPad = (style.outlineThickness < 10.0
              ? 10.0
              : style.outlineThickness)
          .toStringAsFixed(1);
      buf.writeln(
        'Style: Default,${style.font.fontFamily},$baseFontSize,$primaryAss,'
        '$primaryAss,$boxAss,$boxAss,-1,0,0,0,100,100,0,0,3,'
        '$boxPad,0.0,$assAlignment,45,45,$marginV,-1',
      );
      buf.writeln(
        'Style: Highlight,${style.font.fontFamily},$highlightFontSize,'
        '$highlightAss,$highlightAss,$boxAss,$boxAss,-1,0,0,0,100,100,0,'
        '0,3,$boxPad,0.0,$assAlignment,45,45,$marginV,-1',
      );
    } else {
      buf.writeln(
        'Style: Default,${style.font.fontFamily},$baseFontSize,$primaryAss,'
        '$primaryAss,$outlineAss,&H90000000,-1,0,0,0,100,100,0,0,1,'
        '$baseOutline,$baseShadow,$assAlignment,45,45,$marginV,-1',
      );
      buf.writeln(
        'Style: Highlight,${style.font.fontFamily},$highlightFontSize,'
        '$highlightAss,$highlightAss,$outlineAss,&HA0000000,-1,0,0,0,100,100,0,'
        '0,1,$highlightOutline,$highlightShadow,$assAlignment,45,45,$marginV,-1',
      );
    }

    // Independent Overlay style (center-anchored via \pos(x,y), alignment=5).
    final hasTextOverlays = overlays.any(
      (o) =>
          o.isVisible &&
          o.type != OverlayType.logoWatermark &&
          o.text.trim().isNotEmpty,
    );
    if (hasTextOverlays) {
      buf.writeln(
        'Style: OverlayText,Cairo,52,&H00FFFFFF,&H00FFFFFF,&H00000000,&H90000000,'
        '-1,0,0,0,100,100,0,0,1,5.0,3.0,5,40,40,40,-1',
      );
      buf.writeln(
        'Style: OverlayBox,Cairo,42,&H00FFFFFF,&H00FFFFFF,&HE0000000,&HE0000000,'
        '-1,0,0,0,100,100,0,0,3,12.0,0.0,5,40,40,40,-1',
      );
    }
    buf.writeln('');

    buf.writeln('[Events]');
    buf.writeln(
      'Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, '
      'Effect, Text',
    );

    final effectiveEndSec = _resolveEffectiveEndSeconds(
      blocks: blocks,
      overlays: overlays,
      videoDurationSeconds: videoDurationSeconds,
    );

    for (final overlay in overlays) {
      if (!overlay.isVisible ||
          overlay.type == OverlayType.logoWatermark ||
          overlay.text.trim().isEmpty) {
        continue;
      }
      _emitTextOverlay(
        buf: buf,
        overlay: overlay,
        playResX: playResX,
        playResY: playResY,
        defaultEndSeconds: effectiveEndSec,
        numeralStyle: style.numeralStyle,
      );
    }

    for (final block in blocks) {
      if (block.words.isEmpty) continue;
      final rotationDeg = CanonicalRenderSpec.deterministicRotationDeg(
        block,
        style,
      );
      switch (style.templateType) {
        case TemplateType.cumulative:
          _emitCumulativeBlock(
            buf: buf,
            block: block,
            style: style,
            playResX: playResX,
            playResY: playResY,
            marginV: marginV,
            posX: pos.x,
            rotationDeg: rotationDeg,
            primaryAss: primaryAss,
            highlightAss: highlightAss,
            baseFontSize: baseFontSize,
            highlightFontSize: highlightFontSize,
          );
          break;
        case TemplateType.karaokeHighlight:
        case TemplateType.boxHighlight:
          _emitActiveWordInBlock(
            buf: buf,
            block: block,
            style: style,
            playResX: playResX,
            playResY: playResY,
            marginV: marginV,
            posX: pos.x,
            rotationDeg: rotationDeg,
            primaryAss: primaryAss,
            highlightAss: highlightAss,
            inactiveAss: inactiveAss,
            inactiveAlphaHex: inactiveAlphaHex,
            baseFontSize: baseFontSize,
            activeFontSize: activeKaraokeFontSize,
            dimInactive: false,
          );
          break;
        case TemplateType.focusFade:
          _emitActiveWordInBlock(
            buf: buf,
            block: block,
            style: style,
            playResX: playResX,
            playResY: playResY,
            marginV: marginV,
            posX: pos.x,
            rotationDeg: rotationDeg,
            primaryAss: primaryAss,
            highlightAss: highlightAss,
            inactiveAss: inactiveAss,
            inactiveAlphaHex: inactiveAlphaHex,
            baseFontSize: baseFontSize,
            activeFontSize: activeKaraokeFontSize,
            dimInactive: true,
          );
          break;
        case TemplateType.wordByWord:
          _emitWordByWordBlock(
            buf: buf,
            block: block,
            style: style,
            playResX: playResX,
            playResY: playResY,
            marginV: marginV,
            posX: pos.x,
            rotationDeg: rotationDeg,
          );
          break;
        case TemplateType.fullBlock:
          _emitFullBlock(
            buf: buf,
            block: block,
            style: style,
            playResX: playResX,
            playResY: playResY,
            marginV: marginV,
            posX: pos.x,
            rotationDeg: rotationDeg,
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

  static double _resolveEffectiveEndSeconds({
    required List<CaptionBlock> blocks,
    required List<OverlayLayer> overlays,
    required double videoDurationSeconds,
  }) {
    if (videoDurationSeconds > 0) return videoDurationSeconds;
    var maxT = 10.0;
    for (final b in blocks) {
      if (b.end > maxT) maxT = b.end;
    }
    for (final o in overlays) {
      if (o.endSeconds != null && o.endSeconds! > maxT) maxT = o.endSeconds!;
    }
    return maxT;
  }

  static void _emitTextOverlay({
    required StringBuffer buf,
    required OverlayLayer overlay,
    required int playResX,
    required int playResY,
    required double defaultEndSeconds,
    required NumeralStyle numeralStyle,
  }) {
    final start = overlay.startSeconds.clamp(0.0, 36000.0);
    final rawEnd = overlay.endSeconds ?? defaultEndSeconds;
    final end = rawEnd > start + 0.1 ? rawEnd : start + 3.0;
    final x = (overlay.posX.clamp(0.08, 0.92) * playResX).round();
    final y = (overlay.posY.clamp(0.06, 0.94) * playResY).round();

    final hasBox = overlay.backgroundColorArgb != null;
    final styleName = hasBox ? 'OverlayBox' : 'OverlayText';
    final primary = argbToAssColor(overlay.textColorArgb);
    final borderOrBox = hasBox
        ? argbToAssColor(overlay.backgroundColorArgb!)
        : argbToAssColor(overlay.outlineColorArgb);
    final outlineSize =
        hasBox ? '12.0' : overlay.outlineThickness.toStringAsFixed(1);
    final fSize = (overlay.fontSize * overlay.scale).round();

    final rawText = EgyptianDialectNormalizer.convertNumerals(
      overlay.text.trim(),
      numeralStyle,
    );
    final escapedLines = rawText
        .replaceAll('\r\n', '\n')
        .split('\n')
        .map((line) => _applyRtlHintIfArabic(escapeAssText(line)))
        .join(r'\N');

    final tags = StringBuffer()
      ..write('\\pos($x,$y)')
      ..write('\\fn${overlay.font.fontFamily}')
      ..write('\\fs$fSize')
      ..write('\\c$primary')
      ..write('\\3c$borderOrBox')
      ..write('\\bord$outlineSize');
    if (overlay.hasEntranceAnim) {
      tags.write('\\fad(160,120)');
    }

    buf.writeln(
      'Dialogue: 1,${formatAssTimestamp(start)},${formatAssTimestamp(end)},'
      '$styleName,,0,0,0,,{${tags.toString()}}$escapedLines',
    );
  }

  static void _emitCumulativeBlock({
    required StringBuffer buf,
    required CaptionBlock block,
    required SubtitleStyleConfig style,
    required int playResX,
    required int playResY,
    required int marginV,
    required int posX,
    required double rotationDeg,
    required String primaryAss,
    required String highlightAss,
    required int baseFontSize,
    required int highlightFontSize,
  }) {
    final words = block.words;
    final events = CanonicalRenderSpec.buildActiveWordEvents(block);
    final styleName = block.isHighlighted ? 'Highlight' : 'Default';

    for (var i = 0; i < events.length; i++) {
      final ev = events[i];
      final visibleWords = words.sublist(0, ev.activeWordPos + 1);
      final formattedText = _formatWordsWithLines(
        visibleWords,
        blockHighlighted: block.isHighlighted,
        emphasisLevel: style.emphasisLevel,
        numeralStyle: style.numeralStyle,
        primaryAss: primaryAss,
        highlightAss: highlightAss,
        baseFontSize: baseFontSize,
        highlightFontSize: highlightFontSize,
      );

      final animPrefix = i == 0
          ? animationTag(
              style.animation,
              highlighted: block.isHighlighted,
              playResX: playResX,
              playResY: playResY,
              marginV: marginV,
              posX: posX,
              rotationDeg: rotationDeg,
            )
          : animationTag(
              CaptionAnimation.none,
              playResX: playResX,
              playResY: playResY,
              marginV: marginV,
              posX: posX,
              rotationDeg: rotationDeg,
            );

      buf.writeln(
        'Dialogue: 0,${formatAssTimestamp(ev.start)},${formatAssTimestamp(ev.end)},'
        '$styleName,,0,0,0,,$animPrefix$formattedText',
      );
    }
  }

  static void _emitActiveWordInBlock({
    required StringBuffer buf,
    required CaptionBlock block,
    required SubtitleStyleConfig style,
    required int playResX,
    required int playResY,
    required int marginV,
    required int posX,
    required double rotationDeg,
    required String primaryAss,
    required String highlightAss,
    required String inactiveAss,
    required String inactiveAlphaHex,
    required int baseFontSize,
    required int activeFontSize,
    required bool dimInactive,
  }) {
    final words = block.words;
    final events = CanonicalRenderSpec.buildActiveWordEvents(block);
    const styleName = 'Default';

    for (var i = 0; i < events.length; i++) {
      final ev = events[i];
      final formattedText = _formatActiveWordLines(
        words,
        activeIndex: ev.activeWordPos,
        numeralStyle: style.numeralStyle,
        primaryAss: dimInactive ? inactiveAss : primaryAss,
        highlightAss: highlightAss,
        inactiveAlphaHex: inactiveAlphaHex,
        baseFontSize: baseFontSize,
        activeFontSize: activeFontSize,
        dimInactive: dimInactive,
      );

      final animPrefix = i == 0
          ? animationTag(
              style.animation,
              highlighted: block.isHighlighted,
              playResX: playResX,
              playResY: playResY,
              marginV: marginV,
              posX: posX,
              rotationDeg: rotationDeg,
            )
          : animationTag(
              CaptionAnimation.none,
              playResX: playResX,
              playResY: playResY,
              marginV: marginV,
              posX: posX,
              rotationDeg: rotationDeg,
            );

      buf.writeln(
        'Dialogue: 0,${formatAssTimestamp(ev.start)},${formatAssTimestamp(ev.end)},'
        '$styleName,,0,0,0,,$animPrefix$formattedText',
      );
    }
  }

  static void _emitWordByWordBlock({
    required StringBuffer buf,
    required CaptionBlock block,
    required SubtitleStyleConfig style,
    required int playResX,
    required int playResY,
    required int marginV,
    required int posX,
    required double rotationDeg,
  }) {
    for (var i = 0; i < block.words.length; i++) {
      final word = block.words[i];
      final nextWord =
          i + 1 < block.words.length ? block.words[i + 1].text : null;
      final start = word.start;
      final end = word.end > start ? word.end : start + 0.15;
      final highlighted = SmartHighlightService.shouldHighlightWord(
        word,
        level: style.emphasisLevel,
        blockHighlighted: block.isHighlighted,
        nextWord: nextWord,
      );
      final styleName = highlighted ? 'Highlight' : 'Default';
      final animPrefix = animationTag(
        style.animation,
        highlighted: highlighted,
        playResX: playResX,
        playResY: playResY,
        marginV: marginV,
        posX: posX,
        rotationDeg: rotationDeg,
      );
      final displayWord = EgyptianDialectNormalizer.convertNumerals(
        word.text,
        style.numeralStyle,
      );
      final escaped = _applyRtlHintIfArabic(escapeAssText(displayWord));
      buf.writeln(
        'Dialogue: 0,${formatAssTimestamp(start)},${formatAssTimestamp(end)},'
        '$styleName,,0,0,0,,$animPrefix$escaped',
      );
    }
  }

  static void _emitFullBlock({
    required StringBuffer buf,
    required CaptionBlock block,
    required SubtitleStyleConfig style,
    required int playResX,
    required int playResY,
    required int marginV,
    required int posX,
    required double rotationDeg,
    required String primaryAss,
    required String highlightAss,
    required int baseFontSize,
    required int highlightFontSize,
  }) {
    final start = block.start;
    final end = block.end > start ? block.end : start + 0.25;
    final styleName = block.isHighlighted ? 'Highlight' : 'Default';
    final animPrefix = animationTag(
      style.animation,
      highlighted: block.isHighlighted,
      playResX: playResX,
      playResY: playResY,
      marginV: marginV,
      posX: posX,
      rotationDeg: rotationDeg,
    );
    final formattedText = _formatWordsWithLines(
      block.words,
      blockHighlighted: block.isHighlighted,
      emphasisLevel: style.emphasisLevel,
      numeralStyle: style.numeralStyle,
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

  static List<List<({int globalIndex, WordToken token})>> _groupIntoLines(
    List<WordToken> words,
  ) {
    final lines = <List<({int globalIndex, WordToken token})>>[];
    var currentLine = <({int globalIndex, WordToken token})>[];
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (i > 0 && word.startsNewLine && currentLine.isNotEmpty) {
        lines.add(currentLine);
        currentLine = <({int globalIndex, WordToken token})>[];
      }
      currentLine.add((globalIndex: i, token: word));
    }
    if (currentLine.isNotEmpty) {
      lines.add(currentLine);
    }
    return lines;
  }

  static String _formatWordsWithLines(
    List<WordToken> words, {
    required bool blockHighlighted,
    required EmphasisLevel emphasisLevel,
    required NumeralStyle numeralStyle,
    required String primaryAss,
    required String highlightAss,
    required int baseFontSize,
    required int highlightFontSize,
  }) {
    final lines = _groupIntoLines(words);
    final sameColor = primaryAss == highlightAss;

    final formattedLines = lines.map((lineEntries) {
      final hasArabic =
          lineEntries.any((e) => _arabicCharRegex.hasMatch(e.token.text));
      final startsWithDigit = lineEntries.isNotEmpty &&
          lineEntries.first.token.text.isNotEmpty &&
          RegExp(r'^[\d٠-٩]').hasMatch(lineEntries.first.token.text);
      final startsWithLatin = lineEntries.isNotEmpty &&
          _latinStartRegex.hasMatch(lineEntries.first.token.text);

      var posInLine = 0;
      final renderedWords = lineEntries.map((entry) {
        final isFirstInLine = posInLine == 0;
        posInLine++;
        final w = entry.token;
        final next = entry.globalIndex + 1 < words.length
            ? words[entry.globalIndex + 1].text
            : null;
        final converted =
            EgyptianDialectNormalizer.convertNumerals(w.text, numeralStyle);
        final escaped = escapeAssText(converted);
        final safeWord = (hasArabic && startsWithLatin && isFirstInLine)
            ? '\u2066$escaped\u2069'
            : escaped;
        final shouldHighlight = !blockHighlighted &&
            SmartHighlightService.shouldHighlightWord(
              w,
              level: emphasisLevel,
              blockHighlighted: false,
              nextWord: next,
            );
        if (shouldHighlight) {
          if (sameColor) {
            return '{\\fs$highlightFontSize}$safeWord{\\fs$baseFontSize}';
          }
          return '{\\c$highlightAss\\fs$highlightFontSize}$safeWord'
              '{\\c$primaryAss\\fs$baseFontSize}';
        }
        return safeWord;
      }).join(' ');

      if (hasArabic && startsWithLatin) {
        return '\u200F\u2067$renderedWords\u2069';
      }
      return (hasArabic || startsWithDigit)
          ? '\u200F$renderedWords'
          : renderedWords;
    }).toList();

    return formattedLines.join(r'\N');
  }

  static String _formatActiveWordLines(
    List<WordToken> words, {
    required int activeIndex,
    required NumeralStyle numeralStyle,
    required String primaryAss,
    required String highlightAss,
    required String inactiveAlphaHex,
    required int baseFontSize,
    required int activeFontSize,
    required bool dimInactive,
  }) {
    final lines = _groupIntoLines(words);
    final formattedLines = lines.map((lineEntries) {
      final hasArabic =
          lineEntries.any((e) => _arabicCharRegex.hasMatch(e.token.text));
      final startsWithDigit = lineEntries.isNotEmpty &&
          lineEntries.first.token.text.isNotEmpty &&
          RegExp(r'^[\d٠-٩]').hasMatch(lineEntries.first.token.text);
      final startsWithLatin = lineEntries.isNotEmpty &&
          _latinStartRegex.hasMatch(lineEntries.first.token.text);

      var posInLine = 0;
      final renderedWords = lineEntries.map((entry) {
        final isFirstInLine = posInLine == 0;
        posInLine++;
        final converted = EgyptianDialectNormalizer.convertNumerals(
          entry.token.text,
          numeralStyle,
        );
        final escaped = escapeAssText(converted);
        final safeWord = (hasArabic && startsWithLatin && isFirstInLine)
            ? '\u2066$escaped\u2069'
            : escaped;
        if (entry.globalIndex == activeIndex) {
          if (dimInactive) {
            return '{\\alpha&H00&\\c$highlightAss\\fs$activeFontSize}$safeWord'
                '{\\alpha&H$inactiveAlphaHex&\\c$primaryAss\\fs$baseFontSize}';
          }
          return '{\\c$highlightAss\\fs$activeFontSize}$safeWord'
              '{\\c$primaryAss\\fs$baseFontSize}';
        }
        return safeWord;
      }).join(' ');

      final wrappedWords = (hasArabic && startsWithLatin)
          ? '\u200F\u2067$renderedWords\u2069'
          : ((hasArabic || startsWithDigit)
              ? '\u200F$renderedWords'
              : renderedWords);

      return dimInactive
          ? '{\\alpha&H$inactiveAlphaHex&\\c$primaryAss\\fs$baseFontSize}$wrappedWords'
          : wrappedWords;
    }).toList();

    return formattedLines.join(r'\N');
  }

  /// Applies safe RTL directional framing. When an Arabic line starts with Latin
  /// ASCII letters (e.g., `POV: لما...`), prepends RLM (`\u200F`) so UBA P2
  /// under `FRIBIDI_PAR_ON` resolves paragraph base direction as RTL, while
  /// wrapping the leading Latin run with LRI (`\u2066...\u2069`) inside RLI (`\u2067...\u2069`)
  /// so punctuation like `:` stays attached to `POV:` cleanly.
  static String _applyRtlHintIfArabic(String text) {
    if (_arabicCharRegex.hasMatch(text)) {
      final m = _leadingLatinRunRegex.firstMatch(text);
      if (m != null) {
        return '\u200F\u2067\u2066${m.group(1)}\u2069${m.group(2)}${m.group(3)}\u2069';
      }
      if (_latinStartRegex.hasMatch(text)) {
        return '\u200F\u2067\u2066$text\u2069\u2069';
      }
      return '\u200F$text';
    }
    if (RegExp(r'^[\d٠-٩]').hasMatch(text)) {
      return '\u200F$text';
    }
    return text;
  }
}
