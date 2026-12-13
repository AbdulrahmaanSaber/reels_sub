import 'package:flutter/foundation.dart';

/// Error classification used by [GeminiProofreadService] to decide whether to
/// retry the current model, adapt request parameters, switch to the next
/// eligible fallback model, or abort immediately on a global permanent error.
enum GeminiFailureKind {
  none,
  modelSpecific,
  temporary,
  rateLimitModel,
  rateLimitGlobal,
  permanentApi,
  cancelled,
}

/// Cooperative cancellation token allowing the user to stop the Gemini
/// multi-model fallback chain at any point.
class GeminiCancellationToken {
  bool _isCancelled = false;

  bool get isCancelled => _isCancelled;

  void cancel() {
    _isCancelled = true;
  }
}

/// Immutable diagnostic record for a single Gemini model request attempt.
/// Never stores API keys or private audio payloads.
@immutable
class GeminiAttemptRecord {
  const GeminiAttemptRecord({
    required this.modelId,
    required this.attemptNumber,
    required this.modelPosition,
    required this.totalEligibleModels,
    this.httpStatusCode,
    required this.failureKind,
    this.reason,
    required this.durationSeconds,
    required this.usedAudio,
    required this.validationPassed,
    this.adaptedParameters = const [],
  });

  final String modelId;
  final int attemptNumber;
  final int modelPosition;
  final int totalEligibleModels;
  final int? httpStatusCode;
  final GeminiFailureKind failureKind;
  final String? reason;
  final double durationSeconds;
  final bool usedAudio;
  final bool validationPassed;
  final List<String> adaptedParameters;

  String toLogLine() {
    final statusStr = httpStatusCode != null ? 'HTTP $httpStatusCode' : 'ERR';
    final modeStr = usedAudio ? 'audio+text' : 'text-only';
    final validStr = validationPassed ? 'PASS' : 'FAIL';
    final adaptStr = adaptedParameters.isEmpty
        ? ''
        : ' adapted=[${adaptedParameters.join(",")}]';
    final reasonStr =
        (reason == null || reason!.isEmpty) ? '' : ' — $reason';
    return 'Gemini [$modelPosition/$totalEligibleModels] $modelId '
        '(try $attemptNumber, $modeStr, $statusStr, '
        '${failureKind.name}, valid=$validStr, '
        '${durationSeconds.toStringAsFixed(1)}s)$adaptStr$reasonStr';
  }
}

/// Live UI progress snapshot emitted as the Gemini fallback chain runs.
@immutable
class GeminiFallbackProgress {
  const GeminiFallbackProgress({
    required this.currentModel,
    required this.attemptNumber,
    required this.modelPosition,
    required this.totalEligibleModels,
    required this.isPrimary,
    required this.isFallbackSwitch,
    required this.messageEn,
    required this.messageAr,
  });

  final String currentModel;
  final int attemptNumber;
  final int modelPosition;
  final int totalEligibleModels;
  final bool isPrimary;
  final bool isFallbackSwitch;
  final String messageEn;
  final String messageAr;
}
