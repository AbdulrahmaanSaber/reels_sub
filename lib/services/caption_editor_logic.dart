import 'dart:math' as math;

import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/ass_generator.dart';
import 'package:reels_sub/services/caption_text_sanitizer.dart';
import 'package:reels_sub/services/smart_highlight_service.dart';

/// CapCut-style block grouping (Smart / Fixed / Manual), smart 2-line wrapping,
/// multiline editing, splitting, merging, and validated timeline timing edits.
class CaptionEditorLogic {
  const CaptionEditorLogic._();

  static const Set<String> _negations = {'مش', 'ما', 'لا', 'ولا', 'مفيش'};
  static const Set<String> _currenciesAndUnits = {
    'جنيه',
    'جنيهات',
    'قرش',
    'ريال',
    'دولار',
    'كيلو',
    'جرام',
    'كجم',
    'جوز',
    'أجواز',
    'اجواز',
    'جواز',
    'قطع',
    'قطعة',
    'في',
    'المية',
  };
  static const Set<String> _linkers = {'بـ', 'من', 'على', 'عن', 'في', 'لحد'};
  static final RegExp _numericRegex = RegExp(r'\d|[٠-٩]');
  static final RegExp _sentenceStopRegex = RegExp(r'[.؟!،,]$');

  /// Groups timed [tokens] into [CaptionBlock]s according to [groupingMode],
  /// [maxWordsPerBlock], natural pauses, and Egyptian commercial phrasing.
  static List<CaptionBlock> autoGroupTokens(
    List<WordToken> tokens, {
    int maxWordsPerBlock = 7,
    double pauseThresholdSeconds = 0.65,
    bool enableSmartTwoLineSplit = true,
    bool autoHighlightOffers = true,
    GroupingMode groupingMode = GroupingMode.fixed,
    int maxCharsPerBlock = 46,
  }) {
    if (tokens.isEmpty) return const [];
    final safeMaxWords = math.max(1, maxWordsPerBlock);
    final blocks = <CaptionBlock>[];
    var currentWords = <WordToken>[];

    void flushCurrent() {
      if (currentWords.isEmpty) return;
      final normalized = <WordToken>[];
      var hasExplicitLineBreak = false;
      for (var i = 0; i < currentWords.length; i++) {
        final w = currentWords[i];
        final newLine = i == 0 ? false : w.startsNewLine;
        if (newLine) hasExplicitLineBreak = true;
        normalized.add(w.copyWith(startsNewLine: newLine));
      }

      if (enableSmartTwoLineSplit &&
          !hasExplicitLineBreak &&
          normalized.length > 5) {
        final defaultSplitIdx = normalized.length == 6 ? 4 : 5;
        final splitIdx = groupingMode == GroupingMode.smart
            ? _chooseSmartLineBreak(normalized, fallbackIdx: defaultSplitIdx)
            : defaultSplitIdx;
        normalized[splitIdx] =
            normalized[splitIdx].copyWith(startsNewLine: true);
      } else if (enableSmartTwoLineSplit &&
          !hasExplicitLineBreak &&
          groupingMode == GroupingMode.smart &&
          normalized.length >= 3) {
        final totalChars =
            normalized.map((w) => w.text.length + 1).fold(0, (a, b) => a + b);
        if (totalChars > 24) {
          final splitIdx = _chooseSmartLineBreak(
            normalized,
            fallbackIdx: (normalized.length / 2).ceil(),
          );
          if (splitIdx > 0 && splitIdx < normalized.length) {
            normalized[splitIdx] =
                normalized[splitIdx].copyWith(startsNewLine: true);
          }
        }
      }

      final isOfferBlock = autoHighlightOffers &&
          normalized.asMap().entries.any((e) {
            final next = e.key + 1 < normalized.length
                ? normalized[e.key + 1].text
                : null;
            return AssGenerator.isWordAutoHighlighted(e.value.text) ||
                SmartHighlightService.isPriceOrDiscount(
                  e.value.text,
                  nextWord: next,
                );
          });

      blocks.add(
        CaptionBlock(
          id: 'block_${blocks.length}',
          words: normalized,
          isHighlighted: isOfferBlock,
        ),
      );
      currentWords = <WordToken>[];
    }

    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      if (currentWords.isNotEmpty) {
        final prev = currentWords.last;
        final gap = token.start - prev.end;
        final blockChars = currentWords
            .map((w) => w.text.length + 1)
            .fold(0, (a, b) => a + b);

        final hitWordLimit = currentWords.length >= safeMaxWords;
        final hitGap = gap >= pauseThresholdSeconds;

        var shouldBreak = false;
        if (groupingMode == GroupingMode.smart) {
          final cohesivePair = _mustStayTogether(prev.text, token.text);
          final sentenceEnded = _sentenceStopRegex.hasMatch(prev.text.trim());
          final hitCharLimit = blockChars + token.text.length > maxCharsPerBlock;

          if (hitGap) {
            shouldBreak = true;
          } else if (sentenceEnded && currentWords.length >= 2) {
            shouldBreak = true;
          } else if (!cohesivePair &&
              (hitWordLimit || (hitCharLimit && currentWords.length >= 2))) {
            shouldBreak = true;
          } else if (currentWords.length >= safeMaxWords + 1) {
            // Hard cap even on cohesive chains.
            shouldBreak = true;
          }
        } else {
          shouldBreak = hitWordLimit || hitGap;
        }

        if (shouldBreak) {
          flushCurrent();
        }
      }
      currentWords.add(token);
    }
    flushCurrent();

    return _reindexBlocks(blocks);
  }

  static bool _mustStayTogether(String prevWord, String nextWord) {
    final p = _stripPunct(prevWord);
    final n = _stripPunct(nextWord);
    if (_negations.contains(p)) return true;
    if (_linkers.contains(p)) return true;
    if (_numericRegex.hasMatch(p) && _currenciesAndUnits.contains(n)) {
      return true;
    }
    if ((p == 'عرض' || p == 'خصم' || p == 'بدل') && _numericRegex.hasMatch(n)) {
      return true;
    }
    return false;
  }

  static int _chooseSmartLineBreak(
    List<WordToken> words, {
    required int fallbackIdx,
  }) {
    final safeFallback = fallbackIdx.clamp(1, words.length - 1);
    // Search around fallbackIdx for a split that does NOT separate cohesive pairs.
    for (var offset = 0; offset <= 2; offset++) {
      for (final sign in const [0, -1, 1]) {
        final idx = safeFallback + offset * sign;
        if (idx <= 0 || idx >= words.length) continue;
        if (!_mustStayTogether(words[idx - 1].text, words[idx].text)) {
          return idx;
        }
      }
    }
    return safeFallback;
  }

  static String _stripPunct(String s) {
    return s
        .trim()
        .replaceAll(RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true), '');
  }

  /// Parses user-edited multiline [editedText] back into [CaptionBlock.words].
  static CaptionBlock updateBlockFromEditableText(
    CaptionBlock block,
    String editedText,
  ) {
    final normalized = CaptionTextSanitizer.sanitizeForEditing(editedText);
    final lines = normalized.split('\n');

    final parsedWords = <({String text, bool startsNewLine})>[];
    var seenAnyWord = false;
    for (var lineIdx = 0; lineIdx < lines.length; lineIdx++) {
      final parts = lines[lineIdx]
          .trim()
          .split(RegExp(r'\s+'))
          .where((p) => p.isNotEmpty)
          .toList();
      if (parts.isEmpty) continue;
      for (var wIdx = 0; wIdx < parts.length; wIdx++) {
        parsedWords.add((
          text: parts[wIdx],
          startsNewLine: seenAnyWord && wIdx == 0,
        ));
        seenAnyWord = true;
      }
    }

    if (parsedWords.isEmpty) {
      return block.copyWith(words: const []);
    }

    if (parsedWords.length == block.words.length) {
      final updated = List<WordToken>.generate(parsedWords.length, (i) {
        final orig = block.words[i];
        return orig.copyWith(
          text: parsedWords[i].text,
          startsNewLine: parsedWords[i].startsNewLine,
        );
      });
      return block.copyWith(words: updated);
    }

    final baseIndex = block.words.isNotEmpty ? block.words.first.index : 0;
    final rangeStart = block.words.isNotEmpty ? block.start : 0.0;
    final rawEnd = block.words.isNotEmpty ? block.end : rangeStart + 1.0;
    final rangeEnd = rawEnd > rangeStart + 0.15 ? rawEnd : rangeStart + 0.5;
    final totalSpan = rangeEnd - rangeStart;

    final weights = List<double>.generate(
      parsedWords.length,
      (i) => (parsedWords.length > 1 && i == parsedWords.length - 1) ? 1.4 : 1.0,
    );
    final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);

    var cursor = rangeStart;
    final redistributed = List<WordToken>.generate(parsedWords.length, (i) {
      final span = totalSpan * (weights[i] / totalWeight);
      final wStart = cursor;
      final wEnd = cursor + span;
      cursor = wEnd;
      return WordToken(
        index: baseIndex + i,
        text: parsedWords[i].text,
        start: wStart,
        end: wEnd,
        startsNewLine: parsedWords[i].startsNewLine,
        isEstimatedTiming: true,
      );
    });

    return block.copyWith(words: redistributed);
  }

  static List<CaptionBlock> splitBlockAtCursor(
    List<CaptionBlock> blocks,
    int blockIndex,
    int cursorOffset,
  ) {
    if (blockIndex < 0 || blockIndex >= blocks.length) return blocks;
    final target = blocks[blockIndex];
    if (target.words.length < 2) return blocks;

    final splitWordIndex = _findSplitWordIndex(target, cursorOffset);
    final leftWords = target.words.sublist(0, splitWordIndex);
    final rightRaw = target.words.sublist(splitWordIndex);
    final rightWords = <WordToken>[
      rightRaw.first.copyWith(startsNewLine: false),
      ...rightRaw.sublist(1),
    ];

    final leftBlock = CaptionBlock(
      id: target.id,
      words: leftWords,
      isHighlighted: target.isHighlighted,
    );
    final rightBlock = CaptionBlock(
      id: '${target.id}_split_${DateTime.now().microsecondsSinceEpoch}',
      words: rightWords,
      isHighlighted: target.isHighlighted,
    );

    final updated = <CaptionBlock>[
      ...blocks.sublist(0, blockIndex),
      leftBlock,
      rightBlock,
      ...blocks.sublist(blockIndex + 1),
    ];
    return _reindexBlocks(updated);
  }

  static List<CaptionBlock> mergeBlockWithNext(
    List<CaptionBlock> blocks,
    int blockIndex,
  ) {
    if (blockIndex < 0 || blockIndex >= blocks.length - 1) return blocks;
    final current = blocks[blockIndex];
    final next = blocks[blockIndex + 1];

    final mergedWords = <WordToken>[
      ...current.words,
      ...next.words.map((w) => w.copyWith()),
    ];

    if (mergedWords.isNotEmpty && mergedWords.first.startsNewLine) {
      mergedWords[0] = mergedWords[0].copyWith(startsNewLine: false);
    }

    final mergedBlock = CaptionBlock(
      id: current.id,
      words: mergedWords,
      isHighlighted: current.isHighlighted || next.isHighlighted,
    );

    final updated = <CaptionBlock>[
      ...blocks.sublist(0, blockIndex),
      mergedBlock,
      ...blocks.sublist(blockIndex + 2),
    ];
    return _reindexBlocks(updated);
  }

  static List<CaptionBlock> toggleBlockHighlight(
    List<CaptionBlock> blocks,
    int blockIndex,
  ) {
    if (blockIndex < 0 || blockIndex >= blocks.length) return blocks;
    final updated = List<CaptionBlock>.from(blocks);
    updated[blockIndex] = updated[blockIndex].copyWith(
      isHighlighted: !updated[blockIndex].isHighlighted,
    );
    return updated;
  }

  static List<CaptionBlock> toggleWordHighlight(
    List<CaptionBlock> blocks,
    int blockIndex,
    int wordIndex,
  ) {
    if (blockIndex < 0 || blockIndex >= blocks.length) return blocks;
    final block = blocks[blockIndex];
    final updatedWords = block.words.map((w) {
      if (w.index != wordIndex) return w;
      final current = w.highlightOverride ??
          SmartHighlightService.shouldHighlightWord(w);
      return w.copyWith(highlightOverride: !current);
    }).toList(growable: false);
    final updated = List<CaptionBlock>.from(blocks);
    updated[blockIndex] = block.copyWith(words: updatedWords);
    return updated;
  }

  /// Shifts all captions globally by [deltaSeconds], clamping cleanly inside
  /// `[0.0, videoDurationSeconds]` to avoid negative or out-of-bounds timings.
  static List<CaptionBlock> shiftAllTimings(
    List<CaptionBlock> blocks,
    double deltaSeconds, {
    double? videoDurationSeconds,
  }) {
    if (blocks.isEmpty || deltaSeconds.abs() < 0.001) return blocks;
    final maxDur = (videoDurationSeconds != null && videoDurationSeconds > 0)
        ? videoDurationSeconds
        : double.infinity;

    return blocks.map((block) {
      final words = block.words.map((w) {
        final dur = math.max(0.08, w.end - w.start);
        var nextStart = math.max(0.0, w.start + deltaSeconds);
        var nextEnd = nextStart + dur;
        if (maxDur.isFinite && nextEnd > maxDur) {
          nextEnd = maxDur;
          nextStart = math.max(0.0, nextEnd - dur);
        }
        return w.copyWith(start: nextStart, end: nextEnd);
      }).toList(growable: false);
      return block.copyWith(words: words);
    }).toList(growable: false);
  }

  /// Adjusts a single block's `[newStart, newEnd]` safely without negative times,
  /// zero/inverted duration, unintended overlaps, or exceeding video duration.
  /// Snapshots `originalStart`/`originalEnd` before the first manual edit so
  /// Reset can restore the exact pre-edit timing, and handles both pure shifts
  /// and boundary resizes cleanly while keeping all word timings inside `[newStart, newEnd]`.
  static List<CaptionBlock> updateBlockTiming(
    List<CaptionBlock> blocks,
    int blockIndex,
    double newStart,
    double newEnd, {
    double? videoDurationSeconds,
    bool allowOverlap = false,
  }) {
    if (blockIndex < 0 || blockIndex >= blocks.length) return blocks;
    final target = blocks[blockIndex];
    if (target.words.isEmpty) return blocks;

    final minAllowed = (!allowOverlap && blockIndex > 0)
        ? blocks[blockIndex - 1].end
        : 0.0;
    final nextNeighborStart =
        (!allowOverlap && blockIndex + 1 < blocks.length)
            ? blocks[blockIndex + 1].start
            : double.infinity;
    final vidMax = (videoDurationSeconds != null && videoDurationSeconds > 0)
        ? videoDurationSeconds
        : double.infinity;
    final maxAllowed = math.min(nextNeighborStart, vidMax);

    var safeStart = math.max(minAllowed, newStart);
    var safeEnd = math.min(maxAllowed, newEnd);
    if (safeEnd - safeStart < 0.20) {
      if (maxAllowed.isFinite && safeStart + 0.20 > maxAllowed) {
        safeEnd = maxAllowed;
        safeStart = math.max(minAllowed, safeEnd - 0.20);
      } else {
        safeEnd = safeStart + 0.20;
      }
    }

    final oldStart = target.start;
    final oldSpan = math.max(0.08, target.end - oldStart);
    final newSpan = math.max(0.20, safeEnd - safeStart);
    final isPureShift = (newSpan - oldSpan).abs() < 0.005;
    final shiftDelta = safeStart - oldStart;

    final scaledWords = <WordToken>[];
    for (var i = 0; i < target.words.length; i++) {
      final w = target.words[i];
      final origS = w.originalStart ?? w.start;
      final origE = w.originalEnd ?? w.end;

      double wStart;
      double wEnd;
      if (isPureShift) {
        wStart = (w.start + shiftDelta).clamp(safeStart, safeEnd);
        wEnd = (w.end + shiftDelta).clamp(wStart, safeEnd);
      } else {
        final relStart = ((w.start - oldStart) / oldSpan).clamp(0.0, 1.0);
        final relEnd = ((w.end - oldStart) / oldSpan).clamp(relStart, 1.0);
        wStart = (safeStart + relStart * newSpan).clamp(safeStart, safeEnd);
        wEnd = (safeStart + relEnd * newSpan).clamp(wStart, safeEnd);
      }

      if (i == 0) wStart = safeStart;
      if (i == target.words.length - 1) wEnd = safeEnd;

      scaledWords.add(
        w.copyWith(
          start: wStart,
          end: wEnd,
          originalStart: origS,
          originalEnd: origE,
        ),
      );
    }

    final updated = List<CaptionBlock>.from(blocks);
    updated[blockIndex] = target.copyWith(words: scaledWords);
    return updated;
  }

  /// Restores a block's words to their pre-manual-adjustment timing (`originalStart`/
  /// `originalEnd`), safely clamped within non-overlapping neighbor bounds.
  static List<CaptionBlock> resetBlockTiming(
    List<CaptionBlock> blocks,
    int blockIndex, {
    double? videoDurationSeconds,
    bool allowOverlap = false,
  }) {
    if (blockIndex < 0 || blockIndex >= blocks.length) return blocks;
    final target = blocks[blockIndex];
    if (target.words.isEmpty) return blocks;

    final minAllowed = (!allowOverlap && blockIndex > 0)
        ? blocks[blockIndex - 1].end
        : 0.0;
    final nextNeighborStart =
        (!allowOverlap && blockIndex + 1 < blocks.length)
            ? blocks[blockIndex + 1].start
            : double.infinity;
    final vidMax = (videoDurationSeconds != null && videoDurationSeconds > 0)
        ? videoDurationSeconds
        : double.infinity;
    final maxAllowed = math.min(nextNeighborStart, vidMax);

    final restored = target.words.map((w) {
      final rawS = w.originalStart ?? w.start;
      final rawE = w.originalEnd ?? w.end;
      final s = rawS.clamp(minAllowed, maxAllowed);
      final e = math.max(s + 0.04, rawE).clamp(s, maxAllowed);
      return w.copyWith(
        start: s,
        end: e,
        clearOriginalTiming: true,
      );
    }).toList(growable: false);

    final updated = List<CaptionBlock>.from(blocks);
    updated[blockIndex] = target.copyWith(words: restored);
    return updated;
  }

  static List<WordToken> flattenBlocksToTokens(List<CaptionBlock> blocks) {
    final result = <WordToken>[];
    for (final block in blocks) {
      for (final word in block.words) {
        result.add(word.copyWith(index: result.length));
      }
    }
    return result;
  }

  static int _findSplitWordIndex(CaptionBlock block, int cursorOffset) {
    final clampedCursor =
        cursorOffset.clamp(0, block.editableText.length);
    var offset = 0;
    for (var i = 0; i < block.words.length; i++) {
      if (i > 0) {
        offset += 1;
      }
      final wordEnd = offset + block.words[i].text.length;
      if (clampedCursor <= wordEnd) {
        if (i == 0) return 1;
        return i;
      }
      offset = wordEnd;
    }
    return block.words.length - 1;
  }

  static List<CaptionBlock> _reindexBlocks(List<CaptionBlock> blocks) {
    var tokenIndex = 0;
    return List<CaptionBlock>.generate(blocks.length, (bIdx) {
      final block = blocks[bIdx];
      final reindexedWords = <WordToken>[];
      for (var wIdx = 0; wIdx < block.words.length; wIdx++) {
        final w = block.words[wIdx];
        reindexedWords.add(
          w.copyWith(
            index: tokenIndex++,
            startsNewLine: wIdx == 0 ? false : w.startsNewLine,
          ),
        );
      }
      return block.copyWith(words: reindexedWords);
    });
  }
}
