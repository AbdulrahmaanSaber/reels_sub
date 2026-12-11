import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:reels_sub/models/canonical_render_spec.dart';
import 'package:reels_sub/models/export_config.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/video_filter_config.dart';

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

class SilenceSegment {
  const SilenceSegment({
    required this.start,
    required this.end,
    required this.duration,
  });

  final double start;
  final double end;
  final double duration;
}

/// Wraps FFprobe / FFmpegKit operations for probing, thumbnails, audio
/// extraction, silence scanning, color grading, logo overlays, and ASS burn-in.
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

  /// Extracts a single JPEG frame thumbnail cleanly for Home project cards.
  Future<String?> extractThumbnail({
    required String videoPath,
    required String outputJpgPath,
    double atSeconds = 0.5,
  }) async {
    final outFile = File(outputJpgPath);
    if (await outFile.exists()) {
      await outFile.delete();
    }

    final args = <String>[
      '-y',
      '-ss',
      atSeconds.toStringAsFixed(2),
      '-i',
      videoPath,
      '-vframes',
      '1',
      '-vf',
      'scale=360:-2',
      '-q:v',
      '5',
      outputJpgPath,
    ];

    final session = await FFmpegKit.executeWithArguments(args);
    final code = await session.getReturnCode();
    if (ReturnCode.isSuccess(code) && await outFile.exists()) {
      return outputJpgPath;
    }
    return null;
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

  /// Non-destructive silence scan using FFmpeg `silencedetect`. Never deletes
  /// audio/video automatically — only surfaces timestamp suggestions to the UI.
  Future<List<SilenceSegment>> detectSilences({
    required String videoPath,
    double noiseDb = -32.0,
    double minDurationSec = 0.65,
  }) async {
    final args = <String>[
      '-hide_banner',
      '-i',
      videoPath,
      '-af',
      'silencedetect=noise=${noiseDb.toStringAsFixed(0)}dB:d=${minDurationSec.toStringAsFixed(2)}',
      '-f',
      'null',
      '-',
    ];

    final session = await FFmpegKit.executeWithArguments(args);
    final logs = await session.getAllLogsAsString() ?? '';
    return parseSilenceDetectLogs(logs);
  }

  static List<SilenceSegment> parseSilenceDetectLogs(String logs) {
    final startRegex = RegExp(r'silence_start:\s*([0-9]+(?:\.[0-9]+)?)');
    final endRegex = RegExp(
      r'silence_end:\s*([0-9]+(?:\.[0-9]+)?)\s*\|\s*silence_duration:\s*([0-9]+(?:\.[0-9]+)?)',
    );
    final segments = <SilenceSegment>[];
    double? pendingStart;

    for (final line in logs.split('\n')) {
      final sMatch = startRegex.firstMatch(line);
      if (sMatch != null) {
        pendingStart = double.tryParse(sMatch.group(1)!);
        continue;
      }
      final eMatch = endRegex.firstMatch(line);
      if (eMatch != null) {
        final end = double.tryParse(eMatch.group(1)!) ?? 0.0;
        final dur = double.tryParse(eMatch.group(2)!) ?? 0.0;
        final start = pendingStart ?? math.max(0.0, end - dur);
        if (dur > 0.05) {
          segments.add(SilenceSegment(start: start, end: end, duration: dur));
        }
        pendingStart = null;
      }
    }
    return segments;
  }

  /// Builds canonical video filter graph segments in exact order:
  /// Color Enhancement -> Motion Effect -> Safe Scale (never upscale) ->
  /// Optional Logo PNG Overlay -> `libass` Subtitles (captions + text overlays).
  /// Guarantees warm video filters never tint captions or logos.
  static ({
    List<String> extraInputs,
    String? vfArg,
    String? filterComplexArg,
    String videoMap,
  }) buildBurnCommandGraph({
    required String assFilePath,
    required String fontsDir,
    VideoFilterConfig? videoFilter,
    List<OverlayLayer> logoOverlays = const [],
    ExportConfig exportConfig = const ExportConfig(),
    VideoMetadata? metadata,
  }) {
    final displayW = metadata?.displayWidth ?? 1080;
    final displayH = metadata?.displayHeight ?? 1920;

    final res = CanonicalRenderSpec.resolutionForVideo(
      videoWidth: displayW,
      videoHeight: displayH,
    );

    // Determine target scale without ever upscaling beyond source dimensions.
    var targetW = displayW;
    var targetH = displayH;
    final targetShortAxis = exportConfig.resolution.shortAxis;
    final currentShortAxis = math.min(displayW, displayH);
    String? scaleFilter;
    if (targetShortAxis != null && currentShortAxis > targetShortAxis) {
      final factor = targetShortAxis / currentShortAxis;
      targetW = ((displayW * factor).round() ~/ 2) * 2;
      targetH = ((displayH * factor).round() ~/ 2) * 2;
      scaleFilter = 'scale=$targetW:$targetH';
    } else if (targetW % 2 != 0 || targetH % 2 != 0) {
      targetW = (targetW ~/ 2) * 2;
      targetH = (targetH ~/ 2) * 2;
      scaleFilter = 'scale=$targetW:$targetH';
    }

    final baseChain = <String>[
      if (videoFilter != null) ...videoFilter.buildFfmpegColorFilters(),
      if (videoFilter != null && videoFilter.motionEffect != VideoMotionEffect.none)
        ...?(() {
          final motion = videoFilter.buildFfmpegMotionFilter(
            targetW: targetW,
            targetH: targetH,
          );
          return motion == null ? null : [motion];
        })(),
      if (scaleFilter != null) scaleFilter,
    ];

    final assSegment =
        "ass='${_escapeFilterPath(assFilePath)}':fontsdir='${_escapeFilterPath(fontsDir)}'";

    final activeLogos = logoOverlays
        .where((o) =>
            o.isVisible &&
            o.type == OverlayType.logoWatermark &&
            o.imagePath != null &&
            o.imagePath!.isNotEmpty)
        .toList(growable: false);

    if (activeLogos.isEmpty) {
      final fullVf = [...baseChain, assSegment].join(',');
      return (
        extraInputs: const [],
        vfArg: fullVf,
        filterComplexArg: null,
        videoMap: '0:v:0',
      );
    }

    // Multiple inputs: [0:v] -> baseChain -> [v0]; composite each logo -> ass.
    final extraInputs = <String>[];
    final graph = StringBuffer();
    if (baseChain.isEmpty) {
      graph.write('[0:v]null[v0];');
    } else {
      graph.write('[0:v]${baseChain.join(',')}[v0];');
    }

    var currentStream = 'v0';
    for (var i = 0; i < activeLogos.length; i++) {
      final logo = activeLogos[i];
      extraInputs.addAll(['-i', logo.imagePath!]);
      final inputIdx = i + 1;
      final logoTag = 'lg$i';
      final nextTag = 'v${i + 1}';

      // Scale logo cleanly relative to target video width, apply opacity.
      final logoWidthPx = math.max(
        48,
        ((logo.scale.clamp(0.06, 0.5) * res.playResX) * (targetW / res.playResX))
            .round(),
      );
      final alpha = logo.opacity.clamp(0.1, 1.0).toStringAsFixed(2);
      graph.write(
        '[$inputIdx:v]format=rgba,scale=$logoWidthPx:-1,'
        'colorchannelmixer=aa=$alpha[$logoTag];',
      );

      final posXFrac = logo.posX.clamp(0.05, 0.95).toStringAsFixed(3);
      final posYFrac = logo.posY.clamp(0.05, 0.95).toStringAsFixed(3);
      final timingCond = logo.endSeconds != null
          ? ":enable='between(t,${logo.startSeconds.toStringAsFixed(2)},${logo.endSeconds!.toStringAsFixed(2)})'"
          : (logo.startSeconds > 0
              ? ":enable='gte(t,${logo.startSeconds.toStringAsFixed(2)})'"
              : '');

      graph.write(
        '[$currentStream][$logoTag]'
        "overlay=x='main_w*$posXFrac-overlay_w/2':y='main_h*$posYFrac-overlay_h/2'$timingCond"
        '[$nextTag];',
      );
      currentStream = nextTag;
    }

    graph.write('[$currentStream]$assSegment[vout]');
    return (
      extraInputs: extraInputs,
      vfArg: null,
      filterComplexArg: graph.toString(),
      videoMap: '[vout]',
    );
  }

  /// Burns [assFilePath] subtitles, optional color filters, and optional logo
  /// overlays into [inputVideoPath]. Supports partial 5-second [previewDurationSeconds]
  /// exports and cleans up partial output files automatically on cancel/failure.
  Future<String> burnSubtitles({
    required String inputVideoPath,
    required String assFilePath,
    required String fontsDir,
    required String outputVideoPath,
    required double totalDurationSeconds,
    VideoFilterConfig? videoFilter,
    List<OverlayLayer> logoOverlays = const [],
    ExportConfig exportConfig = const ExportConfig(),
    VideoMetadata? metadata,
    double? previewStartSeconds,
    double? previewDurationSeconds,
    void Function(double progress)? onProgress,
  }) async {
    final outFile = File(outputVideoPath);
    if (await outFile.exists()) {
      await outFile.delete();
    }

    final existingLogos = <OverlayLayer>[];
    for (final logo in logoOverlays) {
      if (logo.imagePath != null && await File(logo.imagePath!).exists()) {
        existingLogos.add(logo);
      }
    }

    final graph = buildBurnCommandGraph(
      assFilePath: assFilePath,
      fontsDir: fontsDir,
      videoFilter: videoFilter,
      logoOverlays: existingLogos,
      exportConfig: exportConfig,
      metadata: metadata,
    );

    final isPreviewClip =
        previewDurationSeconds != null && previewDurationSeconds > 0;
    final hasMotion = videoFilter != null &&
        videoFilter.motionEffect != VideoMotionEffect.none;
    final mustReencodeAudio = isPreviewClip || hasMotion;

    final args = <String>[
      '-y',
      '-i',
      inputVideoPath,
      ...graph.extraInputs,
      if (previewStartSeconds != null && previewStartSeconds > 0) ...[
        '-ss',
        previewStartSeconds.toStringAsFixed(2),
      ],
      if (isPreviewClip) ...[
        '-t',
        previewDurationSeconds.toStringAsFixed(2),
      ],
      if (graph.filterComplexArg != null) ...[
        '-filter_complex',
        graph.filterComplexArg!,
        '-map',
        graph.videoMap,
        '-map',
        '0:a?',
      ] else if (graph.vfArg != null) ...[
        '-vf',
        graph.vfArg!,
      ],
      '-c:v',
      'libx264',
      '-crf',
      '${exportConfig.quality.crf}',
      '-preset',
      isPreviewClip ? 'veryfast' : exportConfig.quality.preset,
      '-pix_fmt',
      'yuv420p',
      if (mustReencodeAudio) ...[
        '-c:a',
        'aac',
        '-b:a',
        '128k',
      ] else ...[
        '-c:a',
        'copy',
      ],
      '-movflags',
      '+faststart',
      outputVideoPath,
    ];

    final completer = Completer<String>();
    final effectiveDurSec = isPreviewClip
        ? math.min(previewDurationSeconds, totalDurationSeconds > 0 ? totalDurationSeconds : previewDurationSeconds)
        : totalDurationSeconds;
    final durationMs = effectiveDurSec > 0 ? effectiveDurSec * 1000.0 : 0.0;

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
          await _safeDeleteOutput(outFile);
          if (!completer.isCompleted) {
            completer.completeError(Exception('Export cancelled by user.'));
          }
        } else {
          final logs = await session.getAllLogsAsString();
          await _safeDeleteOutput(outFile);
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

  static Future<void> _safeDeleteOutput(File f) async {
    try {
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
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
