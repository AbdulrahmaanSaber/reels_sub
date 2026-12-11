import 'dart:math' as math;

import 'package:reels_sub/models/word_token.dart';

/// Sequence-alignment service that maps edited or AI-corrected words onto the
/// original ASR word timeline while preserving exact anchor timestamps and
/// explicitly marking any interpolated spans with `isEstimatedTiming = true`.
/// Downstream words NEVER shift because only insertions/splits borrow time inside
/// surrounding anchors.
class WordAlignmentService {
  const WordAlignmentService._();

  static List<WordToken> alignCorrectedWords(
    List<WordToken> original,
    List<String> correctedWords,
  ) {
    if (correctedWords.isEmpty) return const [];
    if (original.isEmpty) {
      return List<WordToken>.generate(correctedWords.length, (i) {
        return WordToken(
          index: i,
          text: correctedWords[i],
          start: i * 0.4,
          end: (i + 1) * 0.4,
          isEstimatedTiming: true,
        );
      });
    }

    if (original.length == correctedWords.length) {
      return List<WordToken>.generate(original.length, (i) {
        return original[i].copyWith(
          index: i,
          text: correctedWords[i],
          isEstimatedTiming: false,
        );
      });
    }

    // Build LCS anchor table for typical reel length; guard large sizes with 1.4x fit.
    final n = original.length;
    final m = correctedWords.length;
    if (n * m > 250000) {
      return _redistributePreservingBounds(original, correctedWords);
    }

    final dp = List.generate(n + 1, (_) => List<int>.filled(m + 1, 0));
    for (var i = n - 1; i >= 0; i--) {
      final origNorm = _normalizeForAlign(original[i].text);
      for (var j = m - 1; j >= 0; j--) {
        if (origNorm == _normalizeForAlign(correctedWords[j])) {
          dp[i][j] = 1 + dp[i + 1][j + 1];
        } else {
          dp[i][j] = math.max(dp[i + 1][j], dp[i][j + 1]);
        }
      }
    }

    // Extract strictly increasing matched anchor pairs (origIdx, newIdx).
    final anchors = <({int origIdx, int newIdx})>[];
    var i = 0;
    var j = 0;
    while (i < n && j < m) {
      if (_normalizeForAlign(original[i].text) ==
          _normalizeForAlign(correctedWords[j])) {
        anchors.add((origIdx: i, newIdx: j));
        i++;
        j++;
      } else if (dp[i + 1][j] >= dp[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }

    if (anchors.isEmpty) {
      return _redistributePreservingBounds(original, correctedWords);
    }

    final result = List<WordToken?>.filled(m, null);

    // Fill anchor matches with exact preserved ASR timestamps.
    for (final a in anchors) {
      final orig = original[a.origIdx];
      result[a.newIdx] = orig.copyWith(
        index: a.newIdx,
        text: correctedWords[a.newIdx],
        isEstimatedTiming: false,
      );
    }

    // Fill every gap between anchors (before first, between anchors, after last).
    var prevOrigIdx = -1;
    var prevNewIdx = -1;
    final sentinels = [
      ...anchors,
      (origIdx: n, newIdx: m),
    ];

    for (final anchor in sentinels) {
      final origGapStart = prevOrigIdx + 1;
      final origGapEnd = anchor.origIdx; // exclusive
      final newGapStart = prevNewIdx + 1;
      final newGapEnd = anchor.newIdx; // exclusive
      final newCount = newGapEnd - newGapStart;

      if (newCount > 0) {
        final origCount = origGapEnd - origGapStart;

        // Equal 1-to-1 substitutions keep exact original word timestamps.
        if (origCount == newCount) {
          for (var k = 0; k < newCount; k++) {
            final orig = original[origGapStart + k];
            result[newGapStart + k] = orig.copyWith(
              index: newGapStart + k,
              text: correctedWords[newGapStart + k],
              isEstimatedTiming: false,
            );
          }
        } else {
          // Calculate exact safe time bounds inside surrounding anchors.
          final spanStart = origCount > 0
              ? original[origGapStart].start
              : (prevOrigIdx >= 0 ? original[prevOrigIdx].end : original.first.start);
          final rawSpanEnd = origCount > 0
              ? original[origGapEnd - 1].end
              : (anchor.origIdx < n ? original[anchor.origIdx].start : original.last.end);
          final spanEnd =
              rawSpanEnd > spanStart + 0.08 ? rawSpanEnd : spanStart + 0.12 * newCount;
          final step = (spanEnd - spanStart) / newCount;

          for (var k = 0; k < newCount; k++) {
            final lineBreak = k == 0 && origCount > 0
                ? original[origGapStart].startsNewLine
                : false;
            result[newGapStart + k] = WordToken(
              index: newGapStart + k,
              text: correctedWords[newGapStart + k],
              start: spanStart + k * step,
              end: spanStart + (k + 1) * step,
              startsNewLine: lineBreak,
              isEstimatedTiming: true,
            );
          }
        }
      }

      prevOrigIdx = anchor.origIdx;
      prevNewIdx = anchor.newIdx;
    }

    return result.whereType<WordToken>().toList(growable: false);
  }

  static List<WordToken> _redistributePreservingBounds(
    List<WordToken> original,
    List<String> correctedWords,
  ) {
    final start = original.first.start;
    final end = original.last.end > start + 0.15
        ? original.last.end
        : start + correctedWords.length * 0.35;
    final step = (end - start) / correctedWords.length;
    return List<WordToken>.generate(correctedWords.length, (i) {
      return WordToken(
        index: i,
        text: correctedWords[i],
        start: start + i * step,
        end: start + (i + 1) * step,
        isEstimatedTiming: true,
      );
    });
  }

  static String _normalizeForAlign(String text) {
    return text
        .trim()
        .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '')
        .replaceAll('أ', 'ا')
        .replaceAll('إ', 'ا')
        .replaceAll('آ', 'ا')
        .replaceAll('ة', 'ه')
        .replaceAll('ى', 'ي');
  }
}
