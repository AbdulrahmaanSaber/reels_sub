import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/providers/editor_provider.dart';

class TemplatesTab extends ConsumerWidget {
  const TemplatesTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(editorProvider);
    final style = state.style;
    final notifier = ref.read(editorProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'Display Templates',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
          ),
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            mainAxisExtent: 108,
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
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xFF2D254D)
                      : const Color(0xFF1A1A24),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? const Color(0xFF7C5CFF)
                        : Colors.white12,
                    width: selected ? 1.8 : 1.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _iconForTemplate(template),
                      size: 18,
                      color: selected
                          ? const Color(0xFFFFD600)
                          : Colors.white70,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      template.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Expanded(
                      child: Text(
                        template.description,
                        maxLines: 3,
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
        const SizedBox(height: 14),
        const Text(
          'Transition Animation',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
          ),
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
                    color: selected ? const Color(0xFFFFD600) : Colors.white60,
                  ),
                  label: Text(
                    anim.label,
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
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A24),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Max words per block: ${style.maxWordsPerBlock}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: state.blocks.isEmpty ? null : notifier.regroupBlocks,
                    icon: const Icon(Icons.auto_fix_high, size: 16),
                    label: const Text('Re-group'),
                  ),
                ],
              ),
              Slider(
                min: 2,
                max: 12,
                divisions: 10,
                value: style.maxWordsPerBlock.toDouble(),
                label: '${style.maxWordsPerBlock} words',
                onChanged: (v) => notifier.updateStyle(
                  style.copyWith(maxWordsPerBlock: v.round()),
                ),
              ),
            ],
          ),
        ),
      ],
    );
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
