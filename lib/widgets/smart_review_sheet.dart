import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/review_item.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/services/caption_text_sanitizer.dart';

Future<void> showSmartReviewSheet(
  BuildContext context, {
  required ValueChanged<double> onPlaySnippetSeconds,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => _SmartReviewSheet(
      onPlaySnippetSeconds: onPlaySnippetSeconds,
    ),
  );
}

class _SmartReviewSheet extends ConsumerWidget {
  const _SmartReviewSheet({required this.onPlaySnippetSeconds});

  final ValueChanged<double> onPlaySnippetSeconds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final items = ref.watch(editorProvider.select((s) => s.reviewItems));
    final notifier = ref.read(editorProvider.notifier);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  const Icon(Icons.fact_check_outlined, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.smartReview,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${items.where((i) => !i.isResolved).length} ${l10n.reviewCapturesCount}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l10n.allLooksGood,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.all(14),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final sevColor = switch (item.severity) {
                          ReviewSeverity.high => Colors.redAccent,
                          ReviewSeverity.medium => Colors.amberAccent,
                          ReviewSeverity.low => Colors.lightBlueAccent,
                        };

                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: sevColor.withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: sevColor),
                                      ),
                                      child: Text(
                                        _reasonLabel(item, l10n.isArabic),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: sevColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${item.timestampSeconds.toStringAsFixed(1)}s',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.white60,
                                      ),
                                    ),
                                    const Spacer(),
                                    if (item.isResolved)
                                      const Icon(
                                        Icons.check_circle,
                                        size: 18,
                                        color: Color(0xFF00E676),
                                      ),
                                    TextButton.icon(
                                      onPressed: () => onPlaySnippetSeconds(
                                        item.timestampSeconds,
                                      ),
                                      icon: const Icon(
                                        Icons.play_arrow,
                                        size: 16,
                                      ),
                                      label: Text(l10n.playSnippet),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${item.originalText}  →  ${item.suggestedText}',
                                  textDirection: TextDirection.rtl,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    FilledButton.tonal(
                                      onPressed: () =>
                                          notifier.acceptReviewItem(item),
                                      child: Text(l10n.accept),
                                    ),
                                    OutlinedButton(
                                      onPressed: () =>
                                          notifier.rejectReviewItem(item),
                                      child: Text(l10n.reject),
                                    ),
                                    OutlinedButton(
                                      onPressed: () => _editDialog(
                                        context,
                                        item,
                                        notifier,
                                        l10n,
                                      ),
                                      child: Text(
                                        l10n.isArabic ? 'تعديل' : 'Edit',
                                      ),
                                    ),
                                    TextButton.icon(
                                      onPressed: () =>
                                          notifier.saveReviewCorrectionToDictionary(
                                        item,
                                        item.suggestedText,
                                      ),
                                      icon: const Icon(Icons.bookmark_add, size: 16),
                                      label: Text(l10n.saveToDictionary),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _editDialog(
    BuildContext context,
    ReviewItem item,
    EditorNotifier notifier,
    AppLocalizations l10n,
  ) async {
    final ctrl = TextEditingController(text: item.suggestedText);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.isArabic ? 'تعديل الكلمة' : 'Edit Word'),
        content: Directionality(
          textDirection: TextDirection.rtl,
          child: TextField(
            controller: ctrl,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.start,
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
    if (updated != null && updated.trim().isNotEmpty) {
      notifier.resolveReviewWithText(item, updated);
    }
  }

  String _reasonLabel(ReviewItem item, bool isAr) {
    switch (item.reason) {
      case ReviewReason.priceOrNumberChange:
        return isAr ? 'سعر أو رقم مهم' : 'Price / Number';
      case ReviewReason.aiEditedWord:
        return isAr ? 'تصحيح الذكاء الاصطناعي' : 'AI Edit';
      case ReviewReason.dictionaryMatch:
        return isAr ? 'مطابق للقاموس' : 'Dictionary Rule';
      case ReviewReason.repeatedWord:
        return isAr ? 'كلمة مكررة' : 'Repeated Word';
      case ReviewReason.lowAsrConfidence:
        final pct = ((item.modelConfidenceValue ?? 0) * 100).round();
        return isAr ? 'دقة منخفضة ($pct%)' : 'Low ASR Conf ($pct%)';
      case ReviewReason.timingAnomaly:
        return isAr ? 'ملاحظة توقيت' : 'Timing Notice';
      case ReviewReason.suspectedHallucination:
        return isAr ? 'كلمة مشكوك فيها' : 'Check Word';
    }
  }
}
