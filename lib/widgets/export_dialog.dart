import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/export_config.dart';
import 'package:reels_sub/providers/editor_provider.dart';

class ExportDialog extends ConsumerStatefulWidget {
  const ExportDialog({
    super.key,
    required this.fallbackDurationSeconds,
    required this.currentPositionSeconds,
    this.onOpenReview,
  });

  final double fallbackDurationSeconds;
  final double currentPositionSeconds;
  final VoidCallback? onOpenReview;

  @override
  ConsumerState<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<ExportDialog> {
  bool _hasStarted = false;
  bool _previewClip = false;

  void _runExport({required bool previewOnly}) {
    setState(() {
      _hasStarted = true;
      _previewClip = previewOnly;
    });
    ref.read(editorProvider.notifier).exportBurnedVideo(
          fallbackDurationSeconds: widget.fallbackDurationSeconds,
          preview5sOnly: previewOnly,
          previewStartSeconds: widget.currentPositionSeconds,
        );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);

    final isExporting = state.isExporting;
    final hasError = state.exportError != null;
    final isDone =
        _hasStarted && !isExporting && !hasError && state.exportedVideoPath != null;

    if (!_hasStarted) {
      final config = state.exportConfig;
      final unresolvedPrices = state.unresolvedHighReviewCount;

      return AlertDialog(
        title: Text(
          l10n.exportVideo,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (unresolvedPrices > 0) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.amberAccent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amberAccent),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.unresolvedPriceWarning,
                        style: const TextStyle(fontSize: 12),
                      ),
                      if (widget.onOpenReview != null)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onOpenReview!();
                            },
                            child: Text(l10n.reviewFirst),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Text(
                l10n.chooseExportResolution,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ExportResolution.values.map((res) {
                  return ChoiceChip(
                    label: Text(l10n.isArabic ? res.labelAr : res.labelEn),
                    selected: config.resolution == res,
                    onSelected: (_) => notifier.updateExportConfig(
                      config.copyWith(resolution: res),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.exportFormat,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ExportFormat.values.map((fmt) {
                  return ChoiceChip(
                    label: Text(l10n.isArabic ? fmt.labelAr : fmt.labelEn),
                    selected: config.format == fmt,
                    onSelected: (_) => notifier.updateExportConfig(
                      config.copyWith(format: fmt),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  l10n.advancedSettings,
                  style: const TextStyle(fontSize: 13),
                ),
                children: [
                  Wrap(
                    spacing: 6,
                    children: ExportQuality.values.map((q) {
                      return ChoiceChip(
                        label: Text(l10n.isArabic ? q.labelAr : q.labelEn),
                        selected: config.quality == q,
                        onSelected: (_) => notifier.updateExportConfig(
                          config.copyWith(quality: q),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.cancel),
          ),
          if (config.format == ExportFormat.burnedMp4)
            OutlinedButton(
              onPressed: () => _runExport(previewOnly: true),
              child: Text(l10n.previewExport5s),
            ),
          FilledButton(
            onPressed: () => _runExport(previewOnly: false),
            child: Text(l10n.exportAnyway),
          ),
        ],
      );
    }

    return PopScope(
      canPop: !isExporting,
      child: AlertDialog(
        title: Text(
          isExporting
              ? (_previewClip ? l10n.previewExport5s : '${l10n.exportVideo}...')
              : isDone
                  ? (l10n.isArabic ? 'تم التصدير بنجاح' : 'Export Complete')
                  : (l10n.isArabic ? 'فشل التصدير' : 'Export Failed'),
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
                '${(state.exportProgress * 100).round()}% — H.264 + libass',
                style: const TextStyle(fontSize: 13),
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
                          ? (l10n.isArabic
                              ? 'تم الحفظ في المعرض (ألبوم ReelsSub).'
                              : 'Saved to Gallery (ReelsSub album).')
                          : (l10n.isArabic
                              ? 'الملف جاهز للمشاركة.'
                              : 'Rendered output ready to share.'),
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
              child: Text(l10n.cancel),
            ),
          if (!isExporting) ...[
            if (isDone)
              FilledButton.tonalIcon(
                onPressed: notifier.shareExportedVideo,
                icon: const Icon(Icons.share),
                label: Text(l10n.share),
              ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.done),
            ),
          ],
        ],
      ),
    );
  }
}
