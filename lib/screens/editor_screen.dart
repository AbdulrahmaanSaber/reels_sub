import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/widgets/export_dialog.dart';
import 'package:reels_sub/widgets/live_caption_overlay.dart';
import 'package:reels_sub/widgets/settings_dialog.dart';
import 'package:reels_sub/widgets/style_tab.dart';
import 'package:reels_sub/widgets/templates_tab.dart';
import 'package:reels_sub/widgets/text_editor_tab.dart';
import 'package:video_player/video_player.dart';

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({super.key});

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  VideoPlayerController? _controller;
  double _positionSeconds = 0.0;
  double _durationSeconds = 0.0;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  Future<void> _initPlayer() async {
    final videoPath = ref.read(editorProvider).videoPath;
    if (videoPath == null) return;

    final controller = VideoPlayerController.file(File(videoPath));
    _controller = controller;
    await controller.initialize();
    await controller.setLooping(true);
    controller.addListener(_onPlayerTick);

    if (!mounted) return;
    setState(() {
      _isInitialized = true;
      _durationSeconds =
          controller.value.duration.inMilliseconds / 1000.0;
    });
  }

  void _onPlayerTick() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final pos = controller.value.position.inMilliseconds / 1000.0;
    final dur = controller.value.duration.inMilliseconds / 1000.0;
    if ((pos - _positionSeconds).abs() >= 0.02 || dur != _durationSeconds) {
      setState(() {
        _positionSeconds = pos;
        _durationSeconds = dur;
      });
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onPlayerTick);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _seekToSeconds(double seconds) async {
    final controller = _controller;
    if (controller == null || !_isInitialized) return;
    final clamped = seconds.clamp(0.0, _durationSeconds);
    await controller.seekTo(
      Duration(milliseconds: (clamped * 1000).round()),
    );
    if (mounted) {
      setState(() => _positionSeconds = clamped);
    }
  }

  void _togglePlayback() {
    final controller = _controller;
    if (controller == null || !_isInitialized) return;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
    setState(() {});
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

  Future<void> _startExport() async {
    final controller = _controller;
    if (controller != null && controller.value.isPlaying) {
      await controller.pause();
    }
    if (!mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ExportDialog(),
    );

    await ref.read(editorProvider.notifier).exportBurnedVideo(
          fallbackDurationSeconds: _durationSeconds,
        );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      editorProvider.select((s) => s.toastNonce),
      (previous, next) {
        final msg = ref.read(editorProvider).toastMessage;
        if (msg != null && msg.isNotEmpty && mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(msg),
                behavior: SnackBarBehavior.floating,
              ),
            );
        }
      },
    );

    final state = ref.watch(editorProvider);
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(editorProvider.notifier);

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          leadingWidth: 44,
          titleSpacing: 0,
          title: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => const SettingsDialog(),
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: settings.isOffline
                      ? const Color(0xFF00E676).withValues(alpha: 0.15)
                      : const Color(0xFF7C5CFF).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: settings.isOffline
                        ? const Color(0xFF00E676)
                        : const Color(0xFF7C5CFF),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      settings.isOffline ? Icons.offline_bolt : Icons.cloud_done,
                      size: 13,
                      color: settings.isOffline
                          ? const Color(0xFF00E676)
                          : const Color(0xFFA78BFA),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      settings.isOffline ? 'Offline' : 'Online',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed:
                  state.isTranscribing ? null : notifier.runTranscriptionPipeline,
              icon: state.isTranscribing
                  ? const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.mic, size: 15),
              label: Text(state.blocks.isEmpty ? 'Transcribe' : 'Re-STT'),
            ),
            const SizedBox(width: 6),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 34),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onPressed: state.blocks.isEmpty || state.isExporting
                  ? null
                  : _startExport,
              icon: const Icon(Icons.movie_creation_outlined, size: 15),
              label: const Text('Export'),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              onSelected: (value) {
                switch (value) {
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
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'demo',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.auto_awesome),
                    title: Text('Load Egyptian Demo'),
                  ),
                ),
                PopupMenuItem(
                  value: 'srt',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.upload_file),
                    title: Text('Import .SRT'),
                  ),
                ),
                PopupMenuItem(
                  value: 'settings',
                  child: ListTile(
                    dense: true,
                    leading: Icon(Icons.settings),
                    title: Text('API Settings'),
                  ),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            // Top 55%: Video player + Live draggable caption overlay + controls
            Expanded(
              flex: 55,
              child: Container(
                color: Colors.black,
                child: Column(
                  children: [
                    if (state.isTranscribing)
                      Container(
                        width: double.infinity,
                        color: const Color(0xFF28204A),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                state.transcriptionStage.label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Expanded(
                      child: Center(
                        child: _isInitialized && _controller != null
                            ? AspectRatio(
                                aspectRatio: _controller!.value.aspectRatio,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    GestureDetector(
                                      onTap: _togglePlayback,
                                      child: VideoPlayer(_controller!),
                                    ),
                                    if (!_controller!.value.isPlaying)
                                      IgnorePointer(
                                        child: Center(
                                          child: Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: Colors.black
                                                  .withValues(alpha: 0.45),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.play_arrow_rounded,
                                              size: 40,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    LiveCaptionOverlay(
                                      blocks: state.blocks,
                                      style: state.style,
                                      positionSeconds: _positionSeconds,
                                      videoWidth:
                                          state.videoMetadata.displayWidth,
                                      videoHeight:
                                          state.videoMetadata.displayHeight,
                                      onMarginVChanged: notifier.updateMarginV,
                                    ),
                                  ],
                                ),
                              )
                            : const CircularProgressIndicator(),
                      ),
                    ),
                    // Playback bar
                    Container(
                      color: const Color(0xFF12121A),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              (_controller?.value.isPlaying ?? false)
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                            onPressed: _togglePlayback,
                          ),
                          Text(
                            _fmtTime(_positionSeconds),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.white70,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          Expanded(
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                trackHeight: 3,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 6,
                                ),
                              ),
                              child: Slider(
                                min: 0.0,
                                max: _durationSeconds > 0
                                    ? _durationSeconds
                                    : 1.0,
                                value: _positionSeconds.clamp(
                                  0.0,
                                  _durationSeconds > 0
                                      ? _durationSeconds
                                      : 1.0,
                                ),
                                onChanged: _seekToSeconds,
                              ),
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
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Bottom 45%: Tabbed Controls
            Expanded(
              flex: 45,
              child: Container(
                color: const Color(0xFF12121A),
                child: Column(
                  children: [
                    const TabBar(
                      indicatorColor: Color(0xFF7C5CFF),
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white54,
                      tabs: [
                        Tab(
                          icon: Icon(Icons.dashboard_customize, size: 18),
                          text: 'Templates',
                        ),
                        Tab(
                          icon: Icon(Icons.palette_outlined, size: 18),
                          text: 'Style',
                        ),
                        Tab(
                          icon: Icon(Icons.edit_note, size: 20),
                          text: 'Text',
                        ),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          const TemplatesTab(),
                          const StyleTab(),
                          TextEditorTab(
                            onSeekToSeconds: _seekToSeconds,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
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
}
