import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/models/transcription_report.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/services/caption_text_sanitizer.dart';
import 'package:reels_sub/services/settings_service.dart';
import 'package:reels_sub/widgets/brand_kit_manager_sheet.dart';
import 'package:reels_sub/widgets/export_dialog.dart';
import 'package:reels_sub/widgets/filters_tab.dart';
import 'package:reels_sub/widgets/live_caption_overlay.dart';
import 'package:reels_sub/widgets/overlays_tab.dart';
import 'package:reels_sub/widgets/personal_dictionary_sheet.dart';
import 'package:reels_sub/widgets/pipeline_inspector_sheet.dart';
import 'package:reels_sub/widgets/settings_dialog.dart';
import 'package:reels_sub/widgets/smart_review_sheet.dart';
import 'package:reels_sub/widgets/style_tab.dart';
import 'package:reels_sub/widgets/templates_tab.dart';
import 'package:reels_sub/widgets/text_editor_tab.dart';
import 'package:reels_sub/widgets/timeline_tab.dart';
import 'package:video_player/video_player.dart';

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({
    super.key,
    this.autoOpenExport = false,
  });

  final bool autoOpenExport;

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  final ValueNotifier<double> _positionNotifier = ValueNotifier<double>(0.0);
  final ValueNotifier<bool> _isPlayingNotifier = ValueNotifier<bool>(false);

  double _durationSeconds = 0.0;
  double? _playStopAtSeconds;
  bool _isInitialized = false;
  bool _compareOriginalVideo = false;
  String? _loadedVideoPath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initPlayer();
    if (widget.autoOpenExport) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openExportDialog();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState appState) {
    if (appState == AppLifecycleState.inactive ||
        appState == AppLifecycleState.paused ||
        appState == AppLifecycleState.detached) {
      ref.read(editorProvider.notifier).flushAutoSave();
    }
  }

  Future<void> _initPlayer() async {
    final videoPath = ref.read(editorProvider).videoPath;
    if (videoPath == null || videoPath.isEmpty) return;

    _loadedVideoPath = videoPath;
    final prev = _controller;
    if (prev != null) {
      prev.removeListener(_onPlayerTick);
      _controller = null;
      await prev.dispose();
    }

    final file = File(videoPath);
    if (!await file.exists()) {
      if (mounted) {
        setState(() {
          _isInitialized = false;
          _durationSeconds = 0.0;
        });
      }
      return;
    }

    try {
      final controller = VideoPlayerController.file(file);
      _controller = controller;
      await controller.initialize();
      await controller.setLooping(true);
      controller.addListener(_onPlayerTick);

      if (!mounted) {
        controller.removeListener(_onPlayerTick);
        await controller.dispose();
        return;
      }
      setState(() {
        _isInitialized = true;
        _durationSeconds = controller.value.duration.inMilliseconds / 1000.0;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isInitialized = false;
        });
      }
    }
  }

  void _onPlayerTick() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final pos = controller.value.position.inMilliseconds / 1000.0;
    final dur = controller.value.duration.inMilliseconds / 1000.0;
    final playing = controller.value.isPlaying;

    // Scoped updates via ValueNotifier prevent rebuilding the entire editor tree!
    if ((pos - _positionNotifier.value).abs() >= 0.025) {
      _positionNotifier.value = pos;
    }
    if (playing &&
        _playStopAtSeconds != null &&
        pos >= _playStopAtSeconds! - 0.02) {
      _playStopAtSeconds = null;
      controller.pause();
    }
    if (_isPlayingNotifier.value != playing) {
      _isPlayingNotifier.value = playing;
    }
    if ((dur - _durationSeconds).abs() > 0.05) {
      setState(() => _durationSeconds = dur);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeListener(_onPlayerTick);
    _controller?.dispose();
    _positionNotifier.dispose();
    _isPlayingNotifier.dispose();
    super.dispose();
  }

  Future<void> _seekToSeconds(double seconds) async {
    _playStopAtSeconds = null;
    final controller = _controller;
    if (controller == null || !_isInitialized) return;
    final maxDur = _durationSeconds > 0 ? _durationSeconds : 3600.0;
    final clamped = seconds.clamp(0.0, maxDur);
    await controller.seekTo(
      Duration(milliseconds: (clamped * 1000).round()),
    );
    _positionNotifier.value = clamped;
  }

  Future<void> _playSnippetAt(double timestampSeconds) async {
    await _seekToSeconds(timestampSeconds);
    final controller = _controller;
    if (controller != null && _isInitialized && !controller.value.isPlaying) {
      await controller.play();
    }
  }

  Future<void> _playBlockRange(double start, double end) async {
    await _seekToSeconds(start);
    _playStopAtSeconds = end > start ? end : start + 0.5;
    final controller = _controller;
    if (controller != null && _isInitialized && !controller.value.isPlaying) {
      await controller.play();
    }
  }

  void _togglePlayback() {
    _playStopAtSeconds = null;
    final controller = _controller;
    if (controller == null || !_isInitialized) return;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
    _isPlayingNotifier.value = controller.value.isPlaying;
  }

  Future<void> _importSrt() async {
    final picked = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['srt'],
    );
    if (picked == null) return;

    final notifier = ref.read(editorProvider.notifier);
    if (picked.path != null) {
      final text = await File(picked.path!).readAsString();
      notifier.importSrtContent(text);
    } else {
      final bytes = await picked.readAsBytes();
      notifier.importSrtContent(utf8.decode(bytes, allowMalformed: true));
    }
  }

  Future<void> _openExportDialog() async {
    final controller = _controller;
    if (controller != null && controller.value.isPlaying) {
      await controller.pause();
    }
    if (!mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExportDialog(
        fallbackDurationSeconds: _durationSeconds,
        currentPositionSeconds: _positionNotifier.value,
        onOpenReview: () {
          showSmartReviewSheet(
            context,
            onPlaySnippetSeconds: _playSnippetAt,
          );
        },
      ),
    );
  }

  Future<void> _openDoubleTapBlockEditor(int blockIndex) async {
    final state = ref.read(editorProvider);
    if (blockIndex < 0 || blockIndex >= state.blocks.length) return;
    final ctrl =
        TextEditingController(text: state.blocks[blockIndex].editableText);
    final l10n = context.l10n;
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.tabText),
        content: Directionality(
          textDirection: TextDirection.rtl,
          child: TextField(
            controller: ctrl,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.start,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            maxLines: null,
            autofocus: true,
            style: arabicEditorFieldTextStyle.copyWith(
              color: Theme.of(ctx).colorScheme.onSurface,
            ),
            inputFormatters: const [ArabicBidiSanitizingFormatter()],
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (saved != null) {
      ref.read(editorProvider.notifier).updateBlockText(blockIndex, saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    ref.listen<int>(
      editorProvider.select((s) => s.toastNonce),
      (previous, next) {
        final msg = ref.read(editorProvider).toastMessage;
        if (msg != null && msg.isNotEmpty && mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(SnackBar(content: Text(msg)));
        }
      },
    );

    final state = ref.watch(editorProvider);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(editorProvider.notifier);

    if (state.videoPath != null && state.videoPath != _loadedVideoPath) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _initPlayer());
    }

    final isQuick = settings.isQuickMode;
    final colorFilterMatrix = _compareOriginalVideo
        ? const [
            1.0, 0.0, 0.0, 0.0, 0.0,
            0.0, 1.0, 0.0, 0.0, 0.0,
            0.0, 0.0, 1.0, 0.0, 0.0,
            0.0, 0.0, 0.0, 1.0, 0.0,
          ]
        : state.videoFilter.buildFlutterColorMatrix();

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          notifier.flushAutoSave();
        }
      },
      child: DefaultTabController(
        key: ValueKey<bool>(isQuick),
        length: isQuick ? 4 : 6,
        child: Scaffold(
          appBar: AppBar(
            leadingWidth: 42,
            titleSpacing: 0,
            title: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<EditorUiMode>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    segments: [
                      ButtonSegment(
                        value: EditorUiMode.quick,
                        label: Text(l10n.quickMode),
                      ),
                      ButtonSegment(
                        value: EditorUiMode.pro,
                        label: Text(l10n.proMode),
                      ),
                    ],
                    selected: {settings.uiMode},
                    onSelectionChanged: (sel) => ref
                        .read(settingsProvider.notifier)
                        .updateUiMode(sel.first),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: l10n.undo,
                    icon: const Icon(Icons.undo, size: 18),
                    onPressed: state.canUndo ? notifier.undo : null,
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: l10n.redo,
                    icon: const Icon(Icons.redo, size: 18),
                    onPressed: state.canRedo ? notifier.redo : null,
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  textStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: (state.blocks.isEmpty && state.overlays.isEmpty) ||
                        state.isExporting
                    ? null
                    : _openExportDialog,
                icon: const Icon(Icons.movie_creation_outlined, size: 15),
                label: Text(l10n.exportVideo),
              ),
              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                onSelected: (value) {
                  switch (value) {
                    case 'transcribe':
                      notifier.runTranscriptionPipeline();
                      break;
                    case 'review':
                      showSmartReviewSheet(
                        context,
                        onPlaySnippetSeconds: _playSnippetAt,
                      );
                      break;
                    case 'dict':
                      showPersonalDictionarySheet(context);
                      break;
                    case 'brand':
                      showBrandKitManagerSheet(context);
                      break;
                    case 'logs':
                      showPipelineInspectorSheet(context);
                      break;
                    case 'demo':
                      notifier.loadDemoSubtitles();
                      break;
                    case 'srt':
                      _importSrt();
                      break;
                    case 'settings':
                      showDialog<void>(
                        context: context,
                        builder: (_) => const SettingsDialog(),
                      );
                      break;
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'transcribe',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.mic),
                      title: Text(state.blocks.isEmpty
                          ? l10n.generateCaptions
                          : l10n.regenerateCaptions),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'review',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.fact_check_outlined),
                      title: Text(l10n.smartReview),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'dict',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(l10n.personalDictionary),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'brand',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.storefront_outlined),
                      title: Text(l10n.brandKits),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'logs',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.receipt_long),
                      title: Text(l10n.pipelineLogs),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'demo',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.auto_awesome),
                      title: Text(l10n.loadDemo),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'srt',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.upload_file),
                      title: Text(l10n.importSrt),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'settings',
                    child: ListTile(
                      dense: true,
                      leading: const Icon(Icons.settings),
                      title: Text(l10n.settings),
                    ),
                  ),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              // Top 54%: Video Preview + Live Caption & Overlay Engine
              Expanded(
                flex: 54,
                child: Container(
                  color: Colors.black,
                  child: Column(
                    children: [
                      if (state.isTranscribing)
                        InkWell(
                          onTap: () => showPipelineInspectorSheet(context),
                          child: Container(
                            width: double.infinity,
                            color: const Color(0xFF28204A),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  child: Row(
                                    children: [
                                      const SizedBox(
                                        width: 13,
                                        height: 13,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${state.transcriptionStage.label(isArabic: l10n.isArabic)}'
                                          '${state.transcriptionProgress != null ? ' ${(state.transcriptionProgress! * 100).round()}%' : ''}'
                                          ' • ${_fmtElapsedSec(state.transcriptionElapsedSec)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      if (settings.isOffline)
                                        TextButton(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                            ),
                                            minimumSize: const Size(0, 24),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: notifier
                                              .cancelOfflineTranscription,
                                          child: const Text(
                                            'Stop',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: Colors.redAccent,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                LinearProgressIndicator(
                                  value: state.transcriptionProgress,
                                  minHeight: 2.5,
                                  backgroundColor: Colors.white12,
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (state.blocks.isEmpty)
                        Container(
                          width: double.infinity,
                          color: const Color(0xFF191926),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 34),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: notifier.runTranscriptionPipeline,
                                  icon: const Icon(Icons.auto_awesome, size: 16),
                                  label: Text(l10n.generateCaptions),
                                ),
                              ),
                              if (settings.isOffline) ...[
                                const SizedBox(width: 8),
                                FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 34),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: notifier.runOfflineQuickPreview5s,
                                  icon: const Icon(Icons.speed, size: 15),
                                  label: const Text('Test 5s'),
                                ),
                              ],
                            ],
                          ),
                        )
                      else if (settings.isOffline)
                        Container(
                          width: double.infinity,
                          color: const Color(0xFF161622),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              PopupMenuButton<OfflineWhisperModel>(
                                onSelected: (selected) => ref
                                    .read(settingsProvider.notifier)
                                    .updateOfflineModel(selected),
                                itemBuilder: (_) => OfflineWhisperModel.values
                                    .map(
                                      (m) => PopupMenuItem(
                                        value: m,
                                        child: Row(
                                          children: [
                                            Icon(
                                              state.downloadedModels.contains(m)
                                                  ? Icons.check_circle
                                                  : Icons
                                                      .cloud_download_outlined,
                                              size: 16,
                                              color: state.downloadedModels
                                                      .contains(m)
                                                  ? const Color(0xFF00E676)
                                                  : Colors.white54,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(m.displayName),
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                    .toList(),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF232334),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.memory,
                                        size: 13,
                                        color: Color(0xFF00E676),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        settings.offlineModel.displayName,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const Icon(
                                        Icons.arrow_drop_down,
                                        size: 15,
                                        color: Colors.white70,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Spacer(),
                              FilledButton.tonalIcon(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 28),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: notifier.runOfflineQuickPreview5s,
                                icon: const Icon(Icons.speed, size: 14),
                                label: const Text(
                                  'Test 5s',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                              if (state.isPreview5sResult) ...[
                                const SizedBox(width: 6),
                                FilledButton(
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(0, 28),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                    ),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: notifier.runTranscriptionPipeline,
                                  child: const Text(
                                    'Full Video',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Center(
                              child: _isInitialized && _controller != null
                                  ? AspectRatio(
                                      aspectRatio:
                                          _controller!.value.aspectRatio,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          GestureDetector(
                                            onTap: _togglePlayback,
                                            child: ColorFiltered(
                                              colorFilter: ColorFilter.matrix(
                                                colorFilterMatrix,
                                              ),
                                              child: VideoPlayer(_controller!),
                                            ),
                                          ),
                                          ValueListenableBuilder<bool>(
                                            valueListenable: _isPlayingNotifier,
                                            builder: (_, isPlaying, _) {
                                              if (isPlaying) {
                                                return const SizedBox.shrink();
                                              }
                                              return IgnorePointer(
                                                child: Center(
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(
                                                            10),
                                                    decoration: BoxDecoration(
                                                      color: Colors.black
                                                          .withValues(
                                                              alpha: 0.45),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(
                                                      Icons.play_arrow_rounded,
                                                      size: 38,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              );
                                            },
                                          ),
                                          ValueListenableBuilder<double>(
                                            valueListenable: _positionNotifier,
                                            builder: (_, pos, _) {
                                              return LiveCaptionOverlay(
                                                blocks: state.blocks,
                                                style: state.style,
                                                positionSeconds: pos,
                                                videoWidth: state
                                                    .videoMetadata.displayWidth,
                                                videoHeight: state.videoMetadata
                                                    .displayHeight,
                                                overlays: state.overlays,
                                                onMarginVChanged:
                                                    notifier.updateMarginV,
                                                onPositionChanged:
                                                    notifier.updateCaptionPosition,
                                                onFontSizeChanged:
                                                    notifier.updateFontSize,
                                                onDoubleTapBlock:
                                                    _openDoubleTapBlockEditor,
                                                onOverlayMoved:
                                                    notifier.updateOverlayPosition,
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    )
                                  : const CircularProgressIndicator(),
                            ),
                            if (!state.videoFilter.isIdentity)
                              Positioned(
                                top: 8,
                                right: 8,
                                child: GestureDetector(
                                  onTapDown: (_) => setState(
                                    () => _compareOriginalVideo = true,
                                  ),
                                  onTapUp: (_) => setState(
                                    () => _compareOriginalVideo = false,
                                  ),
                                  onTapCancel: () => setState(
                                    () => _compareOriginalVideo = false,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      _compareOriginalVideo
                                          ? 'Original'
                                          : l10n.beforeAfterHold,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      // Scoped Playback Bar
                      Container(
                        color: const Color(0xFF12121A),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            ValueListenableBuilder<bool>(
                              valueListenable: _isPlayingNotifier,
                              builder: (_, playing, _) {
                                return IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    playing ? Icons.pause : Icons.play_arrow,
                                    color: Colors.white,
                                  ),
                                  onPressed: _togglePlayback,
                                );
                              },
                            ),
                            ValueListenableBuilder<double>(
                              valueListenable: _positionNotifier,
                              builder: (_, pos, _) {
                                return Text(
                                  _fmtTime(pos),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white70,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                );
                              },
                            ),
                            Expanded(
                              child: ValueListenableBuilder<double>(
                                valueListenable: _positionNotifier,
                                builder: (_, pos, _) {
                                  final maxD = _durationSeconds > 0
                                      ? _durationSeconds
                                      : 1.0;
                                  return SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 3,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 6,
                                      ),
                                    ),
                                    child: Slider(
                                      min: 0.0,
                                      max: maxD,
                                      value: pos.clamp(0.0, maxD),
                                      onChanged: _seekToSeconds,
                                    ),
                                  );
                                },
                              ),
                            ),
                            Text(
                              _fmtTime(_durationSeconds),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            if (state.pendingReviewCount > 0)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: l10n.smartReview,
                                onPressed: () => showSmartReviewSheet(
                                  context,
                                  onPlaySnippetSeconds: _playSnippetAt,
                                ),
                                icon: Badge(
                                  label: Text('${state.pendingReviewCount}'),
                                  child: const Icon(
                                    Icons.fact_check_outlined,
                                    size: 18,
                                    color: Colors.amberAccent,
                                  ),
                                ),
                              ),
                            if (state.transcriptionReport != null)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: l10n.pipelineLogs,
                                onPressed: () =>
                                    showPipelineInspectorSheet(context),
                                icon: Icon(
                                  Icons.receipt_long,
                                  size: 18,
                                  color: state.transcriptionReport?.stage2Outcome ==
                                          StageOutcome.fallback
                                      ? Colors.amberAccent
                                      : (state.transcriptionReport
                                                  ?.stage1Outcome ==
                                              StageOutcome.failed
                                          ? Colors.redAccent
                                          : const Color(0xFFA78BFA)),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Bottom 46%: Quick Mode (4 tabs) vs Pro Mode (6 tabs)
              Expanded(
                flex: 46,
                child: Column(
                  children: [
                    TabBar(
                      isScrollable: !isQuick,
                      indicatorColor: Theme.of(context).colorScheme.primary,
                      tabs: isQuick
                          ? [
                              Tab(
                                icon: const Icon(Icons.auto_awesome, size: 18),
                                text: l10n.tabTemplates,
                              ),
                              Tab(
                                icon: const Icon(Icons.photo_filter, size: 18),
                                text: l10n.tabFilters,
                              ),
                              Tab(
                                icon: const Icon(Icons.campaign, size: 18),
                                text: l10n.tabHookBrand,
                              ),
                              Tab(
                                icon: const Icon(Icons.fact_check, size: 18),
                                text: l10n.tabTextReview,
                              ),
                            ]
                          : [
                              Tab(
                                icon: const Icon(Icons.dashboard_customize,
                                    size: 17),
                                text: l10n.tabTemplates,
                              ),
                              Tab(
                                icon: const Icon(Icons.palette_outlined,
                                    size: 17),
                                text: l10n.tabStyle,
                              ),
                              Tab(
                                icon: const Icon(Icons.edit_note, size: 19),
                                text: l10n.tabText,
                              ),
                              Tab(
                                icon: const Icon(Icons.view_timeline, size: 17),
                                text: l10n.tabTimeline,
                              ),
                              Tab(
                                icon: const Icon(Icons.layers_outlined,
                                    size: 17),
                                text: l10n.tabOverlays,
                              ),
                              Tab(
                                icon: const Icon(Icons.photo_filter, size: 17),
                                text: l10n.tabFilters,
                              ),
                            ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: isQuick
                            ? [
                                const TemplatesTab(isQuickMode: true),
                                const FiltersTab(
                                  showAdvancedMotionAndColor: false,
                                ),
                                const OverlaysTab(isQuickMode: true),
                                _QuickTextReviewTab(
                                  onSeekToSeconds: _seekToSeconds,
                                  onPlaySnippetSeconds: _playSnippetAt,
                                  onPlayBlockRange: _playBlockRange,
                                ),
                              ]
                            : [
                                const TemplatesTab(isQuickMode: false),
                                const StyleTab(),
                                TextEditorTab(
                                  onSeekToSeconds: _seekToSeconds,
                                  onPlayBlockRange: _playBlockRange,
                                ),
                                TimelineTab(
                                  positionListenable: _positionNotifier,
                                  onSeekToSeconds: _seekToSeconds,
                                  onPlayBlockRange: _playBlockRange,
                                ),
                                const OverlaysTab(isQuickMode: false),
                                const FiltersTab(
                                  showAdvancedMotionAndColor: true,
                                ),
                              ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _fmtTime(double sec) {
    final safe = sec < 0 ? 0.0 : sec;
    final mins = safe ~/ 60;
    final rem = (safe % 60).floor();
    return '${mins.toString().padLeft(2, '0')}:${rem.toString().padLeft(2, '0')}';
  }

  String _fmtElapsedSec(int sec) {
    final mins = sec ~/ 60;
    final rem = sec % 60;
    return '${mins.toString().padLeft(2, '0')}:${rem.toString().padLeft(2, '0')}';
  }
}

class _QuickTextReviewTab extends ConsumerWidget {
  const _QuickTextReviewTab({
    required this.onSeekToSeconds,
    required this.onPlaySnippetSeconds,
    required this.onPlayBlockRange,
  });

  final ValueChanged<double> onSeekToSeconds;
  final ValueChanged<double> onPlaySnippetSeconds;
  final void Function(double start, double end) onPlayBlockRange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pendingCount =
        ref.watch(editorProvider.select((s) => s.pendingReviewCount));

    return Column(
      children: [
        if (pendingCount > 0)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.amberAccent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.amberAccent),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.fact_check_outlined,
                  size: 18,
                  color: Colors.amberAccent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$pendingCount ${l10n.reviewCapturesCount}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                FilledButton.tonal(
                  onPressed: () => showSmartReviewSheet(
                    context,
                    onPlaySnippetSeconds: onPlaySnippetSeconds,
                  ),
                  child: Text(l10n.smartReview),
                ),
              ],
            ),
          ),
        Expanded(
          child: TextEditorTab(
            onSeekToSeconds: onSeekToSeconds,
            onPlayBlockRange: onPlayBlockRange,
          ),
        ),
      ],
    );
  }
}
