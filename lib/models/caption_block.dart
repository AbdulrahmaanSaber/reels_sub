import 'package:flutter/foundation.dart';
import 'package:reels_sub/models/word_token.dart';

/// A CapCut-style subtitle group containing one or more timed [WordToken]s.
@immutable
class CaptionBlock {
  const CaptionBlock({
    required this.id,
    required this.words,
    this.isHighlighted = false,
  });

  final String id;
  final List<WordToken> words;
  final bool isHighlighted;

  double get start => words.isEmpty ? 0.0 : words.first.start;

  double get end => words.isEmpty ? 0.0 : words.last.end;

  /// Joins words with spaces and inserts `\n` wherever `startsNewLine == true`
  /// (after the first word in the block).
  String get editableText {
    if (words.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (i > 0) {
        buffer.write(word.startsNewLine ? '\n' : ' ');
      }
      buffer.write(word.text);
    }
    return buffer.toString();
  }

  /// Plain single-line text representation of all words in this block.
  String get plainText => words.map((w) => w.text).join(' ');

  CaptionBlock copyWith({
    String? id,
    List<WordToken>? words,
    bool? isHighlighted,
  }) {
    return CaptionBlock(
      id: id ?? this.id,
      words: words ?? this.words,
      isHighlighted: isHighlighted ?? this.isHighlighted,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CaptionBlock &&
        other.id == id &&
        listEquals(other.words, words) &&
        other.isHighlighted == isHighlighted;
  }

  @override
  int get hashCode => Object.hash(id, Object.hashAll(words), isHighlighted);
}
