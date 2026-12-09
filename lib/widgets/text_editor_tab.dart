import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/providers/editor_provider.dart';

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
              const Icon(Icons.subtitles_off, size: 36, color: Colors.white38),
              const SizedBox(height: 8),
              const Text(
                'No captions yet. Tap Transcribe, Demo, or Import SRT.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: notifier.loadDemoSubtitles,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Load Demo Captions'),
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

        return InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            notifier.setActiveBlock(index);
            widget.onSeekToSeconds(block.start);
          },
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            decoration: BoxDecoration(
              color: isActive
                  ? const Color(0xFF23203A)
                  : const Color(0xFF1A1A24),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isActive ? const Color(0xFF7C5CFF) : Colors.white12,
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
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${_formatSec(block.start)} → ${_formatSec(block.end)}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontFeatures: [FontFeature.tabularFigures()],
                          color: Colors.white70,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Split at cursor',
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
                      tooltip: 'Merge with next',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.merge_type, size: 19),
                      onPressed: index >= blocks.length - 1
                          ? null
                          : () => notifier.mergeBlockWithNext(index),
                    ),
                    IconButton(
                      tooltip: 'Highlight block',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.auto_awesome,
                        size: 18,
                        color: block.isHighlighted
                            ? const Color(0xFFFFD600)
                            : Colors.white54,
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
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    filled: true,
                    fillColor: Color(0xFF12121A),
                    border: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white12),
                    ),
                    hintText: 'Press Enter to split line...',
                  ),
                  onTap: () {
                    notifier.setActiveBlock(index);
                    widget.onSeekToSeconds(block.start);
                  },
                  onChanged: (value) {
                    notifier.updateBlockText(index, value);
                  },
                ),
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
