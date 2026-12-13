import 'package:flutter/foundation.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/caption_text_sanitizer.dart';

/// A CapCut-style subtitle group containing one or more timed [WordToken]s.
@immutable
class CaptionBlock {
  const CaptionBlock({
    required this.id,
    required this.words,
    this.isHighlighted = false,
    this.customRotationDeg,
  });

  final String id;
  final List<WordToken> words;
  final bool isHighlighted;

  /// Optional explicit per-block tilt override in degrees. When null and
  /// style rotation is enabled, rotation is derived deterministically from [id].
  final double? customRotationDeg;

  double get start => words.isEmpty ? 0.0 : words.first.start;

  double get end => words.isEmpty ? 0.0 : words.last.end;

  double get duration => (end - start).clamp(0.0, double.infinity);

  bool get hasManualTimingOverride => words.any(
        (w) =>
            w.originalStart != null &&
            ((w.start - w.originalStart!).abs() > 0.005 ||
                (w.end - (w.originalEnd ?? w.end)).abs() > 0.005),
      );

  /// Joins words with spaces and inserts `\n` wherever `startsNewLine == true`
  /// (after the first word in the block), returning clean raw logical text free
  /// of invisible Unicode directional controls.
  String get editableText {
    if (words.isEmpty) return '';
    final buffer = StringBuffer();
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (i > 0) {
        buffer.write(word.startsNewLine ? '\n' : ' ');
      }
      buffer.write(CaptionTextSanitizer.stripBidiControls(word.text));
    }
    return buffer.toString();
  }

  /// Plain single-line text representation of all words in this block.
  String get plainText => words.map((w) => w.text).join(' ');

  CaptionBlock copyWith({
    String? id,
    List<WordToken>? words,
    bool? isHighlighted,
    double? customRotationDeg,
    bool clearCustomRotation = false,
  }) {
    return CaptionBlock(
      id: id ?? this.id,
      words: words ?? this.words,
      isHighlighted: isHighlighted ?? this.isHighlighted,
      customRotationDeg: clearCustomRotation
          ? null
          : (customRotationDeg ?? this.customRotationDeg),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'words': words.map((w) => w.toJson()).toList(growable: false),
      'isHighlighted': isHighlighted,
      if (customRotationDeg != null) 'customRotationDeg': customRotationDeg,
    };
  }

  factory CaptionBlock.fromJson(Map<String, dynamic> json) {
    final rawWords = json['words'];
    final words = <WordToken>[];
    if (rawWords is List) {
      for (final item in rawWords) {
        if (item is Map<String, dynamic>) {
          words.add(WordToken.fromJson(item));
        } else if (item is Map) {
          words.add(WordToken.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return CaptionBlock(
      id: (json['id'] ?? 'block_0').toString(),
      words: words,
      isHighlighted: json['isHighlighted'] as bool? ?? false,
      customRotationDeg: (json['customRotationDeg'] as num?)?.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CaptionBlock &&
        other.id == id &&
        listEquals(other.words, words) &&
        other.isHighlighted == isHighlighted &&
        other.customRotationDeg == customRotationDeg;
  }

  @override
  int get hashCode =>
      Object.hash(id, Object.hashAll(words), isHighlighted, customRotationDeg);
}
