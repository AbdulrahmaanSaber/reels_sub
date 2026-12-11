import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/transcription_report.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/services/ass_generator.dart';
import 'package:reels_sub/services/caption_editor_logic.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:reels_sub/services/ffmpeg_service.dart';
import 'package:reels_sub/services/font_asset_service.dart';
import 'package:reels_sub/services/gemini_proofread_service.dart';
import 'package:reels_sub/services/local_whisper_service.dart';
import 'package:reels_sub/services/settings_service.dart';
import 'package:reels_sub/services/stt_service.dart';
import 'package:share_plus/share_plus.dart';

enum TranscriptionStage {
  idle,
  extractingAudio,
  transcribingGroq,
  polishingGemini,
  transcribingOfflineWhisper,
  normalizingEgyptian,
  ready,
  error,
}

extension TranscriptionStageLabel on TranscriptionStage {
  String get label {
    switch (this) {
      case TranscriptionStage.idle:
        return 'Ready to transcribe';
      case TranscriptionStage.extractingAudio:
        return 'Extracting audio...';
      case TranscriptionStage.transcribingGroq:
        return 'Transcribing with Groq...';
      case TranscriptionStage.polishingGemini:
        return 'Polishing Egyptian Arabic with Gemini...';
      case TranscriptionStage.transcribingOfflineWhisper:
        return 'Transcribing locally with Whisper...';
      case TranscriptionStage.normalizingEgyptian:
        return 'Polishing Egyptian dialect locally...';
      case TranscriptionStage.ready:
        return 'Subtitles ready';
      case TranscriptionStage.error:
        return 'Transcription failed';
    }
  }
}

@immutable
class EditorState {
  const EditorState({
    this.videoPath,
    this.videoMetadata = const VideoMetadata(
      width: 1080,
      height: 1920,
      rotation: 0,
      durationSeconds: 0,
    ),
    this.fontsDir,
    this.blocks = const [],
    this.style = const SubtitleStyleConfig(),
    this.transcriptionStage = TranscriptionStage.idle,
    this.stageError,
    this.transcriptionProgress,
    this.transcriptionElapsedSec = 0,
    this.transcriptionReport,
    this.isPreview5sResult = false,
    this.toastMessage,
    this.toastNonce = 0,
    this.isExporting = false,
    this.exportProgress = 0.0,
    this.exportedVideoPath,
    this.exportError,
    this.savedToGallery = false,
    this.activeBlockIndex,
    this.blocksVersion = 0,
    this.downloadedModels = const {},
    this.downloadingModel,
    this.modelDownloadProgress = 0.0,
  });

  final String? videoPath;
  final VideoMetadata videoMetadata;
  final String? fontsDir;
  final List<CaptionBlock> blocks;
  final SubtitleStyleConfig style;
  final TranscriptionStage transcriptionStage;
  final String? stageError;
  final double? transcriptionProgress;
  final int transcriptionElapsedSec;
  final TranscriptionReport? transcriptionReport;
  final bool isPreview5sResult;
  final String? toastMessage;
  final int toastNonce;
  final bool isExporting;
  final double exportProgress;
  final String? exportedVideoPath;
  final String? exportError;
  final bool savedToGallery;
  final int? activeBlockIndex;
  final int blocksVersion;
  final Set<OfflineWhisperModel> downloadedModels;
  final OfflineWhisperModel? downloadingModel;
  final double modelDownloadProgress;

  bool get isTranscribing =>
      transcriptionStage == TranscriptionStage.extractingAudio ||
      transcriptionStage == TranscriptionStage.transcribingGroq ||
      transcriptionStage == TranscriptionStage.polishingGemini ||
      transcriptionStage == TranscriptionStage.transcribingOfflineWhisper ||
      transcriptionStage == TranscriptionStage.normalizingEgyptian;

  EditorState copyWith({
    String? videoPath,
    VideoMetadata? videoMetadata,
    String? fontsDir,
    List<CaptionBlock>? blocks,
    SubtitleStyleConfig? style,
    TranscriptionStage? transcriptionStage,
    String? stageError,
    bool clearStageError = false,
    double? transcriptionProgress,
    bool clearTranscriptionProgress = false,
    int? transcriptionElapsedSec,
    TranscriptionReport? transcriptionReport,
    bool clearTranscriptionReport = false,
    bool? isPreview5sResult,
    String? toastMessage,
    int? toastNonce,
    bool? isExporting,
    double? exportProgress,
    String? exportedVideoPath,
    bool clearExportedVideoPath = false,
    String? exportError,
    bool clearExportError = false,
    bool? savedToGallery,
    int? activeBlockIndex,
    bool clearActiveBlockIndex = false,
    int? blocksVersion,
    Set<OfflineWhisperModel>? downloadedModels,
    OfflineWhisperModel? downloadingModel,
    bool clearDownloadingModel = false,
    double? modelDownloadProgress,
  }) {
    return EditorState(
      videoPath: videoPath ?? this.videoPath,
      videoMetadata: videoMetadata ?? this.videoMetadata,
      fontsDir: fontsDir ?? this.fontsDir,
      blocks: blocks ?? this.blocks,
      style: style ?? this.style,
      transcriptionStage: transcriptionStage ?? this.transcriptionStage,
      stageError: clearStageError ? null : (stageError ?? this.stageError),
      transcriptionProgress: clearTranscriptionProgress
          ? null
          : (transcriptionProgress ?? this.transcriptionProgress),
      transcriptionElapsedSec:
          transcriptionElapsedSec ?? this.transcriptionElapsedSec,
      transcriptionReport: clearTranscriptionReport
          ? null
          : (transcriptionReport ?? this.transcriptionReport),
      isPreview5sResult: isPreview5sResult ?? this.isPreview5sResult,
      toastMessage: toastMessage ?? this.toastMessage,
      toastNonce: toastNonce ?? this.toastNonce,
      isExporting: isExporting ?? this.isExporting,
      exportProgress: exportProgress ?? this.exportProgress,
      exportedVideoPath: clearExportedVideoPath
          ? null
          : (exportedVideoPath ?? this.exportedVideoPath),
      exportError: clearExportError ? null : (exportError ?? this.exportError),
      savedToGallery: savedToGallery ?? this.savedToGallery,
      activeBlockIndex: clearActiveBlockIndex
          ? null
          : (activeBlockIndex ?? this.activeBlockIndex),
      blocksVersion: blocksVersion ?? this.blocksVersion,
      downloadedModels: downloadedModels ?? this.downloadedModels,
      downloadingModel: clearDownloadingModel
          ? null
          : (downloadingModel ?? this.downloadingModel),
      modelDownloadProgress:
          modelDownloadProgress ?? this.modelDownloadProgress,
    );
  }
}

class EditorNotifier extends Notifier<EditorState> {
  final FontAssetService _fontService = FontAssetService();
  final FFmpegService _ffmpegService = FFmpegService();
  final SttService _sttService = SttService();
  final GeminiProofreadService _geminiService = GeminiProofreadService();
  final LocalWhisperService _localWhisperService = LocalWhisperService();

  Timer? _elapsedTimer;
  bool _cancelOfflineRequested = false;

  @override
  EditorState build() {
    ref.onDispose(() {
      _elapsedTimer?.cancel();
      _elapsedTimer = null;
    });
    Future.microtask(() async {
      await ensureFontsReady();
      await refreshDownloadedModels();
    });
    return const EditorState();
  }

  void _startElapsedTimer() {
    _elapsedTimer?.cancel();
    state = state.copyWith(transcriptionElapsedSec: 0);
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      state = state.copyWith(
        transcriptionElapsedSec: state.transcriptionElapsedSec + 1,
      );
    });
  }

  void _stopElapsedTimer() {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
  }

  void _appendLog(String message) {
    final report = state.transcriptionReport;
    if (report == null) return;
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final entry = '[$hh:$mm:$ss] $message';
    state = state.copyWith(
      transcriptionReport: report.copyWith(
        logs: [...report.logs, entry],
      ),
    );
  }

  void cancelOfflineTranscription() {
    if (!state.isTranscribing) return;
    _cancelOfflineRequested = true;
    _appendLog('Cancellation requested — stopping after current chunk...');
  }

  Future<String> ensureFontsReady() async {
    if (state.fontsDir != null) return state.fontsDir!;
    final dir = await _fontService.ensureFontsExtracted();
    state = state.copyWith(fontsDir: dir);
    return dir;
  }

  Future<void> refreshDownloadedModels() async {
    try {
      final downloaded = await _localWhisperService.getDownloadedModels();
      state = state.copyWith(downloadedModels: downloaded);
    } catch (_) {
      // Ignore during unit tests without platform path_provider.
    }
  }

  Future<void> downloadOfflineModel(OfflineWhisperModel model) async {
    if (state.downloadingModel != null) return;
    state = state.copyWith(
      downloadingModel: model,
      modelDownloadProgress: 0.0,
    );
    try {
      await _localWhisperService.downloadModel(
        model,
        onProgress: (progress, _, _) {
          state = state.copyWith(modelDownloadProgress: progress);
        },
      );
      await refreshDownloadedModels();
      state = state.copyWith(
        clearDownloadingModel: true,
        modelDownloadProgress: 1.0,
      );
      _emitToast('${model.displayName} is ready for offline use.');
    } catch (e) {
      state = state.copyWith(
        clearDownloadingModel: true,
        modelDownloadProgress: 0.0,
      );
      _emitToast('Model download failed: $e');
    }
  }

  Future<void> deleteOfflineModel(OfflineWhisperModel model) async {
    await _localWhisperService.deleteModel(model);
    await refreshDownloadedModels();
    _emitToast('Deleted ${model.displayName}.');
  }

  Future<void> loadVideo(String path) async {
    await ensureFontsReady();
    VideoMetadata metadata;
    try {
      metadata = await _ffmpegService.probeVideo(path);
    } catch (_) {
      metadata = const VideoMetadata(
        width: 1080,
        height: 1920,
        rotation: 0,
        durationSeconds: 0,
      );
    }

    final defaultMarginV = metadata.isVertical ? 380 : 110;
    state = state.copyWith(
      videoPath: path,
      videoMetadata: metadata,
      blocks: const [],
      style: state.style.copyWith(marginV: defaultMarginV),
      transcriptionStage: TranscriptionStage.idle,
      clearStageError: true,
      clearTranscriptionProgress: true,
      transcriptionElapsedSec: 0,
      clearTranscriptionReport: true,
      isPreview5sResult: false,
      clearExportedVideoPath: true,
      clearExportError: true,
      savedToGallery: false,
      clearActiveBlockIndex: true,
      blocksVersion: state.blocksVersion + 1,
    );
  }

  Future<void> runTranscriptionPipeline() async {
    final videoPath = state.videoPath;
    if (videoPath == null) return;

    final settings = ref.read(settingsProvider);
    if (settings.mode == TranscriptionMode.offline) {
      await _runOfflinePipeline(videoPath, settings);
    } else {
      await _runOnlinePipeline(videoPath, settings);
    }
  }

  /// Transcribes only the first 5 seconds offline so the user can quickly test
  /// how well the selected Whisper model handles their Egyptian dialect/noise.
  Future<void> runOfflineQuickPreview5s() async {
    final videoPath = state.videoPath;
    if (videoPath == null) return;
    final settings = ref.read(settingsProvider);
    await _runOfflinePipeline(
      videoPath,
      settings,
      previewOnlySeconds: 5.0,
    );
  }

  Future<void> _runOfflinePipeline(
    String videoPath,
    AppSettings settings, {
    double? previewOnlySeconds,
  }) async {
    final model = settings.offlineModel;
    final downloaded = await _localWhisperService.isModelDownloaded(model);
    if (!downloaded) {
      _emitToast(
        'Download ${model.displayName} in Settings first to transcribe offline.',
      );
      return;
    }

    _cancelOfflineRequested = false;
    final isPreview = previewOnlySeconds != null;
    final videoDur = state.videoMetadata.durationSeconds;
    final effectiveDuration = isPreview
        ? (videoDur > 0
            ? math.min(previewOnlySeconds, videoDur)
            : previewOnlySeconds)
        : videoDur;
    const chunkSeconds = 20.0;
    final totalChunks = (!isPreview && effectiveDuration > 25.0)
        ? (effectiveDuration / chunkSeconds).ceil()
        : 1;

    _startElapsedTimer();
    state = state.copyWith(
      transcriptionStage: TranscriptionStage.extractingAudio,
      clearStageError: true,
      transcriptionProgress: 0.0,
      isPreview5sResult: isPreview,
      transcriptionReport: TranscriptionReport(
        modeLabel: isPreview
            ? 'Offline 5s Preview (${model.displayName})'
            : 'Offline (${model.displayName})',
        isPreview5s: isPreview,
        stage1Engine: 'Offline Whisper ${model.displayName}',
        stage1Outcome: StageOutcome.running,
        stage2Engine: 'Local Egyptian Normalizer',
        stage2Outcome: StageOutcome.pending,
      ),
    );

    _appendLog(
      isPreview
          ? 'Starting 5s offline preview with ${model.displayName}...'
          : 'Starting offline transcription ($totalChunks chunks) with ${model.displayName}...',
    );

    final overallWatch = Stopwatch()..start();
    final tempDir = await getTemporaryDirectory();
    final allRawTokens = <WordToken>[];

    try {
      for (var chunkIdx = 0; chunkIdx < totalChunks; chunkIdx++) {
        if (_cancelOfflineRequested) {
          _appendLog('Stopped by user before chunk ${chunkIdx + 1}.');
          break;
        }

        final chunkStart = totalChunks == 1 ? 0.0 : chunkIdx * chunkSeconds;
        final double? chunkDur;
        if (isPreview) {
          chunkDur = effectiveDuration;
        } else if (totalChunks == 1) {
          chunkDur = null;
        } else {
          chunkDur = math.min(chunkSeconds, effectiveDuration - chunkStart);
          if (chunkDur <= 0.1) break;
        }

        state = state.copyWith(
          transcriptionStage: TranscriptionStage.extractingAudio,
          transcriptionProgress: (chunkIdx / totalChunks).clamp(0.0, 0.99),
        );

        final chunkEnd = chunkDur == null
            ? effectiveDuration
            : chunkStart + chunkDur;
        _appendLog(
          '[Chunk ${chunkIdx + 1}/$totalChunks] Extracting audio '
          '${_fmtSec(chunkStart)} -> ${_fmtSec(chunkEnd)} (16kHz WAV)...',
        );

        final wavPath =
            '${tempDir.path}/reelssub_c${chunkIdx}_${DateTime.now().millisecondsSinceEpoch}.wav';
        await _ffmpegService.extractAudioToWav(
          videoPath: videoPath,
          outputWavPath: wavPath,
          startSeconds: chunkStart > 0 ? chunkStart : null,
          durationSeconds: chunkDur,
        );

        if (_cancelOfflineRequested) {
          await _safeDeleteFile(wavPath);
          break;
        }

        state = state.copyWith(
          transcriptionStage: TranscriptionStage.transcribingOfflineWhisper,
          transcriptionProgress:
              ((chunkIdx + 0.15) / totalChunks).clamp(0.0, 0.99),
        );
        _appendLog(
          '[Chunk ${chunkIdx + 1}/$totalChunks] Running on-device Whisper (${model.displayName})...',
        );

        final chunkWatch = Stopwatch()..start();
        final chunkTokens = await _localWhisperService.transcribeWav(
          wavPath: wavPath,
          model: model,
          timeOffsetSeconds: chunkStart,
        );
        chunkWatch.stop();
        await _safeDeleteFile(wavPath);

        for (final t in chunkTokens) {
          allRawTokens.add(
            t.copyWith(index: allRawTokens.length),
          );
        }

        final chunkElapsedSec =
            (chunkWatch.elapsedMilliseconds / 1000.0).toStringAsFixed(1);
        final previewSnippet = chunkTokens.take(6).map((e) => e.text).join(' ');
        _appendLog(
          '[Chunk ${chunkIdx + 1}/$totalChunks] Done in ${chunkElapsedSec}s '
          '(${chunkTokens.length} words): "$previewSnippet"',
        );

        state = state.copyWith(
          transcriptionProgress: ((chunkIdx + 1) / totalChunks).clamp(0.0, 1.0),
        );
      }

      if (allRawTokens.isEmpty) {
        throw Exception('No recognizable Arabic speech found offline.');
      }

      state = state.copyWith(
        transcriptionStage: TranscriptionStage.normalizingEgyptian,
      );
      _appendLog(
        'Applying local Egyptian dialect normalizer to ${allRawTokens.length} words...',
      );

      final tokens = EgyptianDialectNormalizer.normalizeTokens(allRawTokens);
      final diffs = TranscriptionReport.computeDiffs(allRawTokens, tokens);
      overallWatch.stop();
      final totalElapsedSec = overallWatch.elapsedMilliseconds / 1000.0;

      final rawJoined = allRawTokens.map((t) => t.text).join(' ');
      final finalJoined = tokens.map((t) => t.text).join(' ');

      _appendLog(
        'Completed in ${totalElapsedSec.toStringAsFixed(1)}s: '
        '${tokens.length} words, ${diffs.length} dialect fixes applied.',
      );

      final grouped = CaptionEditorLogic.autoGroupTokens(
        tokens,
        maxWordsPerBlock: state.style.maxWordsPerBlock,
      );

      state = state.copyWith(
        blocks: grouped,
        transcriptionStage: TranscriptionStage.ready,
        transcriptionProgress: 1.0,
        isPreview5sResult: isPreview,
        transcriptionReport: state.transcriptionReport?.copyWith(
          stage1Outcome: StageOutcome.success,
          stage1DurationSec: totalElapsedSec,
          stage1WordCount: allRawTokens.length,
          stage1RawText: rawJoined,
          stage2Outcome: StageOutcome.success,
          stage2FinalText: finalJoined,
          wordDiffs: diffs,
        ),
        blocksVersion: state.blocksVersion + 1,
        activeBlockIndex: grouped.isNotEmpty ? 0 : null,
      );

      _emitToast(
        isPreview
            ? '5s preview done in ${totalElapsedSec.toStringAsFixed(1)}s '
                '(${tokens.length} words) with ${model.displayName}.'
            : 'Offline transcription done in ${totalElapsedSec.toStringAsFixed(1)}s.',
      );
    } catch (e) {
      overallWatch.stop();
      _appendLog('ERROR: $e');
      state = state.copyWith(
        transcriptionStage: TranscriptionStage.error,
        stageError: e.toString(),
        clearTranscriptionProgress: true,
        transcriptionReport: state.transcriptionReport?.copyWith(
          stage1Outcome: StageOutcome.failed,
          stage1Error: e.toString(),
        ),
      );
      _emitToast('Offline transcription failed: $e');
    } finally {
      _stopElapsedTimer();
    }
  }

  Future<void> _runOnlinePipeline(
    String videoPath,
    AppSettings settings,
  ) async {
    if (!settings.hasGroqKey) {
      _emitToast(
        'Add Groq API Key in Settings, switch to Offline Mode, or use Demo / SRT.',
      );
      return;
    }

    _startElapsedTimer();
    state = state.copyWith(
      transcriptionStage: TranscriptionStage.extractingAudio,
      clearStageError: true,
      clearTranscriptionProgress: true,
      isPreview5sResult: false,
      transcriptionReport: TranscriptionReport(
        modeLabel: 'Online (Groq + Gemini)',
        stage1Engine: 'Groq whisper-large-v3-turbo',
        stage1Outcome: StageOutcome.running,
        stage2Engine: (settings.geminiAutoFixEnabled && settings.hasGeminiKey)
            ? 'Gemini (${settings.geminiModel})'
            : 'Local Egyptian Normalizer',
        stage2Outcome: StageOutcome.pending,
      ),
    );
    _appendLog('Extracting 16kHz mono MP3 audio from video...');

    try {
      final tempDir = await getTemporaryDirectory();
      final mp3Path =
          '${tempDir.path}/reelssub_audio_${DateTime.now().millisecondsSinceEpoch}.mp3';
      await _ffmpegService.extractAudioToMp3(
        videoPath: videoPath,
        outputMp3Path: mp3Path,
      );

      final mp3SizeKb = (await File(mp3Path).length() / 1024).round();
      _appendLog('Extracted MP3 ($mp3SizeKb KB). Sending to Groq Whisper...');

      state = state.copyWith(
        transcriptionStage: TranscriptionStage.transcribingGroq,
      );

      final groqWatch = Stopwatch()..start();
      final rawTokens = await _sttService.transcribeAudio(
        audioPath: mp3Path,
        apiKey: settings.groqApiKey,
      );
      groqWatch.stop();
      final groqSec = groqWatch.elapsedMilliseconds / 1000.0;
      final rawTextJoined = rawTokens.map((t) => t.text).join(' ');

      _appendLog(
        'Groq succeeded in ${groqSec.toStringAsFixed(1)}s: ${rawTokens.length} words.',
      );

      state = state.copyWith(
        transcriptionReport: state.transcriptionReport?.copyWith(
          stage1Outcome: StageOutcome.success,
          stage1DurationSec: groqSec,
          stage1WordCount: rawTokens.length,
          stage1RawText: rawTextJoined,
        ),
      );

      List<WordToken> tokens = rawTokens;
      if (settings.geminiAutoFixEnabled && settings.hasGeminiKey) {
        state = state.copyWith(
          transcriptionStage: TranscriptionStage.polishingGemini,
          transcriptionReport: state.transcriptionReport?.copyWith(
            stage2Outcome: StageOutcome.running,
          ),
        );
        _appendLog(
          'Sending ${rawTokens.length} words'
          '${settings.geminiSendAudio ? ' + MP3 audio' : ''} to Gemini (${settings.geminiModel})...',
        );

        final proofread = await _geminiService.proofread(
          tokens: rawTokens,
          apiKey: settings.geminiApiKey,
          modelId: settings.geminiModel,
          audioMp3Path: settings.geminiSendAudio ? mp3Path : null,
        );
        tokens = proofread.tokens;

        if (proofread.retriedTextOnly) {
          _appendLog(
            'Gemini returned HTTP 429 with audio attached — retried text-only.',
          );
        }

        if (proofread.resolvedModelId != null &&
            proofread.resolvedModelId != settings.geminiModel) {
          await ref
              .read(settingsProvider.notifier)
              .updateGeminiModel(proofread.resolvedModelId!);
          _appendLog(
            'Auto-switched Gemini model to ${proofread.resolvedModelId}.',
          );
          _emitToast(
            'Auto-switched Gemini model to ${proofread.resolvedModelId}.',
          );
        } else if (!proofread.applied && proofread.fallbackReason != null) {
          _appendLog(
            'Gemini fallback (HTTP ${proofread.httpStatusCode ?? '-'}): '
            '${proofread.errorDetail ?? proofread.fallbackReason}',
          );
          _emitToast(proofread.fallbackReason!);
        }

        final diffs = TranscriptionReport.computeDiffs(rawTokens, tokens);
        final finalTextJoined = tokens.map((t) => t.text).join(' ');
        if (proofread.applied) {
          _appendLog(
            'Gemini applied (${proofread.resolvedModelId ?? settings.geminiModel}) '
            'in ${(proofread.durationSeconds ?? 0).toStringAsFixed(1)}s: '
            '${diffs.length} words refined.',
          );
        }

        state = state.copyWith(
          transcriptionReport: state.transcriptionReport?.copyWith(
            stage2Engine:
                'Gemini (${proofread.resolvedModelId ?? settings.geminiModel})',
            stage2Outcome: proofread.applied
                ? StageOutcome.success
                : StageOutcome.fallback,
            stage2HttpCode: proofread.httpStatusCode,
            stage2ErrorDetail: proofread.errorDetail ?? proofread.fallbackReason,
            stage2DurationSec: proofread.durationSeconds,
            stage2FinalText: finalTextJoined,
            wordDiffs: diffs,
          ),
        );
      } else {
        tokens = EgyptianDialectNormalizer.normalizeTokens(rawTokens);
        final diffs = TranscriptionReport.computeDiffs(rawTokens, tokens);
        final finalTextJoined = tokens.map((t) => t.text).join(' ');
        _appendLog(
          'Gemini disabled/no key; local Egyptian normalizer updated ${diffs.length} words.',
        );
        state = state.copyWith(
          transcriptionReport: state.transcriptionReport?.copyWith(
            stage2Outcome: StageOutcome.skipped,
            stage2FinalText: finalTextJoined,
            wordDiffs: diffs,
          ),
        );
      }

      await _safeDeleteFile(mp3Path);

      final grouped = CaptionEditorLogic.autoGroupTokens(
        tokens,
        maxWordsPerBlock: state.style.maxWordsPerBlock,
      );

      state = state.copyWith(
        blocks: grouped,
        transcriptionStage: TranscriptionStage.ready,
        blocksVersion: state.blocksVersion + 1,
        activeBlockIndex: grouped.isNotEmpty ? 0 : null,
      );
    } catch (e) {
      _appendLog('ERROR: $e');
      state = state.copyWith(
        transcriptionStage: TranscriptionStage.error,
        stageError: e.toString(),
        transcriptionReport: state.transcriptionReport?.copyWith(
          stage1Outcome: StageOutcome.failed,
          stage1Error: e.toString(),
        ),
      );
      _emitToast('Transcription failed: $e');
    } finally {
      _stopElapsedTimer();
    }
  }

  static Future<void> _safeDeleteFile(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  static String _fmtSec(double seconds) {
    final safe = seconds < 0 ? 0.0 : seconds;
    final mins = safe ~/ 60;
    final rem = (safe % 60).floor();
    return '${mins.toString().padLeft(2, '0')}:${rem.toString().padLeft(2, '0')}';
  }

  void loadDemoSubtitles() {
    final demoTokens = SttService.loadDemoTokens(
      videoDurationSeconds: state.videoMetadata.durationSeconds,
    );
    final grouped = CaptionEditorLogic.autoGroupTokens(
      demoTokens,
      maxWordsPerBlock: state.style.maxWordsPerBlock,
    );
    state = state.copyWith(
      blocks: grouped,
      transcriptionStage: TranscriptionStage.ready,
      clearStageError: true,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: grouped.isNotEmpty ? 0 : null,
    );
    _emitToast('Loaded Egyptian Arabic demo subtitles.');
  }

  void importSrtContent(String srtContent) {
    final parsed = SttService.parseSrt(srtContent);
    if (parsed.isEmpty) {
      _emitToast('No valid subtitle cues found in SRT file.');
      return;
    }
    final grouped = CaptionEditorLogic.autoGroupTokens(
      parsed,
      maxWordsPerBlock: state.style.maxWordsPerBlock,
    );
    state = state.copyWith(
      blocks: grouped,
      transcriptionStage: TranscriptionStage.ready,
      clearStageError: true,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: grouped.isNotEmpty ? 0 : null,
    );
    _emitToast('Imported ${grouped.length} caption blocks from SRT.');
  }

  Future<void> importSrtBytes(Uint8List bytes) async {
    final content = utf8.decode(bytes, allowMalformed: true);
    importSrtContent(content);
  }

  void updateStyle(SubtitleStyleConfig newStyle) {
    state = state.copyWith(style: newStyle);
  }

  void updateMarginV(int newMarginV) {
    final maxResY = state.videoMetadata.isVertical ? 1920 : 1080;
    final clamped = newMarginV.clamp(30, maxResY - 100);
    state = state.copyWith(style: state.style.copyWith(marginV: clamped));
  }

  void regroupBlocks() {
    final flat = CaptionEditorLogic.flattenBlocksToTokens(state.blocks);
    if (flat.isEmpty) return;
    final regrouped = CaptionEditorLogic.autoGroupTokens(
      flat,
      maxWordsPerBlock: state.style.maxWordsPerBlock,
    );
    state = state.copyWith(
      blocks: regrouped,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: regrouped.isNotEmpty ? 0 : null,
    );
  }

  void setActiveBlock(int? index) {
    if (index == null) {
      state = state.copyWith(clearActiveBlockIndex: true);
      return;
    }
    state = state.copyWith(activeBlockIndex: index);
  }

  void updateBlockText(int blockIndex, String editedText) {
    if (blockIndex < 0 || blockIndex >= state.blocks.length) return;
    final updatedBlock = CaptionEditorLogic.updateBlockFromEditableText(
      state.blocks[blockIndex],
      editedText,
    );
    final updatedBlocks = List<CaptionBlock>.from(state.blocks);
    updatedBlocks[blockIndex] = updatedBlock;
    state = state.copyWith(blocks: updatedBlocks);
  }

  void splitBlock(int blockIndex, int cursorOffset) {
    final updated = CaptionEditorLogic.splitBlockAtCursor(
      state.blocks,
      blockIndex,
      cursorOffset,
    );
    if (identical(updated, state.blocks)) {
      _emitToast('Need at least 2 words in a block to split.');
      return;
    }
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: blockIndex,
    );
  }

  void mergeBlockWithNext(int blockIndex) {
    final updated = CaptionEditorLogic.mergeBlockWithNext(
      state.blocks,
      blockIndex,
    );
    if (identical(updated, state.blocks)) return;
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: blockIndex,
    );
  }

  void toggleBlockHighlight(int blockIndex) {
    final updated = CaptionEditorLogic.toggleBlockHighlight(
      state.blocks,
      blockIndex,
    );
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
    );
  }

  Future<void> exportBurnedVideo({double? fallbackDurationSeconds}) async {
    final videoPath = state.videoPath;
    if (videoPath == null) return;
    if (state.blocks.isEmpty) {
      _emitToast('Add or transcribe subtitles before exporting.');
      return;
    }

    state = state.copyWith(
      isExporting: true,
      exportProgress: 0.0,
      clearExportedVideoPath: true,
      clearExportError: true,
      savedToGallery: false,
    );

    try {
      final fontsDir = await ensureFontsReady();
      final tempDir = await getTemporaryDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final assPath = '${tempDir.path}/reelssub_$stamp.ass';
      final outputPath = '${tempDir.path}/ReelsSub_$stamp.mp4';

      final assContent = AssGenerator.generateAss(
        blocks: state.blocks,
        style: state.style,
        videoWidth: state.videoMetadata.displayWidth,
        videoHeight: state.videoMetadata.displayHeight,
      );
      await File(assPath).writeAsString(assContent, encoding: utf8, flush: true);

      final duration = state.videoMetadata.durationSeconds > 0
          ? state.videoMetadata.durationSeconds
          : (fallbackDurationSeconds ?? 10.0);

      await _ffmpegService.burnSubtitles(
        inputVideoPath: videoPath,
        assFilePath: assPath,
        fontsDir: fontsDir,
        outputVideoPath: outputPath,
        totalDurationSeconds: duration,
        onProgress: (p) {
          state = state.copyWith(exportProgress: p);
        },
      );

      var gallerySaved = false;
      try {
        await Gal.putVideo(outputPath, album: 'ReelsSub');
        gallerySaved = true;
      } catch (e) {
        _emitToast('Exported MP4, but gallery save failed: $e');
      }

      state = state.copyWith(
        isExporting: false,
        exportProgress: 1.0,
        exportedVideoPath: outputPath,
        savedToGallery: gallerySaved,
      );
    } catch (e) {
      state = state.copyWith(
        isExporting: false,
        exportError: e.toString(),
      );
    }
  }

  Future<void> cancelExport() async {
    await _ffmpegService.cancelActiveJob();
    state = state.copyWith(
      isExporting: false,
      exportError: 'Export cancelled.',
    );
  }

  Future<void> shareExportedVideo() async {
    final path = state.exportedVideoPath;
    if (path == null) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(path)],
        text: 'Subtitled with ReelsSub',
      ),
    );
  }

  void _emitToast(String message) {
    state = state.copyWith(
      toastMessage: message,
      toastNonce: state.toastNonce + 1,
    );
  }
}

final editorProvider = NotifierProvider<EditorNotifier, EditorState>(
  EditorNotifier.new,
);
