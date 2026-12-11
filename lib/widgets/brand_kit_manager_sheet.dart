import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/brand_kit.dart';
import 'package:reels_sub/models/commercial_template.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/providers/brand_kits_provider.dart';
import 'package:reels_sub/providers/editor_provider.dart';

Future<void> showBrandKitManagerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => const _BrandKitManagerSheet(),
  );
}

class _BrandKitManagerSheet extends ConsumerWidget {
  const _BrandKitManagerSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final kits = ref.watch(brandKitsProvider).kits;
    final kitsNotifier = ref.read(brandKitsProvider.notifier);
    final editorNotifier = ref.read(editorProvider.notifier);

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
                      l10n.brandKits,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openEditKitDialog(context, kitsNotifier, null),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(l10n.isArabic ? 'هوية جديدة' : 'New Kit'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: kits.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l10n.isArabic
                              ? 'أنشئ هوية محلك مرة واحدة (الاسم، اللوجو، الواتساب، القالب) وطبقها على أي ريل بضغطة واحدة.'
                              : 'Save your shop name, logo, WhatsApp, font, and template once to apply across reels.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.all(14),
                      itemCount: kits.length,
                      itemBuilder: (context, index) {
                        final kit = kits[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Color(kit.primaryColorArgb),
                              child: const Icon(
                                Icons.storefront,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                            title: Row(
                              children: [
                                Flexible(child: Text(kit.name)),
                                if (kit.isDefault) ...[
                                  const SizedBox(width: 6),
                                  const Chip(
                                    label: Text('Default', style: TextStyle(fontSize: 10)),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Text(
                              kit.formattedContactLine.isEmpty
                                  ? kit.font.displayName
                                  : kit.formattedContactLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) {
                                switch (v) {
                                  case 'apply':
                                    editorNotifier.applyBrandKit(kit);
                                    Navigator.pop(context);
                                    break;
                                  case 'edit':
                                    _openEditKitDialog(context, kitsNotifier, kit);
                                    break;
                                  case 'default':
                                    kitsNotifier.setDefaultKit(kit.id);
                                    break;
                                  case 'duplicate':
                                    kitsNotifier.duplicateKit(kit);
                                    break;
                                  case 'delete':
                                    kitsNotifier.deleteKit(kit.id);
                                    break;
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'apply',
                                  child: Text(l10n.applyBrandKit),
                                ),
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text(l10n.isArabic ? 'تعديل' : 'Edit'),
                                ),
                                PopupMenuItem(
                                  value: 'default',
                                  child: Text(l10n.isArabic ? 'تعيين كافتراضي' : 'Set Default'),
                                ),
                                PopupMenuItem(
                                  value: 'duplicate',
                                  child: Text(l10n.duplicate),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(l10n.delete),
                                ),
                              ],
                            ),
                            onTap: () {
                              editorNotifier.applyBrandKit(kit);
                              Navigator.pop(context);
                            },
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

  Future<void> _openEditKitDialog(
    BuildContext context,
    BrandKitsNotifier kitsNotifier,
    BrandKit? existing,
  ) async {
    final l10n = context.l10n;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final waCtrl = TextEditingController(text: existing?.whatsapp ?? '');
    final socialCtrl =
        TextEditingController(text: existing?.socialHandle ?? '');
    final ctaCtrl = TextEditingController(text: existing?.ctaText ?? '');
    var font = existing?.font ?? SubtitleFont.cairo;
    var commId =
        existing?.defaultCommercialTemplateId ?? 'street_offers';
    var logoPath = existing?.logoPath;
    var isDefault = existing?.isDefault ?? false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(existing == null ? 'New Brand Kit' : 'Edit Brand Kit'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  textDirection: TextDirection.rtl,
                  decoration: InputDecoration(
                    labelText: l10n.isArabic ? 'اسم المحل / النشاط' : 'Shop Name',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: waCtrl,
                  decoration: const InputDecoration(
                    labelText: 'WhatsApp',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phoneCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Phone',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: socialCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Social (@shop)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctaCtrl,
                  textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(
                    labelText: 'Call to Action',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<SubtitleFont>(
                  initialValue: font,
                  decoration: InputDecoration(
                    labelText: l10n.arabicFont,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: SubtitleFont.values
                      .map((f) => DropdownMenuItem(
                            value: f,
                            child: Text(f.displayName),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => font = v);
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: commId,
                  decoration: InputDecoration(
                    labelText: l10n.commercialTemplates,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: CommercialTemplate.builtInTemplates
                      .map((t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(l10n.isArabic ? t.nameAr : t.nameEn),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => commId = v);
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked =
                            await FilePicker.pickFile(type: FileType.image);
                        if (picked?.path != null) {
                          setLocal(() => logoPath = picked!.path);
                        }
                      },
                      icon: const Icon(Icons.image, size: 16),
                      label: Text(logoPath != null ? 'Logo Ready' : l10n.pickLogo),
                    ),
                    const Spacer(),
                    Checkbox(
                      value: isDefault,
                      onChanged: (v) => setLocal(() => isDefault = v ?? false),
                    ),
                    const Text('Default'),
                  ],
                ),
              ],
            ),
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
      ),
    );

    if (saved == true && nameCtrl.text.trim().isNotEmpty) {
      final kit = (existing ??
              BrandKit(
                id: 'kit_${DateTime.now().millisecondsSinceEpoch}',
                name: nameCtrl.text.trim(),
              ))
          .copyWith(
        name: nameCtrl.text.trim(),
        phone: phoneCtrl.text.trim(),
        whatsapp: waCtrl.text.trim(),
        socialHandle: socialCtrl.text.trim(),
        ctaText: ctaCtrl.text.trim(),
        font: font,
        defaultCommercialTemplateId: commId,
        logoPath: logoPath,
        isDefault: isDefault,
      );
      await kitsNotifier.upsertKit(kit);
    }

    nameCtrl.dispose();
    phoneCtrl.dispose();
    waCtrl.dispose();
    socialCtrl.dispose();
    ctaCtrl.dispose();
  }
}
