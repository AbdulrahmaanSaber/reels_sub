import 'package:flutter/foundation.dart';
import 'package:reels_sub/models/gemini_fallback_models.dart';
import 'package:reels_sub/models/word_token.dart';

enum StageOutcome {
  pending,
  running,
  success,
  fallback,
  failed,
  skipped,
}

@immutable
class WordDiff {
  const WordDiff({
    required this.index,
    required this.before,
    required this.after,
  });

  final int index;
  final String before;
  final String after;
}

/// Captures per-stage execution details, diffs between Stage 1 (Groq /
/// Offline Whisper) and Stage 2 (Gemini / Local Normalizer), and live
/// timestamped pipeline logs.
@immutable
class TranscriptionReport {
  const TranscriptionReport({
    required this.modeLabel,
    this.isPreview5s = false,
    required this.stage1Engine,
    this.stage1Outcome = StageOutcome.pending,
    this.stage1DurationSec,
    this.stage1WordCount = 0,
    this.stage1RawText = '',
    this.stage1Error,
    this.stage2Engine = '',
    this.stage2Outcome = StageOutcome.pending,
    this.stage2HttpCode,
    this.stage2ErrorDetail,
    this.stage2DurationSec,
    this.stage2FinalText = '',
    this.geminiAttempts = const [],
    this.wordDiffs = const [],
    this.logs = const [],
  });

  final String modeLabel;
  final bool isPreview5s;
  final String stage1Engine;
  final StageOutcome stage1Outcome;
  final double? stage1DurationSec;
  final int stage1WordCount;
  final String stage1RawText;
  final String? stage1Error;

  final String stage2Engine;
  final StageOutcome stage2Outcome;
  final int? stage2HttpCode;
  final String? stage2ErrorDetail;
  final double? stage2DurationSec;
  final String stage2FinalText;
  final List<GeminiAttemptRecord> geminiAttempts;

  final List<WordDiff> wordDiffs;
  final List<String> logs;

  TranscriptionReport copyWith({
    String? modeLabel,
    bool? isPreview5s,
    String? stage1Engine,
    StageOutcome? stage1Outcome,
    double? stage1DurationSec,
    int? stage1WordCount,
    String? stage1RawText,
    String? stage1Error,
    bool clearStage1Error = false,
    String? stage2Engine,
    StageOutcome? stage2Outcome,
    int? stage2HttpCode,
    bool clearStage2HttpCode = false,
    String? stage2ErrorDetail,
    bool clearStage2ErrorDetail = false,
    double? stage2DurationSec,
    String? stage2FinalText,
    List<GeminiAttemptRecord>? geminiAttempts,
    List<WordDiff>? wordDiffs,
    List<String>? logs,
  }) {
    return TranscriptionReport(
      modeLabel: modeLabel ?? this.modeLabel,
      isPreview5s: isPreview5s ?? this.isPreview5s,
      stage1Engine: stage1Engine ?? this.stage1Engine,
      stage1Outcome: stage1Outcome ?? this.stage1Outcome,
      stage1DurationSec: stage1DurationSec ?? this.stage1DurationSec,
      stage1WordCount: stage1WordCount ?? this.stage1WordCount,
      stage1RawText: stage1RawText ?? this.stage1RawText,
      stage1Error:
          clearStage1Error ? null : (stage1Error ?? this.stage1Error),
      stage2Engine: stage2Engine ?? this.stage2Engine,
      stage2Outcome: stage2Outcome ?? this.stage2Outcome,
      stage2HttpCode:
          clearStage2HttpCode ? null : (stage2HttpCode ?? this.stage2HttpCode),
      stage2ErrorDetail: clearStage2ErrorDetail
          ? null
          : (stage2ErrorDetail ?? this.stage2ErrorDetail),
      stage2DurationSec: stage2DurationSec ?? this.stage2DurationSec,
      stage2FinalText: stage2FinalText ?? this.stage2FinalText,
      geminiAttempts: geminiAttempts ?? this.geminiAttempts,
      wordDiffs: wordDiffs ?? this.wordDiffs,
      logs: logs ?? this.logs,
    );
  }

  /// Computes per-word diffs between raw Stage 1 tokens and Stage 2 output.
  static List<WordDiff> computeDiffs(
    List<WordToken> before,
    List<WordToken> after,
  ) {
    final diffs = <WordDiff>[];
    final count = before.length < after.length ? before.length : after.length;
    for (var i = 0; i < count; i++) {
      final raw = before[i].text.trim();
      final refined = after[i].text.trim();
      if (raw != refined) {
        diffs.add(
          WordDiff(
            index: before[i].index,
            before: raw,
            after: refined,
          ),
        );
      }
    }
    return diffs;
  }
}
