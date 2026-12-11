import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/widgets/color_picker_dialog.dart';

class StyleTab extends ConsumerWidget {
  const StyleTab({super.key});

  static const List<int> _textSwatches = [
    0xFFFF7A00, // Commercial Orange
    0xFFFFFFFF, // White
    0xFFFFD600, // Yellow
    0xFFFF1414, // Reels Red
  ];

  static const List<int> _outlineSwatches = [
    0xFFFFFFFF, // White
    0xFF000000, // Black
    0xFF1E1E2E, // Dark Slate
    0xFFB00020, // Deep Red
  ];

  static const List<int> _highlightSwatches = [
    0xFFFFD600, // Gold Yellow
    0xFFFF8C00, // Deep Orange
    0xFFFF0000, // Punch Red
    0xFF00E676, // Lime Green
  ];

  static const List<int> _boxSwatches = [
    0xCC000000,
    0xE6141428,
    0xCCB00020,
    0xCCFFFFFF,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final style = ref.watch(editorProvider.select((s) => s.style));
    final notifier = ref.read(editorProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text(
          l10n.arabicFont,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: SubtitleFont.values.map((font) {
            final selected = style.font == font;
            return ChoiceChip(
              label: Text(
                font.displayName,
                style: TextStyle(
                  fontFamily: font.fontFamily,
                  fontWeight: FontWeight.w700,
                ),
              ),
              selected: selected,
              onSelected: (_) => notifier.updateStyle(
                style.copyWith(font: font),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        _SliderRow(
          label: l10n.fontSize,
          valueLabel: '${style.fontSize.round()}',
          min: 36,
          max: 120,
          value: style.fontSize,
          onChanged: (v) => notifier.updateStyle(
            style.copyWith(fontSize: v),
            recordHistory: false,
          ),
        ),
        const SizedBox(height: 8),
        _ColorSwatchRow(
          label: l10n.textColor,
          colors: _textSwatches,
          selectedArgb: style.textColorArgb,
          onSelect: (argb) =>
              notifier.updateStyle(style.copyWith(textColorArgb: argb)),
          onOpenPalette: () async {
            final picked = await showColorPickerDialog(
              context,
              title: l10n.textColor,
              initialArgb: style.textColorArgb,
            );
            if (picked != null) {
              notifier.updateStyle(style.copyWith(textColorArgb: picked));
            }
          },
        ),
        const SizedBox(height: 12),
        _ColorSwatchRow(
          label: l10n.outlineColor,
          colors: _outlineSwatches,
          selectedArgb: style.outlineColorArgb,
          onSelect: (argb) =>
              notifier.updateStyle(style.copyWith(outlineColorArgb: argb)),
          onOpenPalette: () async {
            final picked = await showColorPickerDialog(
              context,
              title: l10n.outlineColor,
              initialArgb: style.outlineColorArgb,
            );
            if (picked != null) {
              notifier.updateStyle(style.copyWith(outlineColorArgb: picked));
            }
          },
        ),
        if (style.templateType == TemplateType.boxHighlight) ...[
          const SizedBox(height: 12),
          _ColorSwatchRow(
            label: l10n.boxColor,
            colors: _boxSwatches,
            selectedArgb: style.boxColorArgb,
            onSelect: (argb) =>
                notifier.updateStyle(style.copyWith(boxColorArgb: argb)),
            onOpenPalette: () async {
              final picked = await showColorPickerDialog(
                context,
                title: l10n.boxColor,
                initialArgb: style.boxColorArgb,
                showAlpha: true,
              );
              if (picked != null) {
                notifier.updateStyle(style.copyWith(boxColorArgb: picked));
              }
            },
          ),
        ],
        const SizedBox(height: 8),
        _SliderRow(
          label: style.templateType == TemplateType.boxHighlight
              ? 'Box Padding'
              : l10n.outlineThickness,
          valueLabel: style.outlineThickness.toStringAsFixed(1),
          min: 0,
          max: 12,
          value: style.outlineThickness,
          onChanged: (v) => notifier.updateStyle(
            style.copyWith(outlineThickness: v),
            recordHistory: false,
          ),
        ),
        _SliderRow(
          label: l10n.isArabic ? 'عمق الظل' : 'Shadow Depth',
          valueLabel: style.shadowDepth.toStringAsFixed(1),
          min: 0,
          max: 8,
          value: style.shadowDepth,
          onChanged: (v) => notifier.updateStyle(
            style.copyWith(shadowDepth: v),
            recordHistory: false,
          ),
        ),
        if (style.templateType == TemplateType.focusFade)
          _SliderRow(
            label: l10n.isArabic
                ? 'شفافية الكلمات غير النشطة'
                : 'Inactive Word Opacity',
            valueLabel: '${(style.inactiveOpacity * 100).round()}%',
            min: 0.15,
            max: 0.90,
            value: style.inactiveOpacity,
            onChanged: (v) => notifier.updateStyle(
              style.copyWith(inactiveOpacity: v),
              recordHistory: false,
            ),
          ),
        const SizedBox(height: 8),
        _ColorSwatchRow(
          label: l10n.highlightColor,
          colors: _highlightSwatches,
          selectedArgb: style.highlightColorArgb,
          onSelect: (argb) =>
              notifier.updateStyle(style.copyWith(highlightColorArgb: argb)),
          onOpenPalette: () async {
            final picked = await showColorPickerDialog(
              context,
              title: l10n.highlightColor,
              initialArgb: style.highlightColorArgb,
            );
            if (picked != null) {
              notifier.updateStyle(style.copyWith(highlightColorArgb: picked));
            }
          },
        ),
        const SizedBox(height: 12),
        Text(
          l10n.highlightStrength,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: EmphasisLevel.values.map((lvl) {
            return ChoiceChip(
              label: Text(l10n.isArabic ? lvl.labelAr : lvl.labelEn),
              selected: style.emphasisLevel == lvl,
              onSelected: (_) => notifier.updateStyle(
                style.copyWith(emphasisLevel: lvl),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.numeralStyle,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: NumeralStyle.values.map((ns) {
            return ChoiceChip(
              label: Text(l10n.isArabic ? ns.labelAr : ns.labelEn),
              selected: style.numeralStyle == ns,
              onSelected: (_) => notifier.updateStyle(
                style.copyWith(numeralStyle: ns),
              ),
            );
          }).toList(),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.tiltRotation, style: const TextStyle(fontSize: 13.5)),
          subtitle: Text(
            style.enableRotation
                ? '±${style.rotationMaxDeg.toStringAsFixed(1)}° deterministic'
                : '0°',
            style: const TextStyle(fontSize: 11.5),
          ),
          value: style.enableRotation,
          onChanged: (v) => notifier.updateStyle(
            style.copyWith(enableRotation: v),
          ),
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
            Text(label, style: const TextStyle(fontSize: 13)),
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
    required this.onOpenPalette,
  });

  final String label;
  final List<int> colors;
  final int selectedArgb;
  final ValueChanged<int> onSelect;
  final VoidCallback onOpenPalette;

  @override
  Widget build(BuildContext context) {
    final isCustomColor = !colors.contains(selectedArgb);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(fontSize: 13)),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ...colors.map((argb) {
              final isSelected = argb == selectedArgb;
              return GestureDetector(
                onTap: () => onSelect(argb),
                child: Container(
                  margin: const EdgeInsets.only(left: 7),
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Color(argb),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : Colors.white38,
                      width: isSelected ? 3.0 : 1.2,
                    ),
                  ),
                ),
              );
            }),
            GestureDetector(
              onTap: onOpenPalette,
              child: Container(
                margin: const EdgeInsets.only(left: 7),
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: isCustomColor
                      ? null
                      : const SweepGradient(
                          colors: [
                            Color(0xFFFF1744),
                            Color(0xFFFFEA00),
                            Color(0xFF00E676),
                            Color(0xFF00E5FF),
                            Color(0xFF7C5CFF),
                            Color(0xFFFF1744),
                          ],
                        ),
                  color: isCustomColor ? Color(selectedArgb) : null,
                  border: Border.all(
                    color: isCustomColor
                        ? Theme.of(context).colorScheme.primary
                        : Colors.white54,
                    width: isCustomColor ? 3.0 : 1.2,
                  ),
                ),
                child: Icon(
                  Icons.palette,
                  size: 14,
                  color: isCustomColor &&
                          ThemeData.estimateBrightnessForColor(
                                Color(selectedArgb),
                              ) ==
                              Brightness.light
                      ? Colors.black87
                      : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
