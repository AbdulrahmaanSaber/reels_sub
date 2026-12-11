import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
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

  @override
  EditorState build() {
    Future.microtask(() async {
      await ensureFontsReady();
      await refreshDownloadedModels();
    });
    return const EditorState();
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

  Future<void> _runOfflinePipeline(
    String videoPath,
    AppSettings settings,
  ) async {
    final model = settings.offlineModel;
    final downloaded = await _localWhisperService.isModelDownloaded(model);
    if (!downloaded) {
      _emitToast(
        'Download ${model.displayName} in Settings first to transcribe offline.',
      );
      return;
    }

    try {
      state = state.copyWith(
        transcriptionStage: TranscriptionStage.extractingAudio,
        clearStageError: true,
      );

      final tempDir = await getTemporaryDirectory();
      final wavPath =
          '${tempDir.path}/reelssub_audio_${DateTime.now().millisecondsSinceEpoch}.wav';
      await _ffmpegService.extractAudioToWav(
        videoPath: videoPath,
        outputWavPath: wavPath,
      );

      state = state.copyWith(
        transcriptionStage: TranscriptionStage.transcribingOfflineWhisper,
      );

      final rawTokens = await _localWhisperService.transcribeWav(
        wavPath: wavPath,
        model: model,
      );

      state = state.copyWith(
        transcriptionStage: TranscriptionStage.normalizingEgyptian,
      );

      final tokens = EgyptianDialectNormalizer.normalizeTokens(rawTokens);
      if (tokens.isEmpty) {
        throw Exception('No recognizable Arabic speech found offline.');
      }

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
      state = state.copyWith(
        transcriptionStage: TranscriptionStage.error,
        stageError: e.toString(),
      );
      _emitToast('Offline transcription failed: $e');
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

    try {
      state = state.copyWith(
        transcriptionStage: TranscriptionStage.extractingAudio,
        clearStageError: true,
      );

      final tempDir = await getTemporaryDirectory();
      final mp3Path =
          '${tempDir.path}/reelssub_audio_${DateTime.now().millisecondsSinceEpoch}.mp3';
      await _ffmpegService.extractAudioToMp3(
        videoPath: videoPath,
        outputMp3Path: mp3Path,
      );

      state = state.copyWith(
        transcriptionStage: TranscriptionStage.transcribingGroq,
      );

      List<WordToken> tokens = await _sttService.transcribeAudio(
        audioPath: mp3Path,
        apiKey: settings.groqApiKey,
      );

      if (settings.geminiAutoFixEnabled && settings.hasGeminiKey) {
        state = state.copyWith(
          transcriptionStage: TranscriptionStage.polishingGemini,
        );
        final proofread = await _geminiService.proofread(
          tokens: tokens,
          apiKey: settings.geminiApiKey,
          modelId: settings.geminiModel,
          audioMp3Path: settings.geminiSendAudio ? mp3Path : null,
        );
        tokens = proofread.tokens;
        if (proofread.resolvedModelId != null &&
            proofread.resolvedModelId != settings.geminiModel) {
          await ref
              .read(settingsProvider.notifier)
              .updateGeminiModel(proofread.resolvedModelId!);
          _emitToast(
            'Auto-switched Gemini model to ${proofread.resolvedModelId}.',
          );
        } else if (!proofread.applied && proofread.fallbackReason != null) {
          _emitToast(proofread.fallbackReason!);
        }
      } else {
        tokens = EgyptianDialectNormalizer.normalizeTokens(tokens);
      }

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
      state = state.copyWith(
        transcriptionStage: TranscriptionStage.error,
        stageError: e.toString(),
      );
      _emitToast('Transcription failed: $e');
    }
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
