import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/overlay_layer.dart';
import 'package:reels_sub/models/safe_zone_config.dart';
import 'package:reels_sub/providers/brand_kits_provider.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/widgets/brand_kit_manager_sheet.dart';

class OverlaysTab extends ConsumerStatefulWidget {
  const OverlaysTab({
    super.key,
    required this.isQuickMode,
  });

  final bool isQuickMode;

  @override
  ConsumerState<OverlaysTab> createState() => _OverlaysTabState();
}

class _OverlaysTabState extends ConsumerState<OverlaysTab> {
  late final TextEditingController _hookController;
  late final TextEditingController _contactController;
  bool _entireVideoHook = false;
  double _hookDuration = 5.0;

  @override
  void initState() {
    super.initState();
    final state = ref.read(editorProvider);
    final hook = state.openingHookOverlay;
    final contact = state.contactOverlay;
    _hookController = TextEditingController(text: hook?.text ?? '');
    _contactController = TextEditingController(text: contact?.text ?? '');
    _entireVideoHook = hook != null && hook.endSeconds == null;
    _hookDuration = hook?.endSeconds ?? 5.0;
  }

  @override
  void dispose() {
    _hookController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  Future<void> _pickLogoImage() async {
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return;
    final path = picked.path;
    if (path != null && await File(path).exists()) {
      ref.read(editorProvider.notifier).setLogoWatermark(imagePath: path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final brandKits = ref.watch(brandKitsProvider).kits;
    final hook = state.openingHookOverlay;
    final logo = state.logoOverlay;

    if (hook != null && _hookController.text.isEmpty && hook.text.isNotEmpty) {
      _hookController.text = hook.text;
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 1. Opening Hook (POV)
        Text(
          l10n.openingHook,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _hookController,
          textDirection: TextDirection.rtl,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: l10n.hookHint,
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: IconButton(
              icon: const Icon(Icons.clear, size: 18),
              onPressed: () {
                _hookController.clear();
                notifier.setOpeningHook(text: '');
              },
            ),
          ),
          onChanged: (val) => notifier.setOpeningHook(
            text: val,
            durationSeconds: _entireVideoHook ? null : _hookDuration,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: OverlayLayer.hookSuggestionsAr.map((suggestion) {
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ActionChip(
                  label: Text(suggestion, style: const TextStyle(fontSize: 11)),
                  onPressed: () {
                    _hookController.text = suggestion;
                    notifier.setOpeningHook(
                      text: suggestion,
                      durationSeconds: _entireVideoHook ? null : _hookDuration,
                    );
                  },
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            ChoiceChip(
              label: const Text('3s'),
              selected: !_entireVideoHook && _hookDuration == 3.0,
              onSelected: (_) {
                setState(() {
                  _entireVideoHook = false;
                  _hookDuration = 3.0;
                });
                notifier.setOpeningHook(
                  text: _hookController.text,
                  durationSeconds: 3.0,
                );
              },
            ),
            ChoiceChip(
              label: const Text('5s'),
              selected: !_entireVideoHook && _hookDuration == 5.0,
              onSelected: (_) {
                setState(() {
                  _entireVideoHook = false;
                  _hookDuration = 5.0;
                });
                notifier.setOpeningHook(
                  text: _hookController.text,
                  durationSeconds: 5.0,
                );
              },
            ),
            ChoiceChip(
              label: Text(l10n.isArabic ? 'طول الفيديو' : 'Full'),
              selected: _entireVideoHook,
              onSelected: (_) {
                setState(() => _entireVideoHook = true);
                notifier.setOpeningHook(
                  text: _hookController.text,
                  durationSeconds: null,
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 2. Brand Kits (One-Tap Shop Identity)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l10n.brandKits,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            TextButton.icon(
              onPressed: () => showBrandKitManagerSheet(context),
              icon: const Icon(Icons.storefront_outlined, size: 17),
              label: Text(l10n.manageBrandKits),
            ),
          ],
        ),
        if (brandKits.isEmpty)
          OutlinedButton.icon(
            onPressed: () => showBrandKitManagerSheet(context),
            icon: const Icon(Icons.add),
            label: Text(l10n.isArabic
                ? 'إنشاء هوية محلك (لوجو + رقم + ألوان)'
                : 'Create Your Shop Brand Kit'),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: brandKits.map((kit) {
              final selected = state.brandKitId == kit.id;
              return ActionChip(
                avatar: CircleAvatar(
                  backgroundColor: Color(kit.primaryColorArgb),
                  radius: 7,
                ),
                label: Text(kit.name),
                side: BorderSide(
                  color: selected
                      ? Theme.of(context).colorScheme.primary
                      : Colors.white24,
                ),
                onPressed: () {
                  notifier.applyBrandKit(kit);
                  _contactController.text = kit.formattedContactLine;
                },
              );
            }).toList(),
          ),
        const SizedBox(height: 14),

        // 3. Logo & Contact
        Text(
          l10n.logoWatermark,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: _pickLogoImage,
              icon: const Icon(Icons.image_outlined, size: 17),
              label: Text(l10n.pickLogo),
            ),
            if (logo != null) ...[
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                onPressed: () => notifier.setLogoWatermark(remove: true),
              ),
            ],
          ],
        ),
        if (logo != null && !widget.isQuickMode) ...[
          Row(
            children: [
              const SizedBox(width: 56, child: Text('Size', style: TextStyle(fontSize: 12))),
              Expanded(
                child: Slider(
                  min: 0.08,
                  max: 0.40,
                  value: logo.scale.clamp(0.08, 0.40),
                  onChanged: (v) => notifier.setLogoWatermark(scale: v),
                ),
              ),
            ],
          ),
          Row(
            children: [
              const SizedBox(width: 56, child: Text('Opacity', style: TextStyle(fontSize: 12))),
              Expanded(
                child: Slider(
                  min: 0.2,
                  max: 1.0,
                  value: logo.opacity.clamp(0.2, 1.0),
                  onChanged: (v) => notifier.setLogoWatermark(opacity: v),
                ),
              ),
            ],
          ),
        ],

        if (!widget.isQuickMode) ...[
          const SizedBox(height: 12),
          Text(
            l10n.promoBadges,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: OverlayLayer.promoBadgeOptionsAr.map((badge) {
              final id = 'badge_${badge.hashCode}';
              final active = state.overlays.any((o) => o.id == id);
              return FilterChip(
                label: Text(badge, style: const TextStyle(fontSize: 12)),
                selected: active,
                onSelected: (_) => notifier.togglePromoBadge(badge),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.contactInfo,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _contactController,
            textDirection: TextDirection.rtl,
            decoration: const InputDecoration(
              hintText: 'اسم المحل • واتساب 010...',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: notifier.setContactOverlay,
          ),
          const SizedBox(height: 12),
          Text(
            l10n.safeZones,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: SafeZonePlatform.values.map((p) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(l10n.isArabic ? p.labelAr : p.labelEn),
                    selected: state.safeZonePlatform == p,
                    onSelected: (_) => notifier.updateSafeZonePlatform(p),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }
}
