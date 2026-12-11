import 'package:whisper_ggml_plus/whisper_ggml_plus.dart';

/// Quantized on-device Whisper GGML models available for offline transcription.
enum OfflineWhisperModel {
  smallQ5(
    id: 'small_q5',
    displayName: 'Small Q5',
    subtitle: 'Fast & lightweight (~181 MB)',
    fileName: 'ggml-small-q5_1.bin',
    approxMb: 181,
    whisperModel: WhisperModel.small,
    isRecommended: false,
  ),
  mediumQ5(
    id: 'medium_q5',
    displayName: 'Medium Q5',
    subtitle: 'Balanced speed & accuracy (~514 MB)',
    fileName: 'ggml-medium-q5_0.bin',
    approxMb: 514,
    whisperModel: WhisperModel.medium,
    isRecommended: false,
  ),
  largeV3TurboQ5(
    id: 'large_v3_turbo_q5',
    displayName: 'Large v3 Turbo Q5',
    subtitle: 'Best Egyptian Arabic dialect accuracy (~547 MB)',
    fileName: 'ggml-large-v3-turbo-q5_0.bin',
    approxMb: 547,
    whisperModel: WhisperModel.largeV3Turbo,
    isRecommended: true,
  );

  const OfflineWhisperModel({
    required this.id,
    required this.displayName,
    required this.subtitle,
    required this.fileName,
    required this.approxMb,
    required this.whisperModel,
    required this.isRecommended,
  });

  final String id;
  final String displayName;
  final String subtitle;
  final String fileName;
  final int approxMb;
  final WhisperModel whisperModel;
  final bool isRecommended;

  Uri get downloadUri => Uri.parse(
        'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$fileName',
      );

  static OfflineWhisperModel fromId(String? id) {
    for (final m in values) {
      if (m.id == id) return m;
    }
    return largeV3TurboQ5;
  }
}
