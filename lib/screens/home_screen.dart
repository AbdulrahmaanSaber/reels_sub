import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/screens/editor_screen.dart';
import 'package:reels_sub/widgets/settings_dialog.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  bool _isPicking = false;

  Future<void> _pickVideo() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);
    try {
      final picked = await FilePicker.pickFile(type: FileType.video);
      if (picked == null) return;

      String? resolvedPath = picked.path;
      if (resolvedPath == null) {
        final bytes = await picked.readAsBytes();
        final tempDir = await getTemporaryDirectory();
        final tempFile = File('${tempDir.path}/${picked.name}');
        await tempFile.writeAsBytes(bytes, flush: true);
        resolvedPath = tempFile.path;
      }

      await ref.read(editorProvider.notifier).loadVideo(resolvedPath);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const EditorScreen(),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open video: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isPicking = false);
      }
    }
  }

  void _openSettings() {
    showDialog<void>(
      context: context,
      builder: (_) => const SettingsDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final downloaded =
        ref.watch(editorProvider.select((s) => s.downloadedModels));
    final offlineReady = downloaded.contains(settings.offlineModel);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'ReelsSub',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Engine & Model Settings',
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1F1C36), Color(0xFF161622)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: const Color(0xFF7C5CFF).withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Icon(
                        Icons.subtitles,
                        size: 38,
                        color: Color(0xFFFFD600),
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Egyptian Arabic Reels Subtitles',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Switch freely between Online (Groq + Gemini) and 100% Offline On-Device Whisper with local FFmpeg burn-in.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Colors.white60),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        if (settings.isOffline)
                          _StatusPill(
                            label: offlineReady
                                ? 'Offline: ${settings.offlineModel.displayName} Ready'
                                : 'Offline: Download ${settings.offlineModel.displayName}',
                            ok: offlineReady,
                          )
                        else ...[
                          _StatusPill(
                            label: settings.hasGroqKey
                                ? 'Online: Groq Ready'
                                : 'Online: Groq Key Missing',
                            ok: settings.hasGroqKey,
                          ),
                          _StatusPill(
                            label: settings.hasGeminiKey &&
                                    settings.geminiAutoFixEnabled
                                ? 'Gemini (${settings.geminiModel})'
                                : 'Gemini Optional',
                            ok: settings.hasGeminiKey &&
                                settings.geminiAutoFixEnabled,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                height: 58,
                child: FilledButton.icon(
                  onPressed: _isPicking ? null : _pickVideo,
                  icon: _isPicking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        )
                      : const Icon(Icons.video_library_rounded, size: 26),
                  label: Text(
                    _isPicking ? 'Opening Video...' : 'Pick Video',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _openSettings,
                icon: const Icon(Icons.tune, size: 18),
                label: Text(
                  settings.isOffline
                      ? 'Manage Offline Whisper Models / Switch Mode'
                      : 'Configure Online APIs or Switch to Offline Mode',
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.ok});

  final String label;
  final bool ok;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: ok
            ? const Color(0xFF00E676).withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: ok ? const Color(0xFF00E676) : Colors.white24,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.circle_outlined,
            size: 14,
            color: ok ? const Color(0xFF00E676) : Colors.white54,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: ok ? const Color(0xFF00E676) : Colors.white70,
            ),
          ),
        ],
      ),
    );
  }
}
