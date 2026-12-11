import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:whisper_ggml_plus/whisper_ggml_plus.dart';

/// Manages on-device GGML Whisper models and runs 100% offline Arabic
/// speech-to-text transcription via `whisper_ggml_plus`.
class LocalWhisperService {
  static const String _modelsFolderName = 'whisper_models';
  static const String _egyptianPrompt =
      'كلام باللهجة المصرية العامية لريلز عروض وأسعار، مثل كيلو بـ800، 1200 جنيه، عرض، خصم، أجواز، وراك، بط بلدي، فراخ بيضا.';

  Future<Directory> _modelsDir() async {
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory('${supportDir.path}/$_modelsFolderName');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String> getModelFilePath(OfflineWhisperModel model) async {
    final dir = await _modelsDir();
    return '${dir.path}/${model.fileName}';
  }

  Future<bool> isModelDownloaded(OfflineWhisperModel model) async {
    final file = File(await getModelFilePath(model));
    if (!await file.exists()) return false;
    return await file.length() > 10 * 1024 * 1024;
  }

  Future<Set<OfflineWhisperModel>> getDownloadedModels() async {
    final result = <OfflineWhisperModel>{};
    for (final m in OfflineWhisperModel.values) {
      if (await isModelDownloaded(m)) {
        result.add(m);
      }
    }
    return result;
  }

  Future<void> deleteModel(OfflineWhisperModel model) async {
    final path = await getModelFilePath(model);
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
    final partFile = File('$path.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }
  }

  Future<String> downloadModel(
    OfflineWhisperModel model, {
    void Function(double progress, int receivedBytes, int totalBytes)?
        onProgress,
    http.Client? client,
  }) async {
    final targetPath = await getModelFilePath(model);
    final targetFile = File(targetPath);
    if (await isModelDownloaded(model)) {
      final size = await targetFile.length();
      onProgress?.call(1.0, size, size);
      return targetPath;
    }

    final partFile = File('$targetPath.part');
    if (await partFile.exists()) {
      await partFile.delete();
    }

    final ownsClient = client == null;
    final httpClient = client ?? http.Client();
    IOSink? sink;
    try {
      final request = http.Request('GET', model.downloadUri);
      final response = await httpClient
          .send(request)
          .timeout(const Duration(minutes: 2));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Model download failed (HTTP ${response.statusCode}).',
        );
      }

      final totalBytes =
          response.contentLength ?? (model.approxMb * 1024 * 1024);
      sink = partFile.openWrite();
      var received = 0;

      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          onProgress?.call(
            (received / totalBytes).clamp(0.0, 0.99),
            received,
            totalBytes,
          );
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      await partFile.rename(targetPath);
      onProgress?.call(1.0, received, received);
      return targetPath;
    } catch (e) {
      await sink?.close();
      if (await partFile.exists()) {
        await partFile.delete();
      }
      rethrow;
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  /// Runs on-device `whisper.cpp` transcription on a 16 kHz mono PCM WAV file.
  /// Pass [timeOffsetSeconds] when transcribing a sliced chunk so timestamps
  /// align cleanly with the full video timeline.
  Future<List<WordToken>> transcribeWav({
    required String wavPath,
    required OfflineWhisperModel model,
    int threads = 4,
    double timeOffsetSeconds = 0.0,
    NumeralStyle numeralStyle = NumeralStyle.western,
  }) async {
    final modelPath = await getModelFilePath(model);
    if (!await isModelDownloaded(model)) {
      throw Exception(
        'Offline model ${model.displayName} is not downloaded yet.',
      );
    }

    final whisper = Whisper(model: model.whisperModel);
    final response = await whisper.transcribe(
      modelPath: modelPath,
      transcribeRequest: TranscribeRequest(
        audio: wavPath,
        language: 'ar',
        splitOnWord: true,
        threads: threads,
        vadMode: WhisperVadMode.disabled,
        vadModelPath: '',
        noFallback: false,
      ),
    );

    final rawSegments = (response.segments ?? const <WhisperTranscribeSegment>[])
        .map(
          (seg) => (
            from: seg.fromTs,
            to: seg.toTs,
            text: seg.text,
          ),
        )
        .toList(growable: false);

    if (rawSegments.isEmpty && response.text.trim().isNotEmpty) {
      return segmentsToWordTokens(
        [
          (
            from: Duration.zero,
            to: const Duration(seconds: 4),
            text: response.text,
          ),
        ],
        timeOffsetSeconds: timeOffsetSeconds,
        numeralStyle: numeralStyle,
      );
    }

    return segmentsToWordTokens(
      rawSegments,
      promptHint: _egyptianPrompt,
      timeOffsetSeconds: timeOffsetSeconds,
      numeralStyle: numeralStyle,
    );
  }

  /// Converts timed Whisper segments into word-level [WordToken]s and applies
  /// offline Egyptian Arabic normalization.
  static List<WordToken> segmentsToWordTokens(
    List<({Duration from, Duration to, String text})> segments, {
    String? promptHint,
    double timeOffsetSeconds = 0.0,
    NumeralStyle numeralStyle = NumeralStyle.western,
  }) {
    final tokens = <WordToken>[];

    for (final seg in segments) {
      final words = seg.text
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      if (words.isEmpty) continue;

      final segStart = timeOffsetSeconds + (seg.from.inMilliseconds / 1000.0);
      final rawEnd = timeOffsetSeconds + (seg.to.inMilliseconds / 1000.0);
      final minSpan = words.length * 0.12;
      final segEnd = rawEnd > segStart + minSpan ? rawEnd : segStart + minSpan;
      final totalSpan = segEnd - segStart;

      // Give the final word in a multi-word segment 1.35x reading hold weight.
      final weights = List<double>.generate(
        words.length,
        (i) => (words.length > 1 && i == words.length - 1) ? 1.35 : 1.0,
      );
      final totalWeight = weights.fold<double>(0.0, (a, b) => a + b);

      var cursor = segStart;
      for (var i = 0; i < words.length; i++) {
        final wSpan = totalSpan * (weights[i] / totalWeight);
        final wEnd = cursor + wSpan;
        tokens.add(
          WordToken(
            index: tokens.length,
            text: words[i],
            start: cursor,
            end: wEnd,
          ),
        );
        cursor = wEnd;
      }
    }

    return EgyptianDialectNormalizer.normalizeTokens(
      tokens,
      numeralStyle: numeralStyle,
    );
  }
}
