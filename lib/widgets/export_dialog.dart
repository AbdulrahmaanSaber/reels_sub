import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/providers/editor_provider.dart';

class ExportDialog extends ConsumerWidget {
  const ExportDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);

    final isExporting = state.isExporting;
    final hasError = state.exportError != null;
    final isDone = !isExporting && !hasError && state.exportedVideoPath != null;

    return PopScope(
      canPop: !isExporting,
      child: AlertDialog(
        backgroundColor: const Color(0xFF1A1A24),
        title: Text(
          isExporting
              ? 'Burning Subtitles...'
              : isDone
                  ? 'Export Complete'
                  : 'Export Failed',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isExporting) ...[
              LinearProgressIndicator(
                value: state.exportProgress > 0 ? state.exportProgress : null,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 12),
              Text(
                '${(state.exportProgress * 100).round()}% — Encoding H.264 + libass Arabic subtitles',
                style: const TextStyle(fontSize: 13, color: Colors.white70),
              ),
            ] else if (isDone) ...[
              Row(
                children: [
                  Icon(
                    state.savedToGallery ? Icons.check_circle : Icons.info,
                    color: state.savedToGallery
                        ? const Color(0xFF00E676)
                        : Colors.amber,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      state.savedToGallery
                          ? 'Saved to Gallery (ReelsSub album).'
                          : 'Rendered MP4 ready for sharing.',
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ] else if (hasError) ...[
              Text(
                state.exportError!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
            ],
          ],
        ),
        actions: [
          if (isExporting)
            TextButton(
              onPressed: () async {
                await notifier.cancelExport();
                if (!context.mounted) return;
                Navigator.of(context).pop();
              },
              child: const Text('Cancel'),
            ),
          if (!isExporting) ...[
            if (isDone)
              FilledButton.tonalIcon(
                onPressed: notifier.shareExportedVideo,
                icon: const Icon(Icons.share),
                label: const Text('Share'),
              ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ],
      ),
    );
  }
}
