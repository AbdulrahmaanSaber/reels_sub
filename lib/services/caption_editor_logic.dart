import 'dart:math' as math;

import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/word_token.dart';

/// Pure CapCut-style block grouping, multiline editing, splitting, and merging logic.
class CaptionEditorLogic {
  const CaptionEditorLogic._();

  /// Groups timed [tokens] into [CaptionBlock]s using [maxWordsPerBlock] and
  /// natural speech pauses >= [pauseThresholdSeconds].
  static List<CaptionBlock> autoGroupTokens(
    List<WordToken> tokens, {
    int maxWordsPerBlock = 7,
    double pauseThresholdSeconds = 0.65,
  }) {
    if (tokens.isEmpty) return const [];
    final safeMaxWords = math.max(1, maxWordsPerBlock);
    final blocks = <CaptionBlock>[];
    var currentWords = <WordToken>[];

    void flushCurrent() {
      if (currentWords.isEmpty) return;
      final normalized = <WordToken>[];
      for (var i = 0; i < currentWords.length; i++) {
        final w = currentWords[i];
        normalized.add(i == 0 ? w.copyWith(startsNewLine: false) : w);
      }
      blocks.add(
        CaptionBlock(
          id: 'block_${blocks.length}',
          words: normalized,
        ),
      );
      currentWords = <WordToken>[];
    }

    for (final token in tokens) {
      if (currentWords.isNotEmpty) {
        final prev = currentWords.last;
        final gap = token.start - prev.end;
        if (currentWords.length >= safeMaxWords || gap >= pauseThresholdSeconds) {
          flushCurrent();
        }
      }
      currentWords.add(token);
    }
    flushCurrent();

    return _reindexBlocks(blocks);
  }

  /// Parses user-edited multiline [editedText] back into [CaptionBlock.words].
  ///
  /// - Newlines (`\n`) set `startsNewLine = true` on the first word of each
  ///   subsequent line.
  /// - If the resulting word count matches [block.words.length], original word
  ///   timestamps are preserved verbatim.
  /// - If words were added or removed, timestamps are smoothly redistributed
  ///   across `[block.start, block.end]`.
  static CaptionBlock updateBlockFromEditableText(
    CaptionBlock block,
    String editedText,
  ) {
    final normalized =
        editedText.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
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
    final step = (rangeEnd - rangeStart) / parsedWords.length;

    final redistributed = List<WordToken>.generate(parsedWords.length, (i) {
      return WordToken(
        index: baseIndex + i,
        text: parsedWords[i].text,
        start: rangeStart + i * step,
        end: rangeStart + (i + 1) * step,
        startsNewLine: parsedWords[i].startsNewLine,
      );
    });

    return block.copyWith(words: redistributed);
  }

  /// Splits the block at [blockIndex] into two separate [CaptionBlock]s at
  /// [cursorOffset] inside `block.editableText` (or at the nearest word
  /// boundary). Returns [blocks] unchanged if the block has fewer than 2 words.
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

  /// Merges the block at [blockIndex] with the immediately following block.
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

    // Ensure first word of merged block never carries startsNewLine = true.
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
        offset += 1; // space or '\n' separator
      }
      final wordEnd = offset + block.words[i].text.length;
      if (clampedCursor <= wordEnd) {
        // If cursor is in/at the very first word, split right after it.
        if (i == 0) return 1;
        // If cursor is closer to the start of word `i` or inside it, split at `i`.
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
