import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/services/smart_highlight_service.dart';

class TextEditorTab extends ConsumerStatefulWidget {
  const TextEditorTab({
    super.key,
    required this.onSeekToSeconds,
  });

  final ValueChanged<double> onSeekToSeconds;

  @override
  ConsumerState<TextEditorTab> createState() => _TextEditorTabState();
}

class _TextEditorTabState extends ConsumerState<TextEditorTab> {
  final Map<String, TextEditingController> _controllers = {};
  int _syncedBlocksVersion = -1;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    super.dispose();
  }

  void _syncControllers(List<CaptionBlock> blocks, int version) {
    if (_syncedBlocksVersion != version) {
      final activeIds = blocks.map((b) => b.id).toSet();
      final removed =
          _controllers.keys.where((k) => !activeIds.contains(k)).toList();
      for (final id in removed) {
        _controllers.remove(id)?.dispose();
      }
      for (final block in blocks) {
        final existing = _controllers[block.id];
        final expectedText = block.editableText;
        if (existing == null) {
          _controllers[block.id] = TextEditingController(text: expectedText);
        } else if (existing.text != expectedText) {
          existing.value = TextEditingValue(
            text: expectedText,
            selection: TextSelection.collapsed(offset: expectedText.length),
          );
        }
      }
      _syncedBlocksVersion = version;
      return;
    }

    for (final block in blocks) {
      _controllers.putIfAbsent(
        block.id,
        () => TextEditingController(text: block.editableText),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final blocks = state.blocks;

    _syncControllers(blocks, state.blocksVersion);

    if (blocks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.subtitles_off,
                size: 36,
                color: cs.onSurface.withValues(alpha: 0.4),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.isArabic
                    ? 'لا توجد ترجمة بعد. اضغط إنشاء الترجمة أو جرّب النص التجريبي.'
                    : 'No captions yet. Generate captions, load demo, or import SRT.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurface.withValues(alpha: 0.65)),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: notifier.loadDemoSubtitles,
                icon: const Icon(Icons.auto_awesome),
                label: Text(l10n.loadDemo),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: blocks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final block = blocks[index];
        final controller = _controllers[block.id]!;
        final isActive = state.activeBlockIndex == index;
        final cardColor = isActive
            ? cs.primaryContainer.withValues(alpha: 0.25)
            : cs.surfaceContainerHighest.withValues(alpha: 0.45);

        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            notifier.setActiveBlock(index);
            widget.onSeekToSeconds(block.start);
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isActive
                    ? cs.primary
                    : cs.outlineVariant.withValues(alpha: 0.45),
                width: isActive ? 1.5 : 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: cs.surface.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${_formatSec(block.start)} → ${_formatSec(block.end)}',
                        style: TextStyle(
                          fontSize: 11,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: cs.onSurface.withValues(alpha: 0.78),
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: l10n.isArabic ? 'تقسيم عند المؤشر' : 'Split at cursor',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.content_cut, size: 18),
                      onPressed: block.words.length < 2
                          ? null
                          : () {
                              final cursor = controller.selection.isValid
                                  ? controller.selection.baseOffset
                                  : controller.text.length ~/ 2;
                              notifier.splitBlock(index, cursor);
                            },
                    ),
                    IconButton(
                      tooltip: l10n.isArabic ? 'دمج مع التالي' : 'Merge with next',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.merge_type, size: 19),
                      onPressed: index >= blocks.length - 1
                          ? null
                          : () => notifier.mergeBlockWithNext(index),
                    ),
                    IconButton(
                      tooltip: l10n.isArabic ? 'تمييز السطر' : 'Highlight block',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.auto_awesome,
                        size: 18,
                        color: block.isHighlighted
                            ? Color(state.style.highlightColorArgb)
                            : cs.onSurface.withValues(alpha: 0.55),
                      ),
                      onPressed: () => notifier.toggleBlockHighlight(index),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: controller,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.right,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  maxLines: null,
                  style: TextStyle(
                    fontFamily: state.style.font.fontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                    color: cs.onSurface,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    filled: true,
                    fillColor: cs.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: cs.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    hintText: l10n.isArabic
                        ? 'اضغط Enter للنزول لسطر جديد...'
                        : 'Press Enter to split line...',
                  ),
                  onTap: () {
                    notifier.setActiveBlock(index);
                    widget.onSeekToSeconds(block.start);
                  },
                  onChanged: (value) {
                    notifier.updateBlockText(index, value);
                  },
                ),
                if (block.words.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    textDirection: TextDirection.rtl,
                    children: [
                      for (var wIdx = 0; wIdx < block.words.length; wIdx++)
                        _WordHighlightChip(
                          word: block.words[wIdx].text,
                          isHighlighted: SmartHighlightService.shouldHighlightWord(
                            block.words[wIdx],
                            nextWord: wIdx + 1 < block.words.length
                                ? block.words[wIdx + 1].text
                                : null,
                            level: state.style.emphasisLevel,
                            blockHighlighted: block.isHighlighted,
                          ),
                          overrideState: block.words[wIdx].highlightOverride,
                          highlightColor: Color(state.style.highlightColorArgb),
                          onTap: () {
                            widget.onSeekToSeconds(block.words[wIdx].start);
                            notifier.toggleWordHighlight(
                              index,
                              block.words[wIdx].index,
                            );
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatSec(double s) {
    final safe = s < 0 ? 0.0 : s;
    final mins = safe ~/ 60;
    final rem = safe - mins * 60;
    return '${mins.toString().padLeft(2, '0')}:${rem.toStringAsFixed(1).padLeft(4, '0')}';
  }
}

class _WordHighlightChip extends StatelessWidget {
  const _WordHighlightChip({
    required this.word,
    required this.isHighlighted,
    required this.overrideState,
    required this.highlightColor,
    required this.onTap,
  });

  final String word;
  final bool isHighlighted;
  final bool? overrideState;
  final Color highlightColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = isHighlighted
        ? highlightColor.withValues(alpha: 0.20)
        : cs.surface.withValues(alpha: 0.65);
    final border = overrideState != null
        ? (overrideState! ? highlightColor : cs.outlineVariant)
        : (isHighlighted
            ? highlightColor.withValues(alpha: 0.65)
            : cs.outlineVariant.withValues(alpha: 0.4));

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border),
        ),
        child: Text(
          word,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isHighlighted ? FontWeight.w800 : FontWeight.w500,
            color: isHighlighted
                ? highlightColor
                : cs.onSurface.withValues(alpha: 0.8),
          ),
        ),
      ),
    );
  }
}
