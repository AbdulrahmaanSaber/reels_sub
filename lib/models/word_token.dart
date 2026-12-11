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
    this.isEstimatedTiming = false,
    this.confidence,
    this.highlightOverride,
  });

  final int index;
  final String text;
  final double start;
  final double end;
  final bool startsNewLine;

  /// True when timestamps were interpolated/redistributed (rather than direct ASR).
  final bool isEstimatedTiming;

  /// Optional model-reported confidence in `[0.0, 1.0]`. Never fabricated.
  final double? confidence;

  /// Explicit per-word manual highlight override (`true` force highlight,
  /// `false` suppress highlight, `null` follow automatic smart rules).
  final bool? highlightOverride;

  WordToken copyWith({
    int? index,
    String? text,
    double? start,
    double? end,
    bool? startsNewLine,
    bool? isEstimatedTiming,
    double? confidence,
    bool clearConfidence = false,
    bool? highlightOverride,
    bool clearHighlightOverride = false,
  }) {
    return WordToken(
      index: index ?? this.index,
      text: text ?? this.text,
      start: start ?? this.start,
      end: end ?? this.end,
      startsNewLine: startsNewLine ?? this.startsNewLine,
      isEstimatedTiming: isEstimatedTiming ?? this.isEstimatedTiming,
      confidence: clearConfidence ? null : (confidence ?? this.confidence),
      highlightOverride: clearHighlightOverride
          ? null
          : (highlightOverride ?? this.highlightOverride),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'index': index,
      'text': text,
      'start': start,
      'end': end,
      'startsNewLine': startsNewLine,
      if (isEstimatedTiming) 'isEstimatedTiming': true,
      if (confidence != null) 'confidence': confidence,
      if (highlightOverride != null) 'highlightOverride': highlightOverride,
    };
  }

  factory WordToken.fromJson(Map<String, dynamic> json) {
    return WordToken(
      index: (json['index'] as num?)?.toInt() ?? 0,
      text: (json['text'] ?? '').toString(),
      start: (json['start'] as num?)?.toDouble() ?? 0.0,
      end: (json['end'] as num?)?.toDouble() ?? 0.0,
      startsNewLine: json['startsNewLine'] as bool? ?? false,
      isEstimatedTiming: json['isEstimatedTiming'] as bool? ?? false,
      confidence: (json['confidence'] as num?)?.toDouble(),
      highlightOverride: json['highlightOverride'] as bool?,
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
        other.startsNewLine == startsNewLine &&
        other.isEstimatedTiming == isEstimatedTiming &&
        other.confidence == confidence &&
        other.highlightOverride == highlightOverride;
  }

  @override
  int get hashCode => Object.hash(
        index,
        text,
        start,
        end,
        startsNewLine,
        isEstimatedTiming,
        confidence,
        highlightOverride,
      );
}
