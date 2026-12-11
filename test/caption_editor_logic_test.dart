import 'package:flutter_test/flutter_test.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/caption_editor_logic.dart';

void main() {
  List<WordToken> sampleTokens() => const [
        WordToken(index: 0, text: 'يا', start: 0.0, end: 0.3),
        WordToken(index: 1, text: 'جماعة', start: 0.3, end: 0.7),
        WordToken(index: 2, text: 'عندنا', start: 0.75, end: 1.1),
        WordToken(index: 3, text: 'عرض', start: 1.1, end: 1.5),
        WordToken(index: 4, text: 'كيلو', start: 2.5, end: 2.9), // >0.65s pause
        WordToken(index: 5, text: 'بـ', start: 2.9, end: 3.1),
        WordToken(index: 6, text: '1200', start: 3.1, end: 3.5),
        WordToken(index: 7, text: 'جنيه', start: 3.5, end: 4.0),
      ];

  test('autoGroupTokens groups by pause threshold and maxWordsPerBlock', () {
    final blocks = CaptionEditorLogic.autoGroupTokens(
      sampleTokens(),
      maxWordsPerBlock: 3,
      pauseThresholdSeconds: 0.65,
    );

    expect(blocks.length, 4);
    expect(blocks[0].words.map((w) => w.text), ['يا', 'جماعة', 'عندنا']);
    expect(blocks[0].isHighlighted, isFalse);
    expect(blocks[1].words.map((w) => w.text), ['عرض']);
    expect(blocks[1].isHighlighted, isTrue);
    expect(blocks[2].words.map((w) => w.text), ['كيلو', 'بـ', '1200']);
    expect(blocks[2].isHighlighted, isTrue);
    expect(blocks[3].words.map((w) => w.text), ['جنيه']);
    expect(blocks[3].isHighlighted, isTrue);
  });

  test('autoGroupTokens applies 5+2 smart 2-line split when block has 7 words', () {
    final sevenWords = List<WordToken>.generate(
      7,
      (i) => WordToken(
        index: i,
        text: 'كلمة$i',
        start: i * 0.4,
        end: (i + 1) * 0.4,
      ),
    );

    final blocks = CaptionEditorLogic.autoGroupTokens(
      sevenWords,
      maxWordsPerBlock: 7,
      autoHighlightOffers: false,
    );

    expect(blocks.length, 1);
    expect(blocks.first.words[5].startsNewLine, isTrue);
    expect(blocks.first.editableText, 'كلمة0 كلمة1 كلمة2 كلمة3 كلمة4\nكلمة5 كلمة6');
  });

  test('updateBlockFromEditableText preserves timestamps and sets startsNewLine on Enter', () {
    final blocks = CaptionEditorLogic.autoGroupTokens(
      sampleTokens().sublist(0, 4),
      maxWordsPerBlock: 7,
    );
    final block = blocks.first;

    final edited = CaptionEditorLogic.updateBlockFromEditableText(
      block,
      'يا جماعة\nعندنا عرض!',
    );

    expect(edited.words.length, 4);
    expect(edited.words[0].startsNewLine, isFalse);
    expect(edited.words[1].startsNewLine, isFalse);
    expect(edited.words[2].startsNewLine, isTrue);
    expect(edited.words[3].startsNewLine, isFalse);
    expect(edited.words[3].text, 'عرض!');

    for (var i = 0; i < 4; i++) {
      expect(edited.words[i].start, block.words[i].start);
      expect(edited.words[i].end, block.words[i].end);
    }
    expect(edited.editableText, 'يا جماعة\nعندنا عرض!');
  });

  test('updateBlockFromEditableText redistributes timestamps with 1.4x final hold when word count changes', () {
    final blocks = CaptionEditorLogic.autoGroupTokens(
      sampleTokens().sublist(0, 4),
      maxWordsPerBlock: 7,
    );
    final block = blocks.first; // range [0.0, 1.5]

    final edited = CaptionEditorLogic.updateBlockFromEditableText(
      block,
      'يا جماعة\nالنهاردة عندنا أقوى عرض',
    );

    expect(edited.words.length, 6);
    expect(edited.start, closeTo(0.0, 0.001));
    expect(edited.end, closeTo(1.5, 0.001));
    expect(edited.words[2].startsNewLine, isTrue);
    for (var i = 1; i < edited.words.length; i++) {
      expect(edited.words[i].start, greaterThan(edited.words[i - 1].start));
    }
    final firstSpan = edited.words.first.end - edited.words.first.start;
    final lastSpan = edited.words.last.end - edited.words.last.start;
    expect(lastSpan, closeTo(firstSpan * 1.4, 0.001));
  });

  test('splitBlockAtCursor and mergeBlockWithNext round-trip cleanly', () {
    final blocks = CaptionEditorLogic.autoGroupTokens(
      sampleTokens().sublist(0, 4),
      maxWordsPerBlock: 7,
    );
    final split = CaptionEditorLogic.splitBlockAtCursor(blocks, 0, 9);
    expect(split.length, 2);
    expect(split[0].words.map((w) => w.text), ['يا', 'جماعة']);
    expect(split[1].words.map((w) => w.text), ['عندنا', 'عرض']);
    expect(split[1].words.first.startsNewLine, isFalse);

    final merged = CaptionEditorLogic.mergeBlockWithNext(split, 0);
    expect(merged.length, 1);
    expect(merged.first.words.map((w) => w.text), ['يا', 'جماعة', 'عندنا', 'عرض']);
  });
}
