import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/providers/editor_provider.dart';

class StyleTab extends ConsumerWidget {
  const StyleTab({super.key});

  static const List<int> _textSwatches = [
    0xFFFF1414, // Reels Red
    0xFFFFFFFF, // White
    0xFFFFD600, // Yellow
    0xFF000000, // Black
  ];

  static const List<int> _outlineSwatches = [
    0xFFFFFFFF, // White
    0xFF000000, // Black
    0xFF1E1E2E, // Dark Slate
    0xFFB00020, // Deep Red
  ];

  static const List<int> _highlightSwatches = [
    0xFFFF0000, // Punch Red
    0xFFFFD600, // Gold Yellow
    0xFF00E5FF, // Cyan
    0xFF00E676, // Lime Green
    0xFFFFFFFF, // White
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(editorProvider.select((s) => s.style));
    final notifier = ref.read(editorProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'Quick Presets',
          style: TextStyle(fontSize: 13, color: Colors.white70),
        ),
        const SizedBox(height: 8),
        Row(
          children: SubtitleStylePreset.values.map((preset) {
            final isActive = style.textColorArgb == preset.textColorArgb &&
                style.outlineColorArgb == preset.outlineColorArgb &&
                style.font == preset.font;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ActionChip(
                  backgroundColor: isActive
                      ? const Color(0xFF2D254D)
                      : const Color(0xFF1A1A24),
                  side: BorderSide(
                    color:
                        isActive ? const Color(0xFF7C5CFF) : Colors.white12,
                  ),
                  label: SizedBox(
                    width: double.infinity,
                    child: Text(
                      preset.label,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  onPressed: () =>
                      notifier.updateStyle(style.applyPreset(preset)),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        const Text(
          'Arabic Bold Font',
          style: TextStyle(fontSize: 13, color: Colors.white70),
        ),
        const SizedBox(height: 8),
        Row(
          children: SubtitleFont.values.map((font) {
            final selected = style.font == font;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: SizedBox(
                    width: double.infinity,
                    child: Text(
                      font.displayName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: font.fontFamily,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  selected: selected,
                  onSelected: (_) => notifier.updateStyle(
                    style.copyWith(font: font),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        _SliderRow(
          label: 'Font Size',
          valueLabel: '${style.fontSize.round()}',
          min: 36,
          max: 120,
          value: style.fontSize,
          onChanged: (v) => notifier.updateStyle(style.copyWith(fontSize: v)),
        ),
        const SizedBox(height: 8),
        _ColorSwatchRow(
          label: 'Text Color',
          colors: _textSwatches,
          selectedArgb: style.textColorArgb,
          onSelect: (argb) =>
              notifier.updateStyle(style.copyWith(textColorArgb: argb)),
        ),
        const SizedBox(height: 12),
        _ColorSwatchRow(
          label: 'Outline Color',
          colors: _outlineSwatches,
          selectedArgb: style.outlineColorArgb,
          onSelect: (argb) =>
              notifier.updateStyle(style.copyWith(outlineColorArgb: argb)),
        ),
        const SizedBox(height: 8),
        _SliderRow(
          label: 'Outline Thickness',
          valueLabel: style.outlineThickness.toStringAsFixed(1),
          min: 0,
          max: 12,
          value: style.outlineThickness,
          onChanged: (v) =>
              notifier.updateStyle(style.copyWith(outlineThickness: v)),
        ),
        const SizedBox(height: 8),
        _ColorSwatchRow(
          label: 'Highlight Color (Offers & Numbers)',
          colors: _highlightSwatches,
          selectedArgb: style.highlightColorArgb,
          onSelect: (argb) =>
              notifier.updateStyle(style.copyWith(highlightColorArgb: argb)),
        ),
      ],
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.label,
    required this.valueLabel,
    required this.min,
    required this.max,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double min;
  final double max;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 13, color: Colors.white70)),
            Text(
              valueLabel,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ],
        ),
        Slider(
          min: min,
          max: max,
          value: value.clamp(min, max),
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _ColorSwatchRow extends StatelessWidget {
  const _ColorSwatchRow({
    required this.label,
    required this.colors,
    required this.selectedArgb,
    required this.onSelect,
  });

  final String label;
  final List<int> colors;
  final int selectedArgb;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: colors.map((argb) {
            final isSelected = argb == selectedArgb;
            return GestureDetector(
              onTap: () => onSelect(argb),
              child: Container(
                margin: const EdgeInsets.only(left: 8),
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: Color(argb),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF7C5CFF)
                        : Colors.white38,
                    width: isSelected ? 3.0 : 1.2,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}
