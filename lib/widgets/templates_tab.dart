import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/commercial_template.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/templates_provider.dart';

class TemplatesTab extends ConsumerWidget {
  const TemplatesTab({
    super.key,
    required this.isQuickMode,
  });

  final bool isQuickMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(editorProvider);
    final tplState = ref.watch(templatesProvider);
    final style = state.style;
    final notifier = ref.read(editorProvider.notifier);
    final tplNotifier = ref.read(templatesProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // 1. One-Tap Commercial Templates
        Text(
          l10n.commercialTemplates,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 94,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: CommercialTemplate.builtInTemplates.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final comm = CommercialTemplate.builtInTemplates[index];
              final selected = state.selectedCommercialTemplateId == comm.id;
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => notifier.applyCommercialTemplate(comm),
                child: Container(
                  width: 152,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: selected
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? Theme.of(context).colorScheme.primary
                          : Colors.white12,
                      width: selected ? 1.8 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor:
                                Color(comm.captionPreset.textColorArgb),
                            radius: 7,
                          ),
                          const SizedBox(width: 5),
                          CircleAvatar(
                            backgroundColor:
                                Color(comm.captionPreset.highlightColorArgb),
                            radius: 6,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.isArabic ? comm.nameAr : comm.nameEn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          l10n.isArabic
                              ? comm.descriptionAr
                              : comm.descriptionEn,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white60,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        // 2. Caption Presets (14 curated options + favorites + custom saved)
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.captionPresets,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              onPressed: () =>
                  _saveCustomDialog(context, tplNotifier, style, l10n),
              icon: const Icon(Icons.bookmark_add_outlined, size: 16),
              label: Text(
                l10n.saveCustomTemplate,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 82,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: SubtitleStylePreset.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final preset = SubtitleStylePreset.values[index];
              final isSelected = style.textColorArgb == preset.textColorArgb &&
                  style.font == preset.font &&
                  style.templateType == preset.templateType;
              final isFav = tplState.favoriteIds.contains(preset.id);

              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => notifier.applyCaptionPreset(preset),
                child: Container(
                  width: 132,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).colorScheme.secondary
                          : Colors.white12,
                      width: isSelected ? 1.8 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'أبجد 150',
                              maxLines: 1,
                              style: TextStyle(
                                fontFamily: preset.font.fontFamily,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(preset.textColorArgb),
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: () => tplNotifier.toggleFavorite(preset.id),
                            child: Icon(
                              isFav ? Icons.star : Icons.star_border,
                              size: 16,
                              color: isFav
                                  ? const Color(0xFFFFD600)
                                  : Colors.white54,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(
                        l10n.isArabic ? preset.labelAr : preset.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        if (tplState.customTemplates.isNotEmpty) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: tplState.customTemplates.map((custom) {
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InputChip(
                    label: Text(custom.name),
                    onPressed: () => notifier.updateStyle(custom.style),
                    onDeleted: () => tplNotifier.deleteCustomTemplate(custom.id),
                  ),
                );
              }).toList(),
            ),
          ),
        ],

        if (isQuickMode) ...[
          // Quick Mode exposes essential size & position right under templates!
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.fontSize,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${style.fontSize.round()}'),
                    ],
                  ),
                  Slider(
                    min: 36,
                    max: 120,
                    value: style.fontSize.clamp(36.0, 120.0),
                    onChanged: notifier.updateFontSize,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.captionPosition,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      TextButton(
                        onPressed: notifier.resetCaptionPosition,
                        child: Text(l10n.isArabic ? 'توسيط' : 'Reset'),
                      ),
                    ],
                  ),
                  Slider(
                    min: 80,
                    max: state.videoMetadata.isVertical ? 1400 : 800,
                    value: style.marginV.toDouble().clamp(
                          80.0,
                          state.videoMetadata.isVertical ? 1400.0 : 800.0,
                        ),
                    onChanged: (v) => notifier.updateMarginV(v.round()),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          // Pro Mode: Display Modes, Animations, Grouping
          const SizedBox(height: 14),
          Text(
            l10n.displayMode,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              mainAxisExtent: 88,
            ),
            itemCount: TemplateType.values.length,
            itemBuilder: (context, index) {
              final template = TemplateType.values[index];
              final selected = style.templateType == template;
              return InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => notifier.updateStyle(
                  style.copyWith(templateType: template),
                ),
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: selected
                        ? Theme.of(context).colorScheme.secondaryContainer
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected
                          ? Theme.of(context).colorScheme.secondary
                          : Colors.white12,
                      width: selected ? 1.8 : 1.0,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _iconForTemplate(template),
                        size: 17,
                        color: selected
                            ? const Color(0xFFFFD600)
                            : Colors.white70,
                      ),
                      const Spacer(),
                      Text(
                        l10n.isArabic ? template.labelAr : template.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Text(
            l10n.animation,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: CaptionAnimation.values.map((anim) {
                final selected = style.animation == anim;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    avatar: Icon(
                      _iconForAnimation(anim),
                      size: 15,
                      color:
                          selected ? const Color(0xFFFFD600) : Colors.white60,
                    ),
                    label: Text(
                      l10n.isArabic ? anim.labelAr : anim.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: selected,
                    onSelected: (_) => notifier.updateStyle(
                      style.copyWith(animation: anim),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${l10n.maxWordsPerCaption}: ${style.maxWordsPerBlock}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      FilledButton.tonalIcon(
                        onPressed:
                            state.blocks.isEmpty ? null : notifier.regroupBlocks,
                        icon: const Icon(Icons.auto_fix_high, size: 16),
                        label: Text(l10n.regroup),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: GroupingMode.values.map((gm) {
                      return ChoiceChip(
                        label: Text(l10n.isArabic ? gm.labelAr : gm.labelEn),
                        selected: style.groupingMode == gm,
                        onSelected: (_) {
                          notifier.updateStyle(
                            style.copyWith(groupingMode: gm),
                          );
                          if (gm != GroupingMode.manual) {
                            notifier.regroupBlocks(recordHistory: false);
                          }
                        },
                      );
                    }).toList(),
                  ),
                  Slider(
                    min: 1,
                    max: 12,
                    divisions: 11,
                    value: style.maxWordsPerBlock.toDouble(),
                    label: '${style.maxWordsPerBlock}',
                    onChanged: (v) => notifier.updateStyle(
                      style.copyWith(maxWordsPerBlock: v.round()),
                      recordHistory: false,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _saveCustomDialog(
    BuildContext context,
    TemplatesNotifier tplNotifier,
    SubtitleStyleConfig style,
    AppLocalizations l10n,
  ) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.saveCustomTemplate),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: l10n.isArabic ? 'اسم القالب' : 'Template name',
            border: const OutlineInputBorder(),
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
    if (name != null && name.trim().isNotEmpty) {
      await tplNotifier.saveCustomTemplate(name: name, style: style);
    }
  }

  IconData _iconForTemplate(TemplateType type) {
    switch (type) {
      case TemplateType.cumulative:
        return Icons.playlist_add;
      case TemplateType.karaokeHighlight:
        return Icons.mic_external_on;
      case TemplateType.wordByWord:
        return Icons.bolt;
      case TemplateType.boxHighlight:
        return Icons.smart_button;
      case TemplateType.focusFade:
        return Icons.blur_on;
      case TemplateType.fullBlock:
        return Icons.subtitles;
    }
  }

  IconData _iconForAnimation(CaptionAnimation anim) {
    switch (anim) {
      case CaptionAnimation.pop:
        return Icons.auto_awesome;
      case CaptionAnimation.bounce:
        return Icons.sports_basketball;
      case CaptionAnimation.fade:
        return Icons.opacity;
      case CaptionAnimation.slideUp:
        return Icons.north;
      case CaptionAnimation.zoomIn:
        return Icons.zoom_in;
      case CaptionAnimation.none:
        return Icons.block;
    }
  }
}
