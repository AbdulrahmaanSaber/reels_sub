import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';

/// Probed dimensions, rotation, and duration of an input video.
class VideoMetadata {
  const VideoMetadata({
    required this.width,
    required this.height,
    required this.rotation,
    required this.durationSeconds,
  });

  final int width;
  final int height;
  final int rotation;
  final double durationSeconds;

  int get displayWidth {
    final normalized = ((rotation % 360) + 360) % 360;
    return (normalized == 90 || normalized == 270) ? height : width;
  }

  int get displayHeight {
    final normalized = ((rotation % 360) + 360) % 360;
    return (normalized == 90 || normalized == 270) ? width : height;
  }

  bool get isVertical => displayHeight >= displayWidth;
}

/// Wraps FFprobe / FFmpegKit operations for audio extraction and ASS burn-in.
class FFmpegService {
  Future<VideoMetadata> probeVideo(String videoPath) async {
    final session = await FFprobeKit.getMediaInformation(videoPath);
    final info = session.getMediaInformation();

    var width = 1080;
    var height = 1920;
    var rotation = 0;
    var durationSeconds = 0.0;

    if (info != null) {
      final rawDuration = info.getDuration();
      if (rawDuration != null) {
        durationSeconds = double.tryParse(rawDuration) ?? 0.0;
      }

      for (final stream in info.getStreams()) {
        if (stream.getType() == 'video') {
          width = stream.getWidth() ?? width;
          height = stream.getHeight() ?? height;
          rotation = _extractRotation(stream.getAllProperties());
          break;
        }
      }
    }

    return VideoMetadata(
      width: width,
      height: height,
      rotation: rotation,
      durationSeconds: durationSeconds,
    );
  }

  int _extractRotation(Map<dynamic, dynamic>? props) {
    if (props == null) return 0;

    final tags = props['tags'];
    if (tags is Map) {
      final rotateRaw = tags['rotate'];
      if (rotateRaw != null) {
        final parsed = int.tryParse(rotateRaw.toString());
        if (parsed != null) return parsed;
      }
    }

    final sideData = props['side_data_list'];
    if (sideData is List) {
      for (final item in sideData) {
        if (item is Map && item['rotation'] != null) {
          final parsed = num.tryParse(item['rotation'].toString());
          if (parsed != null) return parsed.round();
        }
      }
    }

    return 0;
  }

  /// Extracts 16 kHz mono MP3 audio from [videoPath] for Groq Whisper upload.
  Future<String> extractAudioToMp3({
    required String videoPath,
    required String outputMp3Path,
  }) async {
    final outFile = File(outputMp3Path);
    if (await outFile.exists()) {
      await outFile.delete();
    }

    final args = <String>[
      '-y',
      '-i',
      videoPath,
      '-vn',
      '-ac',
      '1',
      '-ar',
      '16000',
      '-b:a',
      '64k',
      '-f',
      'mp3',
      outputMp3Path,
    ];

    final session = await FFmpegKit.executeWithArguments(args);
    final returnCode = await session.getReturnCode();
    if (!ReturnCode.isSuccess(returnCode)) {
      final logs = await session.getAllLogsAsString();
      throw Exception(
        'Audio extraction failed (code ${returnCode?.getValue()}): '
        '${_tailLogs(logs)}',
      );
    }
    return outputMp3Path;
  }

  /// Extracts 16 kHz mono 16-bit PCM WAV from [videoPath] for offline Whisper.
  /// Optionally slices `[startSeconds, startSeconds + durationSeconds]` for
  /// fast 5-second previews or chunked long-video processing.
  Future<String> extractAudioToWav({
    required String videoPath,
    required String outputWavPath,
    double? startSeconds,
    double? durationSeconds,
  }) async {
    final outFile = File(outputWavPath);
    if (await outFile.exists()) {
      await outFile.delete();
    }

    final args = <String>[
      '-y',
      if (startSeconds != null && startSeconds > 0) ...[
        '-ss',
        startSeconds.toStringAsFixed(3),
      ],
      '-i',
      videoPath,
      if (durationSeconds != null && durationSeconds > 0) ...[
        '-t',
        durationSeconds.toStringAsFixed(3),
      ],
      '-vn',
      '-ac',
      '1',
      '-ar',
      '16000',
      '-c:a',
      'pcm_s16le',
      outputWavPath,
    ];

    final session = await FFmpegKit.executeWithArguments(args);
    final returnCode = await session.getReturnCode();
    if (!ReturnCode.isSuccess(returnCode)) {
      final logs = await session.getAllLogsAsString();
      throw Exception(
        'WAV extraction failed (code ${returnCode?.getValue()}): '
        '${_tailLogs(logs)}',
      );
    }
    return outputWavPath;
  }

  /// Burns [assFilePath] subtitles into [inputVideoPath] using `libass` and
  /// bundled fonts in [fontsDir]. Reports progress in `[0.0, 1.0]`.
  Future<String> burnSubtitles({
    required String inputVideoPath,
    required String assFilePath,
    required String fontsDir,
    required String outputVideoPath,
    required double totalDurationSeconds,
    void Function(double progress)? onProgress,
  }) async {
    final outFile = File(outputVideoPath);
    if (await outFile.exists()) {
      await outFile.delete();
    }

    final filterGraph =
        "ass='${_escapeFilterPath(assFilePath)}':fontsdir='${_escapeFilterPath(fontsDir)}'";

    final args = <String>[
      '-y',
      '-i',
      inputVideoPath,
      '-vf',
      filterGraph,
      '-c:v',
      'libx264',
      '-crf',
      '18',
      '-preset',
      'fast',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'copy',
      '-movflags',
      '+faststart',
      outputVideoPath,
    ];

    final completer = Completer<String>();
    final durationMs =
        totalDurationSeconds > 0 ? totalDurationSeconds * 1000.0 : 0.0;

    await FFmpegKit.executeWithArgumentsAsync(
      args,
      (session) async {
        final returnCode = await session.getReturnCode();
        if (ReturnCode.isSuccess(returnCode)) {
          onProgress?.call(1.0);
          if (!completer.isCompleted) {
            completer.complete(outputVideoPath);
          }
        } else if (ReturnCode.isCancel(returnCode)) {
          if (!completer.isCompleted) {
            completer.completeError(Exception('Export cancelled by user.'));
          }
        } else {
          final logs = await session.getAllLogsAsString();
          if (!completer.isCompleted) {
            completer.completeError(
              Exception(
                'Video export failed (code ${returnCode?.getValue()}): '
                '${_tailLogs(logs)}',
              ),
            );
          }
        }
      },
      null,
      (statistics) {
        if (durationMs > 0 && onProgress != null) {
          final ratio = (statistics.getTime() / durationMs).clamp(0.0, 0.99);
          onProgress(ratio);
        }
      },
    );

    return completer.future;
  }

  Future<void> cancelActiveJob() async {
    await FFmpegKit.cancel();
  }

  static String _escapeFilterPath(String path) {
    return path.replaceAll(r'\', r'\\').replaceAll("'", r"\'");
  }

  static String _tailLogs(String? logs) {
    if (logs == null || logs.isEmpty) return 'No FFmpeg logs available.';
    final lines = logs.trim().split('\n');
    final start = lines.length > 8 ? lines.length - 8 : 0;
    return lines.sublist(start).join('\n');
  }
}
