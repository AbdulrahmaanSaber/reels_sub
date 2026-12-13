import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:reels_sub/models/brand_kit.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/commercial_template.dart';
import 'package:reels_sub/models/export_config.dart';
import 'package:reels_sub/models/gemini_fallback_models.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/reel_project.dart';
import 'package:reels_sub/models/review_item.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/models/transcription_report.dart';
import 'package:reels_sub/models/video_filter_config.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/providers/dictionary_provider.dart';
import 'package:reels_sub/providers/projects_provider.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/providers/templates_provider.dart';
import 'package:reels_sub/services/ass_generator.dart';
import 'package:reels_sub/services/caption_editor_logic.dart';
import 'package:reels_sub/services/editor_history.dart';
import 'package:reels_sub/services/egyptian_normalizer.dart';
import 'package:reels_sub/services/ffmpeg_service.dart';
import 'package:reels_sub/services/font_asset_service.dart';
import 'package:reels_sub/services/gemini_proofread_service.dart';
import 'package:reels_sub/services/local_whisper_service.dart';
import 'package:reels_sub/services/personal_dictionary_service.dart';
import 'package:reels_sub/services/project_storage_service.dart';
import 'package:reels_sub/services/settings_service.dart';
import 'package:reels_sub/services/smart_review_service.dart';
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
  String label({bool isArabic = false}) {
    switch (this) {
      case TranscriptionStage.idle:
        return isArabic ? 'جاهز لإنشاء الترجمة' : 'Ready to transcribe';
      case TranscriptionStage.extractingAudio:
        return isArabic ? 'جاري تجهيز الصوت...' : 'Extracting audio...';
      case TranscriptionStage.transcribingGroq:
        return isArabic ? 'جاري تفريغ الكلام...' : 'Transcribing speech...';
      case TranscriptionStage.polishingGemini:
        return isArabic
            ? 'جاري تدقيق اللهجة المصرية والأسعار...'
            : 'Polishing Egyptian Arabic...';
      case TranscriptionStage.transcribingOfflineWhisper:
        return isArabic
            ? 'جاري التفريغ محلياً على جهازك...'
            : 'Transcribing offline on device...';
      case TranscriptionStage.normalizingEgyptian:
        return isArabic
            ? 'جاري تنسيق الأرقام والكلام المصري...'
            : 'Polishing Egyptian dialect locally...';
      case TranscriptionStage.ready:
        return isArabic ? 'الترجمة جاهزة' : 'Subtitles ready';
      case TranscriptionStage.error:
        return isArabic ? 'حدث خطأ أثناء التفريغ' : 'Transcription failed';
    }
  }
}

@immutable
class EditorState {
  const EditorState({
    this.projectId,
    this.projectName = 'Untitled Reel',
    this.projectCreatedAtMs = 0,
    this.thumbnailPath,
    this.videoPath,
    this.videoMetadata = const VideoMetadata(
      width: 1080,
      height: 1920,
      rotation: 0,
      durationSeconds: 0,
    ),
    this.fontsDir,
    this.originalAsrTokens = const [],
    this.aiCorrectedTokens = const [],
    this.blocks = const [],
    this.style = const SubtitleStyleConfig(),
    this.videoFilter = const VideoFilterConfig(),
    this.overlays = const [],
    this.brandKitId,
    this.selectedCommercialTemplateId,
    this.exportConfig = const ExportConfig(),
    this.reviewItems = const [],
    this.silenceSuggestions = const [],
    this.isScanningSilences = false,
    this.transcriptionStage = TranscriptionStage.idle,
    this.stageError,
    this.transcriptionProgress,
    this.transcriptionStatusNoteEn,
    this.transcriptionStatusNoteAr,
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
    this.exportCount = 0,
    this.lastSavedAtMs = 0,
    this.activeBlockIndex,
    this.blocksVersion = 0,
    this.downloadedModels = const {},
    this.downloadingModel,
    this.modelDownloadProgress = 0.0,
    this.canUndo = false,
    this.canRedo = false,
  });

  final String? projectId;
  final String projectName;
  final int projectCreatedAtMs;
  final String? thumbnailPath;
  final String? videoPath;
  final VideoMetadata videoMetadata;
  final String? fontsDir;
  final List<WordToken> originalAsrTokens;
  final List<WordToken> aiCorrectedTokens;
  final List<CaptionBlock> blocks;
  final SubtitleStyleConfig style;
  final VideoFilterConfig videoFilter;
  final List<OverlayLayer> overlays;
  final String? brandKitId;
  final String? selectedCommercialTemplateId;
  final ExportConfig exportConfig;
  final List<ReviewItem> reviewItems;
  final List<SilenceSegment> silenceSuggestions;
  final bool isScanningSilences;
  final TranscriptionStage transcriptionStage;
  final String? stageError;
  final double? transcriptionProgress;
  final String? transcriptionStatusNoteEn;
  final String? transcriptionStatusNoteAr;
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
  final int exportCount;
  final int lastSavedAtMs;
  final int? activeBlockIndex;
  final int blocksVersion;
  final Set<OfflineWhisperModel> downloadedModels;
  final OfflineWhisperModel? downloadingModel;
  final double modelDownloadProgress;
  final bool canUndo;
  final bool canRedo;

  bool get isTranscribing =>
      transcriptionStage == TranscriptionStage.extractingAudio ||
      transcriptionStage == TranscriptionStage.transcribingGroq ||
      transcriptionStage == TranscriptionStage.polishingGemini ||
      transcriptionStage == TranscriptionStage.transcribingOfflineWhisper ||
      transcriptionStage == TranscriptionStage.normalizingEgyptian;

  int get unresolvedHighReviewCount => reviewItems
      .where((r) => !r.isResolved && r.severity == ReviewSeverity.high)
      .length;

  int get pendingReviewCount =>
      reviewItems.where((r) => !r.isResolved).length;

  OverlayLayer? get openingHookOverlay {
    for (final o in overlays) {
      if (o.type == OverlayType.openingHook) return o;
    }
    return null;
  }

  OverlayLayer? get contactOverlay {
    for (final o in overlays) {
      if (o.type == OverlayType.contactInfo) return o;
    }
    return null;
  }

  OverlayLayer? get logoOverlay {
    for (final o in overlays) {
      if (o.type == OverlayType.logoWatermark) return o;
    }
    return null;
  }

  EditorSnapshot toSnapshot() => EditorSnapshot(
        blocks: blocks,
        style: style,
        videoFilter: videoFilter,
        overlays: overlays,
        selectedCommercialTemplateId: selectedCommercialTemplateId,
      );

  ReelProject toReelProject({int? nowMs}) {
    final stamp = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    return ReelProject(
      id: projectId ?? 'proj_$stamp',
      name: projectName,
      videoPath: videoPath ?? '',
      thumbnailPath: thumbnailPath,
      videoWidth: videoMetadata.width,
      videoHeight: videoMetadata.height,
      videoRotation: videoMetadata.rotation,
      durationSeconds: videoMetadata.durationSeconds,
      originalAsrTokens: originalAsrTokens,
      aiCorrectedTokens: aiCorrectedTokens,
      blocks: blocks,
      style: style,
      videoFilter: videoFilter,
      overlays: overlays,
      brandKitId: brandKitId,
      selectedCommercialTemplateId: selectedCommercialTemplateId,
      exportConfig: exportConfig,
      lastExportedPath: exportedVideoPath,
      exportCount: exportCount,
      createdAtMs: projectCreatedAtMs > 0 ? projectCreatedAtMs : stamp,
      updatedAtMs: stamp,
    );
  }

  EditorState copyWith({
    String? projectId,
    String? projectName,
    int? projectCreatedAtMs,
    String? thumbnailPath,
    bool clearThumbnailPath = false,
    String? videoPath,
    VideoMetadata? videoMetadata,
    String? fontsDir,
    List<WordToken>? originalAsrTokens,
    List<WordToken>? aiCorrectedTokens,
    List<CaptionBlock>? blocks,
    SubtitleStyleConfig? style,
    VideoFilterConfig? videoFilter,
    List<OverlayLayer>? overlays,
    String? brandKitId,
    bool clearBrandKitId = false,
    String? selectedCommercialTemplateId,
    bool clearCommercialTemplateId = false,
    ExportConfig? exportConfig,
    List<ReviewItem>? reviewItems,
    List<SilenceSegment>? silenceSuggestions,
    bool? isScanningSilences,
    TranscriptionStage? transcriptionStage,
    String? stageError,
    bool clearStageError = false,
    double? transcriptionProgress,
    bool clearTranscriptionProgress = false,
    String? transcriptionStatusNoteEn,
    String? transcriptionStatusNoteAr,
    bool clearTranscriptionStatusNote = false,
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
    int? exportCount,
    int? lastSavedAtMs,
    int? activeBlockIndex,
    bool clearActiveBlockIndex = false,
    int? blocksVersion,
    Set<OfflineWhisperModel>? downloadedModels,
    OfflineWhisperModel? downloadingModel,
    bool clearDownloadingModel = false,
    double? modelDownloadProgress,
    bool? canUndo,
    bool? canRedo,
  }) {
    return EditorState(
      projectId: projectId ?? this.projectId,
      projectName: projectName ?? this.projectName,
      projectCreatedAtMs: projectCreatedAtMs ?? this.projectCreatedAtMs,
      thumbnailPath:
          clearThumbnailPath ? null : (thumbnailPath ?? this.thumbnailPath),
      videoPath: videoPath ?? this.videoPath,
      videoMetadata: videoMetadata ?? this.videoMetadata,
      fontsDir: fontsDir ?? this.fontsDir,
      originalAsrTokens: originalAsrTokens ?? this.originalAsrTokens,
      aiCorrectedTokens: aiCorrectedTokens ?? this.aiCorrectedTokens,
      blocks: blocks ?? this.blocks,
      style: style ?? this.style,
      videoFilter: videoFilter ?? this.videoFilter,
      overlays: overlays ?? this.overlays,
      brandKitId: clearBrandKitId ? null : (brandKitId ?? this.brandKitId),
      selectedCommercialTemplateId: clearCommercialTemplateId
          ? null
          : (selectedCommercialTemplateId ?? this.selectedCommercialTemplateId),
      exportConfig: exportConfig ?? this.exportConfig,
      reviewItems: reviewItems ?? this.reviewItems,
      silenceSuggestions: silenceSuggestions ?? this.silenceSuggestions,
      isScanningSilences: isScanningSilences ?? this.isScanningSilences,
      transcriptionStage: transcriptionStage ?? this.transcriptionStage,
      stageError: clearStageError ? null : (stageError ?? this.stageError),
      transcriptionProgress: clearTranscriptionProgress
          ? null
          : (transcriptionProgress ?? this.transcriptionProgress),
      transcriptionStatusNoteEn: clearTranscriptionStatusNote
          ? null
          : (transcriptionStatusNoteEn ?? this.transcriptionStatusNoteEn),
      transcriptionStatusNoteAr: clearTranscriptionStatusNote
          ? null
          : (transcriptionStatusNoteAr ?? this.transcriptionStatusNoteAr),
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
      exportCount: exportCount ?? this.exportCount,
      lastSavedAtMs: lastSavedAtMs ?? this.lastSavedAtMs,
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
      canUndo: canUndo ?? this.canUndo,
      canRedo: canRedo ?? this.canRedo,
    );
  }
}

class EditorNotifier extends Notifier<EditorState> {
  final FontAssetService _fontService = FontAssetService();
  final FFmpegService _ffmpegService = FFmpegService();
  final SttService _sttService = SttService();
  final GeminiProofreadService _geminiService = GeminiProofreadService();
  final LocalWhisperService _localWhisperService = LocalWhisperService();
  ProjectStorageService get _projectStorage => ref.read(projectStorageProvider);
  final EditorHistory _history = EditorHistory();

  Timer? _elapsedTimer;
  Timer? _autoSaveTimer;
  bool _cancelOfflineRequested = false;
  GeminiCancellationToken? _geminiCancellationToken;
  int? _lastTextUndoBlockIndex;
  DateTime? _lastTextUndoAt;

  @override
  EditorState build() {
    final storage = _projectStorage;
    ref.onDispose(() {
      _elapsedTimer?.cancel();
      final hadPendingSave = _autoSaveTimer?.isActive ?? false;
      _autoSaveTimer?.cancel();
      if (hadPendingSave) {
        try {
          if (state.projectId != null && state.videoPath != null) {
            final snapshot = state.toReelProject(
              nowMs: DateTime.now().millisecondsSinceEpoch,
            );
            unawaited(storage.saveProject(snapshot).catchError((_) {}));
          }
        } catch (_) {}
      }
    });
    if (ref.read(enableBackgroundInitProvider)) {
      Future.microtask(() async {
        await refreshDownloadedModels();
        await storage.cleanupStaleTempFiles();
      });
    }
    return const EditorState();
  }

  Future<String> ensureFontsReady() async {
    if (state.fontsDir != null) return state.fontsDir!;
    try {
      final dir = await _fontService.ensureFontsExtracted();
      state = state.copyWith(fontsDir: dir);
      return dir;
    } catch (_) {
      return '';
    }
  }

  Future<void> refreshDownloadedModels() async {
    try {
      final downloaded = await _localWhisperService.getDownloadedModels();
      state = state.copyWith(downloadedModels: downloaded);
    } catch (_) {}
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

  void _scheduleAutoSave() {
    if (state.projectId == null || state.videoPath == null) return;
    _autoSaveTimer?.cancel();
    _autoSaveTimer = Timer(const Duration(milliseconds: 800), () {
      flushAutoSave();
    });
  }

  Future<void> flushAutoSave() async {
    _autoSaveTimer?.cancel();
    if (state.projectId == null || state.videoPath == null) return;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final project = state.toReelProject(nowMs: now);
      await ref.read(projectsProvider.notifier).saveAndRefresh(project);
      state = state.copyWith(lastSavedAtMs: now);
    } catch (_) {}
  }

  void _recordUndoSnapshot() {
    _history.pushUndo(state.toSnapshot());
    state = state.copyWith(
      canUndo: _history.canUndo,
      canRedo: _history.canRedo,
    );
  }

  void undo() {
    final prev = _history.undo(state.toSnapshot());
    if (prev == null) return;
    state = state.copyWith(
      blocks: prev.blocks,
      style: prev.style,
      videoFilter: prev.videoFilter,
      overlays: prev.overlays,
      selectedCommercialTemplateId: prev.selectedCommercialTemplateId,
      clearCommercialTemplateId: prev.selectedCommercialTemplateId == null,
      blocksVersion: state.blocksVersion + 1,
      canUndo: _history.canUndo,
      canRedo: _history.canRedo,
    );
    _scheduleAutoSave();
  }

  void redo() {
    final next = _history.redo(state.toSnapshot());
    if (next == null) return;
    state = state.copyWith(
      blocks: next.blocks,
      style: next.style,
      videoFilter: next.videoFilter,
      overlays: next.overlays,
      selectedCommercialTemplateId: next.selectedCommercialTemplateId,
      clearCommercialTemplateId: next.selectedCommercialTemplateId == null,
      blocksVersion: state.blocksVersion + 1,
      canUndo: _history.canUndo,
      canRedo: _history.canRedo,
    );
    _scheduleAutoSave();
  }

  /// Creates a new saved draft project for [path], applying last-used preset
  /// or default Brand Kit cleanly.
  Future<void> loadVideo(
    String path, {
    BrandKit? defaultBrandKit,
  }) async {
    await flushAutoSave();
    await ensureFontsReady();
    _history.clear();
    final now = DateTime.now().millisecondsSinceEpoch;
    final projectId = 'proj_$now';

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

    String? thumbPath;
    try {
      final tDir = await _projectStorage.thumbsDir();
      thumbPath = await _ffmpegService.extractThumbnail(
        videoPath: path,
        outputJpgPath: '${tDir.path}/$projectId.jpg',
        atSeconds: metadata.durationSeconds > 1.5 ? 0.8 : 0.2,
      );
    } catch (_) {}

    final fileName = path.split(Platform.pathSeparator).last;
    final baseName = fileName.contains('.')
        ? fileName.substring(0, fileName.lastIndexOf('.'))
        : fileName;

    final settings = ref.read(settingsProvider);
    final defaultMarginV = metadata.isVertical ? 380 : 110;
    var initialStyle = SubtitleStyleConfig(marginV: defaultMarginV);
    var initialFilter = const VideoFilterConfig();
    final initialOverlays = <OverlayLayer>[];
    String? activeCommId = settings.lastCommercialTemplateId;
    String? activeBrandId;

    if (defaultBrandKit != null) {
      activeBrandId = defaultBrandKit.id;
      activeCommId = defaultBrandKit.defaultCommercialTemplateId;
      final commTpl = CommercialTemplate.fromId(activeCommId);
      if (commTpl != null) {
        initialStyle = commTpl.applyToStyle(initialStyle);
        initialFilter = commTpl.videoFilter;
      } else {
        final preset = SubtitleStylePreset.fromId(defaultBrandKit.defaultPresetId);
        if (preset != null) {
          initialStyle = initialStyle.applyPreset(preset);
        }
        initialFilter = defaultBrandKit.defaultFilter;
      }
      initialStyle = initialStyle.copyWith(
        font: defaultBrandKit.font,
        highlightColorArgb: defaultBrandKit.highlightColorArgb,
        marginV: defaultBrandKit.defaultMarginV,
      );
      if (defaultBrandKit.logoPath != null &&
          defaultBrandKit.logoPath!.isNotEmpty) {
        initialOverlays.add(
          OverlayLayer.logoWatermark(
            imagePath: defaultBrandKit.logoPath!,
            posX: defaultBrandKit.watermarkPosX,
            posY: defaultBrandKit.watermarkPosY,
            scale: defaultBrandKit.watermarkScale,
            opacity: defaultBrandKit.watermarkOpacity,
          ),
        );
      }
      if (defaultBrandKit.formattedContactLine.isNotEmpty) {
        initialOverlays.add(
          OverlayLayer.contactInfo(text: defaultBrandKit.formattedContactLine),
        );
      }
    } else if (activeCommId != null) {
      final commTpl = CommercialTemplate.fromId(activeCommId);
      if (commTpl != null) {
        initialStyle = commTpl.applyToStyle(initialStyle);
        initialFilter = commTpl.videoFilter;
        if (!metadata.isVertical) {
          initialStyle = initialStyle.copyWith(marginV: 110);
        }
      }
    } else if (settings.lastCaptionPresetId != null) {
      final preset = SubtitleStylePreset.fromId(settings.lastCaptionPresetId);
      if (preset != null) {
        initialStyle = initialStyle.applyPreset(preset);
      }
    }

    state = state.copyWith(
      projectId: projectId,
      projectName: baseName.isEmpty ? 'ReelsSub Project' : baseName,
      projectCreatedAtMs: now,
      thumbnailPath: thumbPath,
      clearThumbnailPath: thumbPath == null,
      videoPath: path,
      videoMetadata: metadata,
      originalAsrTokens: const [],
      aiCorrectedTokens: const [],
      blocks: const [],
      style: initialStyle,
      videoFilter: initialFilter,
      overlays: initialOverlays,
      brandKitId: activeBrandId,
      clearBrandKitId: activeBrandId == null,
      selectedCommercialTemplateId: activeCommId,
      clearCommercialTemplateId: activeCommId == null,
      reviewItems: const [],
      silenceSuggestions: const [],
      transcriptionStage: TranscriptionStage.idle,
      clearStageError: true,
      clearTranscriptionProgress: true,
      transcriptionElapsedSec: 0,
      clearTranscriptionReport: true,
      isPreview5sResult: false,
      clearExportedVideoPath: true,
      clearExportError: true,
      savedToGallery: false,
      exportCount: 0,
      clearActiveBlockIndex: true,
      blocksVersion: state.blocksVersion + 1,
      canUndo: false,
      canRedo: false,
    );

    await flushAutoSave();
  }

  /// Opens a saved [ReelProject] without requiring retranscription.
  Future<void> openProject(ReelProject project) async {
    await flushAutoSave();
    _history.clear();

    final dictEntries = ref.read(dictionaryProvider).entries;
    final review = SmartReviewService.buildReviewQueue(
      originalAsrTokens: project.originalAsrTokens,
      aiCorrectedTokens: project.aiCorrectedTokens,
      blocks: project.blocks,
      dictionaryEntries: dictEntries,
      activeBrandKitId: project.brandKitId,
    );

    state = state.copyWith(
      projectId: project.id,
      projectName: project.name,
      projectCreatedAtMs: project.createdAtMs,
      thumbnailPath: project.thumbnailPath,
      clearThumbnailPath: project.thumbnailPath == null,
      videoPath: project.videoPath,
      videoMetadata: project.videoMetadata,
      originalAsrTokens: project.originalAsrTokens,
      aiCorrectedTokens: project.aiCorrectedTokens,
      blocks: project.blocks,
      style: project.style,
      videoFilter: project.videoFilter,
      overlays: project.overlays,
      brandKitId: project.brandKitId,
      clearBrandKitId: project.brandKitId == null,
      selectedCommercialTemplateId: project.selectedCommercialTemplateId,
      clearCommercialTemplateId: project.selectedCommercialTemplateId == null,
      exportConfig: project.exportConfig,
      reviewItems: review,
      silenceSuggestions: const [],
      transcriptionStage: project.blocks.isNotEmpty
          ? TranscriptionStage.ready
          : TranscriptionStage.idle,
      clearStageError: true,
      clearTranscriptionProgress: true,
      exportedVideoPath: project.lastExportedPath,
      clearExportedVideoPath: project.lastExportedPath == null,
      clearExportError: true,
      exportCount: project.exportCount,
      lastSavedAtMs: project.updatedAtMs,
      activeBlockIndex: project.blocks.isNotEmpty ? 0 : null,
      blocksVersion: state.blocksVersion + 1,
      canUndo: false,
      canRedo: false,
    );
  }

  Future<void> relinkVideo(String newVideoPath) async {
    VideoMetadata metadata;
    try {
      metadata = await _ffmpegService.probeVideo(newVideoPath);
    } catch (_) {
      metadata = state.videoMetadata;
    }
    state = state.copyWith(
      videoPath: newVideoPath,
      videoMetadata: metadata,
    );
    await flushAutoSave();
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

  void cancelTranscription() {
    if (!state.isTranscribing) return;
    _cancelOfflineRequested = true;
    _geminiCancellationToken?.cancel();
    _appendLog('Cancellation requested by user.');
  }

  void cancelOfflineTranscription() => cancelTranscription();

  Future<void> runTranscriptionPipeline() async {
    final videoPath = state.videoPath;
    if (videoPath == null || !await File(videoPath).exists()) {
      _emitToast('Source video file is missing.');
      return;
    }

    final settings = ref.read(settingsProvider);
    if (settings.isOffline) {
      await _runOfflinePipeline(videoPath, settings);
    } else {
      await _runOnlinePipeline(videoPath, settings);
    }
  }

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
        stage2Engine: 'Egyptian Normalizer + Personal Dictionary',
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

        final chunkEnd =
            chunkDur == null ? effectiveDuration : chunkStart + chunkDur;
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
          numeralStyle: state.style.numeralStyle,
        );
        chunkWatch.stop();
        await _safeDeleteFile(wavPath);

        for (final t in chunkTokens) {
          allRawTokens.add(t.copyWith(index: allRawTokens.length));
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

      final normalizedTokens = EgyptianDialectNormalizer.normalizeTokens(
        allRawTokens,
        numeralStyle: state.style.numeralStyle,
      );
      final spokenFormatted =
          EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
        normalizedTokens,
        numeralStyle: state.style.numeralStyle,
      );

      final dictEntries = ref.read(dictionaryProvider).entries;
      final finalTokens = PersonalDictionaryService.applyCorrections(
        spokenFormatted,
        dictEntries,
        activeBrandKitId: state.brandKitId,
      );

      final diffs = TranscriptionReport.computeDiffs(allRawTokens, finalTokens);
      overallWatch.stop();
      final totalElapsedSec = overallWatch.elapsedMilliseconds / 1000.0;

      _recordUndoSnapshot();

      final grouped = CaptionEditorLogic.autoGroupTokens(
        finalTokens,
        maxWordsPerBlock: state.style.maxWordsPerBlock,
        groupingMode: state.style.groupingMode,
      );

      final review = SmartReviewService.buildReviewQueue(
        originalAsrTokens: allRawTokens,
        aiCorrectedTokens: finalTokens,
        blocks: grouped,
        dictionaryEntries: dictEntries,
        activeBrandKitId: state.brandKitId,
      );

      state = state.copyWith(
        originalAsrTokens: allRawTokens,
        aiCorrectedTokens: finalTokens,
        blocks: grouped,
        reviewItems: review,
        transcriptionStage: TranscriptionStage.ready,
        transcriptionProgress: 1.0,
        isPreview5sResult: isPreview,
        transcriptionReport: state.transcriptionReport?.copyWith(
          stage1Outcome: StageOutcome.success,
          stage1DurationSec: totalElapsedSec,
          stage1WordCount: allRawTokens.length,
          stage1RawText: allRawTokens.map((t) => t.text).join(' '),
          stage2Outcome: StageOutcome.success,
          stage2FinalText: finalTokens.map((t) => t.text).join(' '),
          wordDiffs: diffs,
        ),
        blocksVersion: state.blocksVersion + 1,
        activeBlockIndex: grouped.isNotEmpty ? 0 : null,
      );

      _appendLog(
        'Completed in ${totalElapsedSec.toStringAsFixed(1)}s: '
        '${finalTokens.length} words, ${diffs.length} dialect fixes applied.',
      );

      _emitToast(
        isPreview
            ? '5s preview done in ${totalElapsedSec.toStringAsFixed(1)}s '
                '(${finalTokens.length} words) with ${model.displayName}.'
            : 'Offline transcription done in ${totalElapsedSec.toStringAsFixed(1)}s.',
      );
      await flushAutoSave();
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
        'Add Groq API Key in Advanced Settings, or switch to Offline Mode.',
      );
      return;
    }

    final useAudio =
        settings.processingPreset == ProcessingPreset.highestAccuracy &&
            settings.geminiSendAudio;

    final dictEntries = ref.read(dictionaryProvider).entries;
    final vocabHints = PersonalDictionaryService.buildVocabularyHints(
      dictEntries,
      activeBrandKitId: state.brandKitId,
    );

    _startElapsedTimer();
    state = state.copyWith(
      transcriptionStage: TranscriptionStage.extractingAudio,
      clearStageError: true,
      clearTranscriptionProgress: true,
      clearTranscriptionStatusNote: true,
      isPreview5sResult: false,
      transcriptionReport: TranscriptionReport(
        modeLabel: useAudio ? 'Online (Highest Accuracy)' : 'Online (Fast)',
        stage1Engine: 'Groq whisper-large-v3-turbo',
        stage1Outcome: StageOutcome.running,
        stage2Engine: (settings.geminiAutoFixEnabled && settings.hasGeminiKey)
            ? 'Gemini (${settings.geminiModel})'
            : 'Egyptian Normalizer',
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
        vocabularyHints: vocabHints,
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

      List<WordToken> aiTokens = rawTokens;
      if (settings.geminiAutoFixEnabled && settings.hasGeminiKey) {
        final cancelToken = GeminiCancellationToken();
        _geminiCancellationToken = cancelToken;
        state = state.copyWith(
          transcriptionStage: TranscriptionStage.polishingGemini,
          transcriptionStatusNoteEn: 'Proofreading captions with Gemini...',
          transcriptionStatusNoteAr: 'جاري تصحيح الترجمة باستخدام Gemini...',
          transcriptionReport: state.transcriptionReport?.copyWith(
            stage2Outcome: StageOutcome.running,
          ),
        );
        _appendLog(
          'Sending ${rawTokens.length} words'
          '${useAudio ? ' + MP3 audio' : ''} to Gemini (${settings.geminiModel})'
          '${settings.geminiAutoFallbackEnabled ? ' with auto-fallback' : ''}...',
        );

        final proofread = await _geminiService.proofread(
          tokens: rawTokens,
          apiKey: settings.geminiApiKey,
          modelId: settings.geminiModel,
          audioMp3Path: useAudio ? mp3Path : null,
          vocabularyHints: vocabHints,
          autoFallbackEnabled: settings.geminiAutoFallbackEnabled,
          fallbackModels: settings.geminiFallbackModels,
          cancellationToken: cancelToken,
          onProgress: (progress) {
            state = state.copyWith(
              transcriptionStatusNoteEn: progress.messageEn,
              transcriptionStatusNoteAr: progress.messageAr,
            );
          },
          onAttemptCompleted: (attempt) {
            _appendLog(attempt.toLogLine());
            final currentReport = state.transcriptionReport;
            if (currentReport != null) {
              state = state.copyWith(
                transcriptionReport: currentReport.copyWith(
                  geminiAttempts: [
                    ...currentReport.geminiAttempts,
                    attempt,
                  ],
                ),
              );
            }
          },
        );
        _geminiCancellationToken = null;
        aiTokens = proofread.tokens;

        if (proofread.retriedTextOnly) {
          _appendLog(
            'Gemini adapted from inline audio to text-only tokens.',
          );
        }

        if (proofread.applied && proofread.usedFallbackModel) {
          _appendLog(
            'Fallback model ${proofread.resolvedModelId} succeeded '
            '(preferred ${settings.geminiModel} preserved).',
          );
          _emitToast(
            'تم الحصول على نتيجة تصحيح ناجحة (${proofread.resolvedModelId}).',
          );
        } else if (!proofread.applied && proofread.fallbackReason != null) {
          _appendLog(
            'Gemini fallback (HTTP ${proofread.httpStatusCode ?? '-'}): '
            '${proofread.errorDetail ?? proofread.fallbackReason}',
          );
          _emitToast(proofread.fallbackReason!);
        }

        final diffs = TranscriptionReport.computeDiffs(rawTokens, aiTokens);
        if (proofread.applied) {
          _appendLog(
            'Gemini applied (${proofread.resolvedModelId ?? settings.geminiModel}) '
            'in ${(proofread.durationSeconds ?? 0).toStringAsFixed(1)}s: '
            '${diffs.length} words refined.',
          );
        }

        state = state.copyWith(
          clearTranscriptionStatusNote: true,
          transcriptionReport: state.transcriptionReport?.copyWith(
            stage2Engine:
                'Gemini (${proofread.resolvedModelId ?? settings.geminiModel})',
            stage2Outcome: proofread.applied
                ? StageOutcome.success
                : StageOutcome.fallback,
            stage2HttpCode: proofread.httpStatusCode,
            stage2ErrorDetail: proofread.errorDetail ?? proofread.fallbackReason,
            stage2DurationSec: proofread.durationSeconds,
            stage2FinalText: aiTokens.map((t) => t.text).join(' '),
            geminiAttempts: proofread.attempts,
            wordDiffs: diffs,
          ),
        );
      } else {
        aiTokens = EgyptianDialectNormalizer.normalizeTokens(
          rawTokens,
          numeralStyle: state.style.numeralStyle,
        );
        final diffs = TranscriptionReport.computeDiffs(rawTokens, aiTokens);
        state = state.copyWith(
          transcriptionReport: state.transcriptionReport?.copyWith(
            stage2Outcome: StageOutcome.skipped,
            stage2FinalText: aiTokens.map((t) => t.text).join(' '),
            wordDiffs: diffs,
          ),
        );
      }

      await _safeDeleteFile(mp3Path);

      final spokenFormatted =
          EgyptianDialectNormalizer.formatSpokenEgyptianNumbers(
        aiTokens,
        numeralStyle: state.style.numeralStyle,
      );
      final finalTokens = PersonalDictionaryService.applyCorrections(
        spokenFormatted,
        dictEntries,
        activeBrandKitId: state.brandKitId,
      );

      _recordUndoSnapshot();

      final grouped = CaptionEditorLogic.autoGroupTokens(
        finalTokens,
        maxWordsPerBlock: state.style.maxWordsPerBlock,
        groupingMode: state.style.groupingMode,
      );

      final review = SmartReviewService.buildReviewQueue(
        originalAsrTokens: rawTokens,
        aiCorrectedTokens: aiTokens,
        blocks: grouped,
        dictionaryEntries: dictEntries,
        activeBrandKitId: state.brandKitId,
      );

      state = state.copyWith(
        originalAsrTokens: rawTokens,
        aiCorrectedTokens: aiTokens,
        blocks: grouped,
        reviewItems: review,
        transcriptionStage: TranscriptionStage.ready,
        blocksVersion: state.blocksVersion + 1,
        activeBlockIndex: grouped.isNotEmpty ? 0 : null,
      );
      await flushAutoSave();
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

  // --- Smart Review Operations ---

  void _rebuildReviewQueue() {
    final dictEntries = ref.read(dictionaryProvider).entries;
    final fresh = SmartReviewService.buildReviewQueue(
      originalAsrTokens: state.originalAsrTokens,
      aiCorrectedTokens: state.aiCorrectedTokens,
      blocks: state.blocks,
      dictionaryEntries: dictEntries,
      activeBrandKitId: state.brandKitId,
    );
    // Preserve status for already resolved IDs.
    final priorStatus = <String, ReviewStatus>{
      for (final item in state.reviewItems) item.id: item.status,
    };
    final merged = fresh
        .map((r) => priorStatus.containsKey(r.id)
            ? r.copyWith(status: priorStatus[r.id])
            : r)
        .toList(growable: false);
    state = state.copyWith(reviewItems: merged);
  }

  void acceptReviewItem(ReviewItem item) {
    _replaceSingleWord(item.blockIndex, item.wordIndex, item.suggestedText);
    state = state.copyWith(
      reviewItems: state.reviewItems
          .map((r) => r.id == item.id
              ? r.copyWith(status: ReviewStatus.accepted)
              : r)
          .toList(growable: false),
    );
    _scheduleAutoSave();
  }

  void rejectReviewItem(ReviewItem item) {
    _replaceSingleWord(item.blockIndex, item.wordIndex, item.originalText);
    state = state.copyWith(
      reviewItems: state.reviewItems
          .map((r) => r.id == item.id
              ? r.copyWith(status: ReviewStatus.rejected)
              : r)
          .toList(growable: false),
    );
    _scheduleAutoSave();
  }

  void resolveReviewWithText(ReviewItem item, String editedText) {
    final trimmed = editedText.trim();
    if (trimmed.isEmpty) return;
    _replaceSingleWord(item.blockIndex, item.wordIndex, trimmed);
    state = state.copyWith(
      reviewItems: state.reviewItems
          .map((r) => r.id == item.id
              ? r.copyWith(suggestedText: trimmed, status: ReviewStatus.edited)
              : r)
          .toList(growable: false),
    );
    _scheduleAutoSave();
  }

  Future<void> saveReviewCorrectionToDictionary(
    ReviewItem item,
    String correctWord,
  ) async {
    await ref.read(dictionaryProvider.notifier).addPair(
          wrongText: item.originalText,
          correctText: correctWord,
          brandKitId: state.brandKitId,
        );
    resolveReviewWithText(item, correctWord);
    _emitToast('Saved "${item.originalText} → $correctWord" to Dictionary.');
  }

  void _replaceSingleWord(int blockIndex, int wordIndex, String newText) {
    if (blockIndex < 0 || blockIndex >= state.blocks.length) return;
    _recordUndoSnapshot();
    final block = state.blocks[blockIndex];
    final updatedWords = block.words
        .map((w) => w.index == wordIndex ? w.copyWith(text: newText) : w)
        .toList(growable: false);
    final updatedBlocks = List<CaptionBlock>.from(state.blocks);
    updatedBlocks[blockIndex] = block.copyWith(words: updatedWords);
    state = state.copyWith(
      blocks: updatedBlocks,
      blocksVersion: state.blocksVersion + 1,
    );
  }

  // --- Demo & SRT Import ---

  void loadDemoSubtitles() {
    _recordUndoSnapshot();
    final demoTokens = SttService.loadDemoTokens(
      videoDurationSeconds: state.videoMetadata.durationSeconds,
    );
    final grouped = CaptionEditorLogic.autoGroupTokens(
      demoTokens,
      maxWordsPerBlock: state.style.maxWordsPerBlock,
      groupingMode: state.style.groupingMode,
    );
    state = state.copyWith(
      originalAsrTokens: demoTokens,
      aiCorrectedTokens: demoTokens,
      blocks: grouped,
      reviewItems: const [],
      transcriptionStage: TranscriptionStage.ready,
      clearStageError: true,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: grouped.isNotEmpty ? 0 : null,
    );
    _emitToast('Loaded Egyptian Arabic demo subtitles.');
    _scheduleAutoSave();
  }

  void importSrtContent(String srtContent) {
    final parsed = SttService.parseSrt(srtContent);
    if (parsed.isEmpty) {
      _emitToast('No valid subtitle cues found in SRT file.');
      return;
    }
    _recordUndoSnapshot();
    final grouped = CaptionEditorLogic.autoGroupTokens(
      parsed,
      maxWordsPerBlock: state.style.maxWordsPerBlock,
      groupingMode: state.style.groupingMode,
    );
    state = state.copyWith(
      originalAsrTokens: parsed,
      aiCorrectedTokens: parsed,
      blocks: grouped,
      reviewItems: const [],
      transcriptionStage: TranscriptionStage.ready,
      clearStageError: true,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: grouped.isNotEmpty ? 0 : null,
    );
    _emitToast('Imported ${grouped.length} caption blocks from SRT.');
    _scheduleAutoSave();
  }

  Future<void> importSrtBytes(Uint8List bytes) async {
    final content = utf8.decode(bytes, allowMalformed: true);
    importSrtContent(content);
  }

  // --- Styling, Templates, Filters, Overlays, Brand Kits ---

  void updateStyle(SubtitleStyleConfig newStyle, {bool recordHistory = true}) {
    if (recordHistory) _recordUndoSnapshot();
    state = state.copyWith(style: newStyle);
    _scheduleAutoSave();
  }

  void applyCaptionPreset(SubtitleStylePreset preset) {
    _recordUndoSnapshot();
    final nextStyle = state.style.applyPreset(preset, updateMaxWords: true);
    state = state.copyWith(style: nextStyle);
    regroupBlocks(recordHistory: false);
    ref.read(templatesProvider.notifier).recordRecent(preset.id);
    ref
        .read(settingsProvider.notifier)
        .saveSettings(lastCaptionPresetId: preset.id);
    _scheduleAutoSave();
  }

  void applyCommercialTemplate(CommercialTemplate template) {
    _recordUndoSnapshot();
    var nextStyle = template.applyToStyle(state.style);
    if (!state.videoMetadata.isVertical) {
      nextStyle = nextStyle.copyWith(marginV: 110);
    }

    final nextOverlays = List<OverlayLayer>.from(state.overlays);
    if (template.enableOpeningHookSuggestion &&
        state.openingHookOverlay == null) {
      nextOverlays.add(
        OverlayLayer.openingHook(
          text: OverlayLayer.hookSuggestionsAr.first,
          durationSeconds: 5.0,
        ),
      );
    }

    state = state.copyWith(
      style: nextStyle,
      videoFilter: template.videoFilter,
      selectedCommercialTemplateId: template.id,
      overlays: nextOverlays,
    );
    regroupBlocks(recordHistory: false);
    ref.read(templatesProvider.notifier).recordRecent(template.captionPreset.id);
    ref.read(settingsProvider.notifier).saveSettings(
          lastCommercialTemplateId: template.id,
          lastCaptionPresetId: template.captionPreset.id,
        );
    _scheduleAutoSave();
  }

  void applyBrandKit(BrandKit kit) {
    _recordUndoSnapshot();
    final comm = CommercialTemplate.fromId(kit.defaultCommercialTemplateId);
    var nextStyle = comm != null
        ? comm.applyToStyle(state.style)
        : state.style;
    final preset = SubtitleStylePreset.fromId(kit.defaultPresetId);
    if (preset != null) {
      nextStyle = nextStyle.applyPreset(preset);
    }
    nextStyle = nextStyle.copyWith(
      font: kit.font,
      highlightColorArgb: kit.highlightColorArgb,
      marginV: state.videoMetadata.isVertical ? kit.defaultMarginV : 110,
    );

    final nextOverlays = state.overlays
        .where((o) =>
            o.type != OverlayType.logoWatermark &&
            o.type != OverlayType.contactInfo)
        .toList();

    if (kit.logoPath != null && kit.logoPath!.isNotEmpty) {
      nextOverlays.add(
        OverlayLayer.logoWatermark(
          imagePath: kit.logoPath!,
          posX: kit.watermarkPosX,
          posY: kit.watermarkPosY,
          scale: kit.watermarkScale,
          opacity: kit.watermarkOpacity,
        ),
      );
    }
    if (kit.formattedContactLine.isNotEmpty) {
      nextOverlays.add(
        OverlayLayer.contactInfo(text: kit.formattedContactLine),
      );
    }

    state = state.copyWith(
      brandKitId: kit.id,
      selectedCommercialTemplateId: kit.defaultCommercialTemplateId,
      style: nextStyle,
      videoFilter: kit.defaultFilter,
      overlays: nextOverlays,
      exportConfig: state.exportConfig.copyWith(
        resolution: kit.defaultResolution,
      ),
    );
    _emitToast('Applied Brand Kit: ${kit.name}');
    _scheduleAutoSave();
  }

  void updateVideoFilter(VideoFilterConfig filter, {bool recordHistory = true}) {
    if (recordHistory) _recordUndoSnapshot();
    state = state.copyWith(videoFilter: filter);
    _scheduleAutoSave();
  }

  void updateExportConfig(ExportConfig config) {
    state = state.copyWith(exportConfig: config);
    _scheduleAutoSave();
  }

  void setOpeningHook({
    required String text,
    double? durationSeconds,
    SubtitleFont? font,
    int? textColorArgb,
    int? outlineColorArgb,
    int? backgroundColorArgb,
    bool clearBackground = false,
  }) {
    _recordUndoSnapshot();
    final trimmed = text.trim();
    final existing = state.openingHookOverlay;
    final list = state.overlays
        .where((o) => o.type != OverlayType.openingHook)
        .toList();

    if (trimmed.isNotEmpty) {
      if (existing != null) {
        list.add(
          existing.copyWith(
            text: trimmed,
            endSeconds: durationSeconds,
            clearEndSeconds: durationSeconds == null,
            font: font,
            textColorArgb: textColorArgb,
            outlineColorArgb: outlineColorArgb,
            backgroundColorArgb: backgroundColorArgb,
            clearBackground: clearBackground,
            isVisible: true,
          ),
        );
      } else {
        list.add(
          OverlayLayer.openingHook(
            text: trimmed,
            durationSeconds: durationSeconds ?? 5.0,
            entireVideo: durationSeconds == null,
            font: font ?? state.style.font,
            textColorArgb: textColorArgb ?? 0xFFFFFFFF,
            outlineColorArgb: outlineColorArgb ?? 0xFF000000,
            backgroundColorArgb: backgroundColorArgb,
          ),
        );
      }
    }
    state = state.copyWith(overlays: list);
    _scheduleAutoSave();
  }

  void togglePromoBadge(String badgeText) {
    _recordUndoSnapshot();
    final id = 'badge_${badgeText.hashCode}';
    final exists = state.overlays.any((o) => o.id == id);
    final list = List<OverlayLayer>.from(state.overlays);
    if (exists) {
      list.removeWhere((o) => o.id == id);
    } else {
      list.add(OverlayLayer.promoBadge(id: id, text: badgeText));
    }
    state = state.copyWith(overlays: list);
    _scheduleAutoSave();
  }

  void setContactOverlay(String text) {
    _recordUndoSnapshot();
    final trimmed = text.trim();
    final existing = state.contactOverlay;
    final list = state.overlays
        .where((o) => o.type != OverlayType.contactInfo)
        .toList();
    if (trimmed.isNotEmpty) {
      list.add(
        existing != null
            ? existing.copyWith(text: trimmed, isVisible: true)
            : OverlayLayer.contactInfo(text: trimmed),
      );
    }
    state = state.copyWith(overlays: list);
    _scheduleAutoSave();
  }

  void setLogoWatermark({
    String? imagePath,
    double? opacity,
    double? scale,
    bool remove = false,
  }) {
    _recordUndoSnapshot();
    final existing = state.logoOverlay;
    final list = state.overlays
        .where((o) => o.type != OverlayType.logoWatermark)
        .toList();
    if (!remove) {
      final path = imagePath ?? existing?.imagePath;
      if (path != null && path.isNotEmpty) {
        list.add(
          existing != null
              ? existing.copyWith(
                  imagePath: path,
                  opacity: opacity ?? existing.opacity,
                  scale: scale ?? existing.scale,
                  isVisible: true,
                )
              : OverlayLayer.logoWatermark(
                  imagePath: path,
                  opacity: opacity ?? 0.9,
                  scale: scale ?? 0.18,
                ),
        );
      }
    }
    state = state.copyWith(overlays: list);
    _scheduleAutoSave();
  }

  void updateOverlayPosition(String overlayId, double posX, double posY) {
    final list = state.overlays
        .map((o) => o.id == overlayId ? o.copyWith(posX: posX, posY: posY) : o)
        .toList(growable: false);
    state = state.copyWith(overlays: list);
    _scheduleAutoSave();
  }

  void updateMarginV(int newMarginV) {
    final maxResY = state.videoMetadata.isVertical ? 1920 : 1080;
    final clamped = newMarginV.clamp(30, maxResY - 100);
    state = state.copyWith(style: state.style.copyWith(marginV: clamped));
    _scheduleAutoSave();
  }

  void updateCaptionPosition(double posXPercent, int newMarginV) {
    final maxResY = state.videoMetadata.isVertical ? 1920 : 1080;
    final clampedY = newMarginV.clamp(30, maxResY - 100);
    final clampedX = posXPercent.clamp(0.15, 0.85);
    state = state.copyWith(
      style: state.style.copyWith(posXPercent: clampedX, marginV: clampedY),
    );
    _scheduleAutoSave();
  }

  void updateFontSize(double size) {
    state = state.copyWith(
      style: state.style.copyWith(fontSize: size.clamp(36.0, 120.0)),
    );
    _scheduleAutoSave();
  }

  void resetCaptionPosition() {
    _recordUndoSnapshot();
    final defaultY = state.videoMetadata.isVertical ? 380 : 110;
    state = state.copyWith(
      style: state.style.copyWith(posXPercent: 0.5, marginV: defaultY),
    );
    _scheduleAutoSave();
  }

  void regroupBlocks({bool recordHistory = true}) {
    final flat = CaptionEditorLogic.flattenBlocksToTokens(state.blocks);
    if (flat.isEmpty) return;
    if (recordHistory) _recordUndoSnapshot();
    final regrouped = CaptionEditorLogic.autoGroupTokens(
      flat,
      maxWordsPerBlock: state.style.maxWordsPerBlock,
      groupingMode: state.style.groupingMode,
    );
    state = state.copyWith(
      blocks: regrouped,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: regrouped.isNotEmpty ? 0 : null,
    );
    _rebuildReviewQueue();
    _scheduleAutoSave();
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
    final now = DateTime.now();
    final shouldRecordSnapshot = _lastTextUndoBlockIndex != blockIndex ||
        _lastTextUndoAt == null ||
        now.difference(_lastTextUndoAt!).inMilliseconds > 800;
    if (shouldRecordSnapshot) {
      _recordUndoSnapshot();
      _lastTextUndoBlockIndex = blockIndex;
    }
    _lastTextUndoAt = now;
    final updatedBlock = CaptionEditorLogic.updateBlockFromEditableText(
      state.blocks[blockIndex],
      editedText,
    );
    final updatedBlocks = List<CaptionBlock>.from(state.blocks);
    updatedBlocks[blockIndex] = updatedBlock;
    state = state.copyWith(blocks: updatedBlocks);
    _scheduleAutoSave();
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
    _recordUndoSnapshot();
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: blockIndex,
    );
    _scheduleAutoSave();
  }

  void mergeBlockWithNext(int blockIndex) {
    final updated = CaptionEditorLogic.mergeBlockWithNext(
      state.blocks,
      blockIndex,
    );
    if (identical(updated, state.blocks)) return;
    _recordUndoSnapshot();
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
      activeBlockIndex: blockIndex,
    );
    _scheduleAutoSave();
  }

  void toggleBlockHighlight(int blockIndex) {
    _recordUndoSnapshot();
    final updated = CaptionEditorLogic.toggleBlockHighlight(
      state.blocks,
      blockIndex,
    );
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
    );
    _scheduleAutoSave();
  }

  void toggleWordHighlight(int blockIndex, int wordIndex) {
    _recordUndoSnapshot();
    final updated = CaptionEditorLogic.toggleWordHighlight(
      state.blocks,
      blockIndex,
      wordIndex,
    );
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
    );
    _scheduleAutoSave();
  }

  void shiftAllTimings(double deltaSeconds) {
    if (state.blocks.isEmpty) return;
    _recordUndoSnapshot();
    final shifted = CaptionEditorLogic.shiftAllTimings(
      state.blocks,
      deltaSeconds,
      videoDurationSeconds: state.videoMetadata.durationSeconds,
    );
    state = state.copyWith(
      blocks: shifted,
      blocksVersion: state.blocksVersion + 1,
    );
    _scheduleAutoSave();
  }

  void updateBlockTiming(int blockIndex, double newStart, double newEnd) {
    _recordUndoSnapshot();
    final updated = CaptionEditorLogic.updateBlockTiming(
      state.blocks,
      blockIndex,
      newStart,
      newEnd,
      videoDurationSeconds: state.videoMetadata.durationSeconds,
    );
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
    );
    _scheduleAutoSave();
  }

  void beginTimingAdjustment() {
    _recordUndoSnapshot();
  }

  void previewBlockTiming(int blockIndex, double newStart, double newEnd) {
    final updated = CaptionEditorLogic.updateBlockTiming(
      state.blocks,
      blockIndex,
      newStart,
      newEnd,
      videoDurationSeconds: state.videoMetadata.durationSeconds,
    );
    state = state.copyWith(blocks: updated);
  }

  void commitTimingAdjustment() {
    _scheduleAutoSave();
  }

  void resetBlockTiming(int blockIndex) {
    _recordUndoSnapshot();
    final updated = CaptionEditorLogic.resetBlockTiming(
      state.blocks,
      blockIndex,
      videoDurationSeconds: state.videoMetadata.durationSeconds,
    );
    state = state.copyWith(
      blocks: updated,
      blocksVersion: state.blocksVersion + 1,
    );
    _scheduleAutoSave();
  }

  Future<void> scanSilences() async {
    final videoPath = state.videoPath;
    if (videoPath == null || state.isScanningSilences) return;
    state = state.copyWith(isScanningSilences: true);
    try {
      final silences = await _ffmpegService.detectSilences(videoPath: videoPath);
      state = state.copyWith(
        silenceSuggestions: silences,
        isScanningSilences: false,
      );
      _emitToast(
        silences.isEmpty
            ? 'No long silent pauses detected.'
            : 'Found ${silences.length} pause segments.',
      );
    } catch (_) {
      state = state.copyWith(isScanningSilences: false);
    }
  }

  // --- Export (MP4, 5s Preview MP4, .SRT, .ASS) ---

  Future<void> exportBurnedVideo({
    double? fallbackDurationSeconds,
    bool preview5sOnly = false,
    double previewStartSeconds = 0.0,
  }) async {
    final videoPath = state.videoPath;
    if (videoPath == null) return;
    if (state.blocks.isEmpty && state.overlays.isEmpty) {
      _emitToast('Add or transcribe subtitles before exporting.');
      return;
    }

    await flushAutoSave();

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
      final docsDir = await getApplicationDocumentsDirectory();
      final stamp = DateTime.now().millisecondsSinceEpoch;

      final duration = state.videoMetadata.durationSeconds > 0
          ? state.videoMetadata.durationSeconds
          : (fallbackDurationSeconds ?? 10.0);

      final format = preview5sOnly
          ? ExportFormat.burnedMp4
          : state.exportConfig.format;
      final safeRawName = state.projectName
          .replaceAll(RegExp(r'[/\\:*?"<>|\s]+'), '_')
          .replaceAll(RegExp(r'^_+|_+$'), '');
      final safeBaseName = safeRawName.isEmpty ? 'ReelsSub' : safeRawName;

      if (format == ExportFormat.srtOnly) {
        final srtContent = AssGenerator.generateSrt(
          state.blocks,
          numeralStyle: state.style.numeralStyle,
        );
        final srtOut = '${docsDir.path}/${safeBaseName}_$stamp.srt';
        await File(srtOut).writeAsString(srtContent, encoding: utf8, flush: true);
        state = state.copyWith(
          isExporting: false,
          exportProgress: 1.0,
          exportedVideoPath: srtOut,
          savedToGallery: false,
        );
        return;
      }

      final assContent = AssGenerator.generateAss(
        blocks: state.blocks,
        style: state.style,
        videoWidth: state.videoMetadata.displayWidth,
        videoHeight: state.videoMetadata.displayHeight,
        overlays: state.overlays,
        videoDurationSeconds: duration,
      );

      if (format == ExportFormat.assOnly) {
        final assOut = '${docsDir.path}/${safeBaseName}_$stamp.ass';
        await File(assOut).writeAsString(assContent, encoding: utf8, flush: true);
        state = state.copyWith(
          isExporting: false,
          exportProgress: 1.0,
          exportedVideoPath: assOut,
          savedToGallery: false,
        );
        return;
      }

      final assPath = '${tempDir.path}/reelssub_$stamp.ass';
      final outputPath = '${tempDir.path}/ReelsSub_$stamp.mp4';
      await File(assPath).writeAsString(assContent, encoding: utf8, flush: true);

      final logoOverlays = state.overlays
          .where((o) => o.isVisible && o.type == OverlayType.logoWatermark)
          .toList(growable: false);

      try {
        await _ffmpegService.burnSubtitles(
          inputVideoPath: videoPath,
          assFilePath: assPath,
          fontsDir: fontsDir,
          outputVideoPath: outputPath,
          totalDurationSeconds: duration,
          videoFilter: state.videoFilter,
          logoOverlays: logoOverlays,
          exportConfig: state.exportConfig,
          metadata: state.videoMetadata,
          previewStartSeconds: preview5sOnly ? previewStartSeconds : null,
          previewDurationSeconds: preview5sOnly ? 5.0 : null,
          onProgress: (p) {
            state = state.copyWith(exportProgress: p);
          },
        );
      } finally {
        await _safeDeleteFile(assPath);
      }

      var gallerySaved = false;
      if (!preview5sOnly) {
        try {
          await Gal.putVideo(outputPath, album: 'ReelsSub');
          gallerySaved = true;
        } catch (e) {
          _emitToast('Exported MP4, but gallery save failed: $e');
        }
      }

      state = state.copyWith(
        isExporting: false,
        exportProgress: 1.0,
        exportedVideoPath: outputPath,
        savedToGallery: gallerySaved,
        exportCount: preview5sOnly ? state.exportCount : state.exportCount + 1,
      );
      if (!preview5sOnly) {
        await flushAutoSave();
      }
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
}

final editorProvider = NotifierProvider<EditorNotifier, EditorState>(
  EditorNotifier.new,
);
