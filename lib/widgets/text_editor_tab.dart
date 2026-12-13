import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/services/caption_text_sanitizer.dart';
import 'package:reels_sub/services/smart_highlight_service.dart';
import 'package:reels_sub/widgets/caption_timing_slider.dart';

class TextEditorTab extends ConsumerStatefulWidget {
  const TextEditorTab({
    super.key,
    required this.onSeekToSeconds,
    this.onPlayBlockRange,
  });

  final ValueChanged<double> onSeekToSeconds;
  final void Function(double start, double end)? onPlayBlockRange;

  @override
  ConsumerState<TextEditorTab> createState() => _TextEditorTabState();
}

class _TextEditorTabState extends ConsumerState<TextEditorTab> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, FocusNode> _focusNodes = {};
  int _syncedBlocksVersion = -1;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _controllers.clear();
    for (final f in _focusNodes.values) {
      f.dispose();
    }
    _focusNodes.clear();
    super.dispose();
  }

  FocusNode _ensureFocusNode(String blockId, int index, double startSeconds) {
    final existing = _focusNodes[blockId];
    if (existing != null) return existing;
    final node = FocusNode();
    node.addListener(() {
      if (node.hasFocus && mounted) {
        final curIdx =
            ref.read(editorProvider).blocks.indexWhere((b) => b.id == blockId);
        if (curIdx >= 0) {
          ref.read(editorProvider.notifier).setActiveBlock(curIdx);
          widget.onSeekToSeconds(
            ref.read(editorProvider).blocks[curIdx].start,
          );
        }
      }
    });
    _focusNodes[blockId] = node;
    return node;
  }

  void _syncControllers(List<CaptionBlock> blocks, int version) {
    if (_syncedBlocksVersion != version) {
      final activeIds = blocks.map((b) => b.id).toSet();
      final removedCtrl =
          _controllers.keys.where((k) => !activeIds.contains(k)).toList();
      for (final id in removedCtrl) {
        _controllers.remove(id)?.dispose();
      }
      final removedFocus =
          _focusNodes.keys.where((k) => !activeIds.contains(k)).toList();
      for (final id in removedFocus) {
        _focusNodes.remove(id)?.dispose();
      }
      for (final block in blocks) {
        final existing = _controllers[block.id];
        final expectedText = block.editableText;
        if (existing == null) {
          _controllers[block.id] = TextEditingController(text: expectedText);
        } else if (existing.text != expectedText) {
          final focus = _focusNodes[block.id];
          final hasActiveComposing = (focus?.hasFocus ?? false) &&
              existing.value.composing.isValid &&
              !existing.value.composing.isCollapsed;
          if (!hasActiveComposing) {
            final prevBase = existing.selection.isValid
                ? existing.selection.baseOffset.clamp(0, expectedText.length)
                : expectedText.length;
            existing.value = TextEditingValue(
              text: expectedText,
              selection: TextSelection.collapsed(offset: prevBase),
            );
          }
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

    final selectedIdx = (state.activeBlockIndex != null &&
            state.activeBlockIndex! >= 0 &&
            state.activeBlockIndex! < blocks.length)
        ? state.activeBlockIndex!
        : 0;
    final selectedBlock = blocks[selectedIdx];
    final totalDuration = math.max(
      state.videoMetadata.durationSeconds,
      blocks.last.end + 1.0,
    );

    return Column(
      children: [
        // Pinned dual-handle timing slider for the currently selected caption block
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: CaptionTimingSlider(
            block: selectedBlock,
            blockIndex: selectedIdx,
            totalVideoDuration: totalDuration,
            minBound: selectedIdx > 0 ? blocks[selectedIdx - 1].end : 0.0,
            maxBound: selectedIdx + 1 < blocks.length
                ? blocks[selectedIdx + 1].start
                : totalDuration,
            onBeginChange: notifier.beginTimingAdjustment,
            onTimingChanged: (newStart, newEnd, {required bool changedStart}) {
              notifier.previewBlockTiming(selectedIdx, newStart, newEnd);
              widget.onSeekToSeconds(changedStart ? newStart : newEnd);
            },
            onEndChange: notifier.commitTimingAdjustment,
            onResetTiming: () => notifier.resetBlockTiming(selectedIdx),
            onPlayBlockRange: widget.onPlayBlockRange,
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            itemCount: blocks.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final block = blocks[index];
              final controller = _controllers[block.id]!;
              final focusNode = _ensureFocusNode(block.id, index, block.start);
              final isActive = selectedIdx == index;
              final cardColor = isActive
                  ? cs.primaryContainer.withValues(alpha: 0.25)
                  : cs.surfaceContainerHighest.withValues(alpha: 0.45);

              return Container(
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
                    // Tappable header selects the caption block without stealing TextField taps
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        notifier.setActiveBlock(index);
                        widget.onSeekToSeconds(block.start);
                      },
                      child: Row(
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
                              '#${index + 1}  ${_formatSec(block.start)} → ${_formatSec(block.end)}',
                              style: TextStyle(
                                fontSize: 11,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: cs.onSurface.withValues(alpha: 0.78),
                              ),
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: l10n.isArabic
                                ? 'تقسيم عند المؤشر'
                                : 'Split at cursor',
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
                            tooltip: l10n.isArabic
                                ? 'دمج مع التالي'
                                : 'Merge with next',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.merge_type, size: 19),
                            onPressed: index >= blocks.length - 1
                                ? null
                                : () => notifier.mergeBlockWithNext(index),
                          ),
                          IconButton(
                            tooltip: l10n.isArabic
                                ? 'تمييز السطر'
                                : 'Highlight block',
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.auto_awesome,
                              size: 18,
                              color: block.isHighlighted
                                  ? Color(state.style.highlightColorArgb)
                                  : cs.onSurface.withValues(alpha: 0.55),
                            ),
                            onPressed: () =>
                                notifier.toggleBlockHighlight(index),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Directionality(
                      textDirection: TextDirection.rtl,
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.start,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        maxLines: null,
                        style: arabicEditorFieldTextStyle.copyWith(
                          color: cs.onSurface,
                        ),
                        inputFormatters: const [
                          ArabicBidiSanitizingFormatter(),
                        ],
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
                        onChanged: (value) {
                          notifier.updateBlockText(index, value);
                        },
                      ),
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
                              isHighlighted:
                                  SmartHighlightService.shouldHighlightWord(
                                block.words[wIdx],
                                nextWord: wIdx + 1 < block.words.length
                                    ? block.words[wIdx + 1].text
                                    : null,
                                level: state.style.emphasisLevel,
                                blockHighlighted: block.isHighlighted,
                              ),
                              overrideState:
                                  block.words[wIdx].highlightOverride,
                              highlightColor:
                                  Color(state.style.highlightColorArgb),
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
              );
            },
          ),
        ),
      ],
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
