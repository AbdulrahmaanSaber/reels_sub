import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/providers/dictionary_provider.dart';

Future<void> showPersonalDictionarySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => const _PersonalDictionarySheet(),
  );
}

class _PersonalDictionarySheet extends ConsumerWidget {
  const _PersonalDictionarySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final entries = ref.watch(dictionaryProvider).entries;
    final notifier = ref.read(dictionaryProvider.notifier);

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
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.personalDictionary,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openAddDialog(context, notifier, l10n),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(l10n.isArabic ? 'إضافة' : 'Add'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l10n.isArabic
                              ? 'أضف أسماء منتجاتك، اسم المحل، أو تصحيحات مثل:\n"البنية ← البانيه"\n"وراك الفراخ ← أوراك الفراخ"'
                              : 'Add shop names, products, and ASR correction pairs (e.g. البنية → البانيه).',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.all(12),
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: SwitchListTile(
                            value: entry.isEnabled,
                            onChanged: (_) => notifier.toggleEntry(entry.id),
                            title: Text(
                              entry.isCorrectionPair
                                  ? '${entry.wrongText}  →  ${entry.correctText}'
                                  : entry.correctText,
                              textDirection: TextDirection.rtl,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            subtitle: Text(
                              entry.isCorrectionPair
                                  ? (l10n.isArabic ? 'قاعدة تصحيح' : 'Correction rule')
                                  : (l10n.isArabic ? 'مصطلح للمساعدة' : 'Vocabulary hint'),
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            secondary: IconButton(
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.redAccent,
                              ),
                              onPressed: () => notifier.deleteEntry(entry.id),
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

  Future<void> _openAddDialog(
    BuildContext context,
    DictionaryNotifier notifier,
    AppLocalizations l10n,
  ) async {
    final wrongCtrl = TextEditingController();
    final correctCtrl = TextEditingController();

    final added = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.addWordRule),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: wrongCtrl,
              textDirection: TextDirection.rtl,
              decoration: InputDecoration(
                labelText: l10n.isArabic
                    ? 'الكلمة الغلط (اختياري)'
                    : 'Wrong ASR text (optional)',
                hintText: 'مثال: البنية',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: correctCtrl,
              textDirection: TextDirection.rtl,
              decoration: InputDecoration(
                labelText: l10n.isArabic ? 'الكتابة الصح' : 'Correct spelling',
                hintText: 'مثال: البانيه',
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.save),
          ),
        ],
      ),
    );

    if (added == true && correctCtrl.text.trim().isNotEmpty) {
      await notifier.addPair(
        wrongText: wrongCtrl.text.trim(),
        correctText: correctCtrl.text.trim(),
      );
    }

    wrongCtrl.dispose();
    correctCtrl.dispose();
  }
}
