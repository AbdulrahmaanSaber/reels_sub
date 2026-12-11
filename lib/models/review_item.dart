import 'package:flutter/foundation.dart';

enum ReviewSeverity {
  high, // Prices, numbers, discounts, phone numbers
  medium, // Groq vs Gemini edits or dictionary conflict
  low, // Timing/repeated token heuristic notice
}

enum ReviewReason {
  priceOrNumberChange,
  aiEditedWord,
  dictionaryMatch,
  repeatedWord,
  timingAnomaly,
  lowAsrConfidence,
  suspectedHallucination,
}

enum ReviewStatus {
  pending,
  accepted,
  rejected,
  edited,
}

/// Evidence-based transcription discrepancy item surfaced in Smart Review.
@immutable
class ReviewItem {
  const ReviewItem({
    required this.id,
    required this.blockIndex,
    required this.wordIndex,
    required this.timestampSeconds,
    required this.originalText,
    required this.suggestedText,
    required this.reason,
    required this.severity,
    this.isModelConfidence = false,
    this.modelConfidenceValue,
    this.status = ReviewStatus.pending,
  });

  final String id;
  final int blockIndex;
  final int wordIndex;
  final double timestampSeconds;
  final String originalText;
  final String suggestedText;
  final ReviewReason reason;
  final ReviewSeverity severity;

  /// Explicitly distinguishes real ASR model confidence from heuristic suggestions.
  final bool isModelConfidence;
  final double? modelConfidenceValue;

  final ReviewStatus status;

  bool get isResolved => status != ReviewStatus.pending;

  ReviewItem copyWith({
    String? suggestedText,
    ReviewStatus? status,
  }) {
    return ReviewItem(
      id: id,
      blockIndex: blockIndex,
      wordIndex: wordIndex,
      timestampSeconds: timestampSeconds,
      originalText: originalText,
      suggestedText: suggestedText ?? this.suggestedText,
      reason: reason,
      severity: severity,
      isModelConfidence: isModelConfidence,
      modelConfidenceValue: modelConfidenceValue,
      status: status ?? this.status,
    );
  }
}
