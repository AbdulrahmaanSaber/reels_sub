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
          'Display Template',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white70,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: TemplateType.values.map((template) {
            final selected = style.templateType == template;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => notifier.updateStyle(
                    style.copyWith(templateType: template),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(10),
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
                          size: 20,
                          color: selected
                              ? const Color(0xFFFFD600)
                              : Colors.white70,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          template.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          template.description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 18),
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
      case TemplateType.wordByWord:
        return Icons.bolt;
      case TemplateType.fullBlock:
        return Icons.subtitles;
    }
  }
}
