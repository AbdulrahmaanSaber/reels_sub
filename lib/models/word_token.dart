import 'package:flutter/foundation.dart';

/// Represents a single timed word produced by speech-to-text or edited by the user.
@immutable
class WordToken {
  const WordToken({
    required this.index,
    required this.text,
    required this.start,
    required this.end,
    this.startsNewLine = false,
  });

  final int index;
  final String text;
  final double start;
  final double end;
  final bool startsNewLine;

  WordToken copyWith({
    int? index,
    String? text,
    double? start,
    double? end,
    bool? startsNewLine,
  }) {
    return WordToken(
      index: index ?? this.index,
      text: text ?? this.text,
      start: start ?? this.start,
      end: end ?? this.end,
      startsNewLine: startsNewLine ?? this.startsNewLine,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'index': index,
      'text': text,
      'start': start,
      'end': end,
      'startsNewLine': startsNewLine,
    };
  }

  factory WordToken.fromJson(Map<String, dynamic> json) {
    return WordToken(
      index: (json['index'] as num).toInt(),
      text: (json['text'] ?? '').toString(),
      start: (json['start'] as num).toDouble(),
      end: (json['end'] as num).toDouble(),
      startsNewLine: json['startsNewLine'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is WordToken &&
        other.index == index &&
        other.text == text &&
        other.start == start &&
        other.end == end &&
        other.startsNewLine == startsNewLine;
  }

  @override
  int get hashCode => Object.hash(index, text, start, end, startsNewLine);
}
