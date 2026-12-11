import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/providers/editor_provider.dart';

class TimelineTab extends ConsumerStatefulWidget {
  const TimelineTab({
    super.key,
    required this.positionListenable,
    required this.onSeekToSeconds,
  });

  final ValueListenable<double> positionListenable;
  final ValueChanged<double> onSeekToSeconds;

  @override
  ConsumerState<TimelineTab> createState() => _TimelineTabState();
}

class _TimelineTabState extends ConsumerState<TimelineTab> {
  double _pixelsPerSecond = 52.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(editorProvider);
    final notifier = ref.read(editorProvider.notifier);
    final totalDuration = math.max(
      state.videoMetadata.durationSeconds,
      state.blocks.isNotEmpty ? state.blocks.last.end + 1.0 : 10.0,
    );
    final selectedIdx = state.activeBlockIndex;
    final selectedBlock = (selectedIdx != null &&
            selectedIdx >= 0 &&
            selectedIdx < state.blocks.length)
        ? state.blocks[selectedIdx]
        : null;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // Zoom & Global Sync Offsets
        Row(
          children: [
            Text(
              l10n.syncOffset,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final ms in const [-500, -250, -100, 100, 250, 500])
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            ms > 0 ? '+${ms}ms' : '${ms}ms',
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: state.blocks.isEmpty
                              ? null
                              : () => notifier.shiftAllTimings(ms / 1000.0),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.zoom_in, size: 16),
            Expanded(
              child: Slider(
                min: 28,
                max: 110,
                value: _pixelsPerSecond,
                onChanged: (v) => setState(() => _pixelsPerSecond = v),
              ),
            ),
          ],
        ),
        // Horizontal scrollable caption timeline + live playhead
        SizedBox(
          height: 86,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: GestureDetector(
              onTapUp: (details) {
                final sec = (details.localPosition.dx / _pixelsPerSecond)
                    .clamp(0.0, totalDuration);
                widget.onSeekToSeconds(sec);
              },
              child: SizedBox(
                width: math.max(320.0, totalDuration * _pixelsPerSecond),
                child: Stack(
                  children: [
                    // Time ruler markers every 2 seconds
                    for (var sec = 0; sec <= totalDuration.ceil(); sec += 2)
                      Positioned(
                        left: sec * _pixelsPerSecond,
                        top: 0,
                        child: Text(
                          '${sec}s',
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white54,
                          ),
                        ),
                      ),
                    // Caption block bars
                    for (var i = 0; i < state.blocks.length; i++)
                      Positioned(
                        left: state.blocks[i].start * _pixelsPerSecond,
                        width: math.max(
                          24.0,
                          (state.blocks[i].end - state.blocks[i].start) *
                              _pixelsPerSecond,
                        ),
                        top: 22,
                        height: 46,
                        child: GestureDetector(
                          onTap: () {
                            notifier.setActiveBlock(i);
                            widget.onSeekToSeconds(state.blocks[i].start);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: state.activeBlockIndex == i
                                  ? Theme.of(context)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.35)
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: state.activeBlockIndex == i
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.white24,
                              ),
                            ),
                            child: Text(
                              state.blocks[i].plainText,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.rtl,
                              style: const TextStyle(fontSize: 10.5),
                            ),
                          ),
                        ),
                      ),
                    // Live playhead line (scoped ValueListenableBuilder)
                    ValueListenableBuilder<double>(
                      valueListenable: widget.positionListenable,
                      builder: (context, pos, _) {
                        return Positioned(
                          left: pos * _pixelsPerSecond,
                          top: 0,
                          bottom: 0,
                          child: Container(
                            width: 2,
                            color: const Color(0xFFFFD600),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (selectedBlock != null && selectedIdx != null) ...[
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Selected Block #${selectedIdx + 1}: '
                    '${selectedBlock.start.toStringAsFixed(2)}s → ${selectedBlock.end.toStringAsFixed(2)}s',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      OutlinedButton(
                        onPressed: () => notifier.updateBlockTiming(
                          selectedIdx,
                          selectedBlock.start - 0.15,
                          selectedBlock.end,
                        ),
                        child: const Text('Start -0.15s'),
                      ),
                      OutlinedButton(
                        onPressed: () => notifier.updateBlockTiming(
                          selectedIdx,
                          selectedBlock.start + 0.15,
                          selectedBlock.end,
                        ),
                        child: const Text('Start +0.15s'),
                      ),
                      OutlinedButton(
                        onPressed: () => notifier.updateBlockTiming(
                          selectedIdx,
                          selectedBlock.start,
                          selectedBlock.end + 0.15,
                        ),
                        child: const Text('End +0.15s'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              l10n.silenceSuggestions,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            FilledButton.tonalIcon(
              onPressed: state.isScanningSilences ? null : notifier.scanSilences,
              icon: state.isScanningSilences
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.graphic_eq, size: 16),
              label: Text(l10n.detectSilences),
            ),
          ],
        ),
        if (state.silenceSuggestions.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: state.silenceSuggestions.map((seg) {
              return ActionChip(
                label: Text(
                  '${seg.start.toStringAsFixed(1)}s–${seg.end.toStringAsFixed(1)}s (${seg.duration.toStringAsFixed(1)}s)',
                  style: const TextStyle(fontSize: 11),
                ),
                onPressed: () => widget.onSeekToSeconds(seg.start),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}
