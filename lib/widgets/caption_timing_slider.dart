import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/caption_block.dart';

/// Contextual zoom window around the active caption block so RangeSlider
/// dragging retains ~20-50ms precision even in multi-minute videos.
enum TimingWindowMode {
  tight(paddingSeconds: 2.5, labelEn: '±2.5s', labelAr: '±2.5ث'),
  medium(paddingSeconds: 7.0, labelEn: '±7s', labelAr: '±7ث'),
  full(paddingSeconds: 0.0, labelEn: 'Full', labelAr: 'الكل');

  const TimingWindowMode({
    required this.paddingSeconds,
    required this.labelEn,
    required this.labelAr,
  });

  final double paddingSeconds;
  final String labelEn;
  final String labelAr;
}

/// Intuitive dual-handle start/end timing slider for the currently selected
/// [CaptionBlock], accessible directly from TextEditorTab (Quick & Pro modes)
/// and TimelineTab.
class CaptionTimingSlider extends StatefulWidget {
  const CaptionTimingSlider({
    super.key,
    required this.block,
    required this.blockIndex,
    required this.totalVideoDuration,
    required this.minBound,
    required this.maxBound,
    required this.onBeginChange,
    required this.onTimingChanged,
    required this.onEndChange,
    required this.onResetTiming,
    this.onPlayBlockRange,
  });

  final CaptionBlock block;
  final int blockIndex;
  final double totalVideoDuration;
  final double minBound;
  final double maxBound;
  final VoidCallback onBeginChange;
  final void Function(double newStart, double newEnd, {required bool changedStart})
      onTimingChanged;
  final VoidCallback onEndChange;
  final VoidCallback onResetTiming;
  final void Function(double start, double end)? onPlayBlockRange;

  @override
  State<CaptionTimingSlider> createState() => _CaptionTimingSliderState();
}

class _CaptionTimingSliderState extends State<CaptionTimingSlider> {
  TimingWindowMode _windowMode = TimingWindowMode.tight;
  double? _lastDraggedStart;
  double? _lastDraggedEnd;

  @override
  void didUpdateWidget(covariant CaptionTimingSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.block.id != widget.block.id) {
      _lastDraggedStart = null;
      _lastDraggedEnd = null;
    }
  }

  ({double windowStart, double windowEnd}) _computeWindow() {
    final safeTotal = math.max(
      widget.totalVideoDuration,
      math.max(widget.block.end + 1.0, 2.0),
    );
    if (_windowMode == TimingWindowMode.full) {
      return (windowStart: 0.0, windowEnd: safeTotal);
    }
    final pad = _windowMode.paddingSeconds;
    var wStart = math.max(0.0, widget.block.start - pad);
    var wEnd = math.min(safeTotal, widget.block.end + pad);
    if (wStart < widget.minBound) {
      wStart = math.max(0.0, widget.minBound - 0.5);
    }
    if (wEnd < widget.block.end + 0.5) {
      wEnd = math.min(safeTotal, widget.block.end + 0.5);
    }
    if (wEnd - wStart < 1.0) {
      wEnd = math.min(safeTotal, wStart + 1.0);
      wStart = math.max(0.0, wEnd - 1.0);
    }
    return (windowStart: wStart, windowEnd: wEnd);
  }

  String _fmtPrecise(double sec) {
    final safe = sec < 0 ? 0.0 : sec;
    final mins = safe ~/ 60;
    final rem = safe - mins * 60;
    return '${mins.toString().padLeft(2, '0')}:'
        '${rem.toStringAsFixed(2).padLeft(5, '0')}';
  }

  void _applyValues(double nextStart, double nextEnd, {required bool changedStart}) {
    final minAllowed = widget.minBound;
    final maxAllowed = math.max(minAllowed + 0.25, widget.maxBound);
    var s = nextStart.clamp(minAllowed, maxAllowed - 0.20);
    var e = nextEnd.clamp(s + 0.20, maxAllowed);
    if (changedStart && (e - s) < 0.20) {
      s = math.max(minAllowed, e - 0.20);
    }
    _lastDraggedStart = s;
    _lastDraggedEnd = e;
    widget.onTimingChanged(s, e, changedStart: changedStart);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final win = _computeWindow();
    final span = math.max(0.25, win.windowEnd - win.windowStart);
    final divisions = (span / 0.02).round().clamp(20, 500);

    final curStart = widget.block.start.clamp(win.windowStart, win.windowEnd);
    final curEnd = math.max(
      curStart + 0.20 <= win.windowEnd ? curStart + 0.20 : curStart,
      widget.block.end.clamp(win.windowStart, win.windowEnd),
    );
    final duration = (widget.block.end - widget.block.start).clamp(0.0, 9999.0);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: cs.primary.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header: block badge, play button, zoom chips, reset
          Row(
            children: [
              Icon(Icons.tune, size: 15, color: cs.primary),
              const SizedBox(width: 5),
              Text(
                '${l10n.captionTiming} #${widget.blockIndex + 1}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const Spacer(),
              for (final mode in TimingWindowMode.values)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    labelStyle: const TextStyle(fontSize: 10),
                    label: Text(l10n.isArabic ? mode.labelAr : mode.labelEn),
                    selected: _windowMode == mode,
                    onSelected: (_) => setState(() => _windowMode = mode),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          // Exact Start / Duration / End readout row
          Row(
            children: [
              Expanded(
                child: _TimestampBadge(
                  label: l10n.captionStart,
                  value: _fmtPrecise(widget.block.start),
                  accent: cs.primary,
                ),
              ),
              const SizedBox(width: 6),
              _TimestampBadge(
                label: l10n.captionDuration,
                value: '${duration.toStringAsFixed(2)}${l10n.secondsShort}',
                accent: cs.secondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _TimestampBadge(
                  label: l10n.captionEnd,
                  value: _fmtPrecise(widget.block.end),
                  accent: cs.primary,
                ),
              ),
              if (widget.onPlayBlockRange != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: l10n.playCaption,
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    Icons.play_circle_fill_rounded,
                    size: 24,
                    color: cs.primary,
                  ),
                  onPressed: () => widget.onPlayBlockRange!(
                    widget.block.start,
                    widget.block.end,
                  ),
                ),
              ],
              IconButton(
                tooltip: l10n.resetTiming,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.restart_alt, size: 19),
                onPressed: widget.block.hasManualTimingOverride
                    ? widget.onResetTiming
                    : null,
              ),
            ],
          ),
          // Dual-handle start/end RangeSlider
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              rangeThumbShape:
                  const RoundRangeSliderThumbShape(enabledThumbRadius: 9),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              showValueIndicator: ShowValueIndicator.onDrag,
            ),
            child: RangeSlider(
              min: win.windowStart,
              max: win.windowEnd,
              divisions: divisions,
              values: RangeValues(curStart, curEnd),
              labels: RangeLabels(
                _fmtPrecise(curStart),
                _fmtPrecise(curEnd),
              ),
              onChangeStart: (values) {
                _lastDraggedStart = values.start;
                _lastDraggedEnd = values.end;
                widget.onBeginChange();
              },
              onChanged: (values) {
                final prevS = _lastDraggedStart ?? curStart;
                final prevE = _lastDraggedEnd ?? curEnd;
                final startDelta = (values.start - prevS).abs();
                final endDelta = (values.end - prevE).abs();
                final changedStart = startDelta >= endDelta;
                _applyValues(
                  values.start,
                  values.end,
                  changedStart: changedStart,
                );
              },
              onChangeEnd: (_) {
                _lastDraggedStart = null;
                _lastDraggedEnd = null;
                widget.onEndChange();
              },
            ),
          ),
          // Quick 50ms nudge row for sub-frame tweaks
          Row(
            children: [
              _NudgeButton(
                label: l10n.isArabic ? '-50ms بداية' : 'Start -50ms',
                onTap: () {
                  widget.onBeginChange();
                  _applyValues(
                    widget.block.start - 0.05,
                    widget.block.end,
                    changedStart: true,
                  );
                  widget.onEndChange();
                },
              ),
              const SizedBox(width: 4),
              _NudgeButton(
                label: l10n.isArabic ? '+50ms بداية' : 'Start +50ms',
                onTap: () {
                  widget.onBeginChange();
                  _applyValues(
                    widget.block.start + 0.05,
                    widget.block.end,
                    changedStart: true,
                  );
                  widget.onEndChange();
                },
              ),
              const Spacer(),
              _NudgeButton(
                label: l10n.isArabic ? '-50ms نهاية' : 'End -50ms',
                onTap: () {
                  widget.onBeginChange();
                  _applyValues(
                    widget.block.start,
                    widget.block.end - 0.05,
                    changedStart: false,
                  );
                  widget.onEndChange();
                },
              ),
              const SizedBox(width: 4),
              _NudgeButton(
                label: l10n.isArabic ? '+50ms نهاية' : 'End +50ms',
                onTap: () {
                  widget.onBeginChange();
                  _applyValues(
                    widget.block.start,
                    widget.block.end + 0.05,
                    changedStart: false,
                  );
                  widget.onEndChange();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TimestampBadge extends StatelessWidget {
  const _TimestampBadge({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: cs.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            '$label: ',
            style: TextStyle(
              fontSize: 10,
              color: cs.onSurface.withValues(alpha: 0.65),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _NudgeButton extends StatelessWidget {
  const _NudgeButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
