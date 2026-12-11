import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/video_filter_config.dart';
import 'package:reels_sub/providers/editor_provider.dart';

class FiltersTab extends ConsumerStatefulWidget {
  const FiltersTab({
    super.key,
    required this.showAdvancedMotionAndColor,
  });

  final bool showAdvancedMotionAndColor;

  @override
  ConsumerState<FiltersTab> createState() => _FiltersTabState();
}

class _FiltersTabState extends ConsumerState<FiltersTab> {
  bool _advancedExpanded = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filter = ref.watch(editorProvider.select((s) => s.videoFilter));
    final notifier = ref.read(editorProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text(
          l10n.videoFilters,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: VideoFilterPreset.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final preset = VideoFilterPreset.values[index];
              final selected = filter.preset == preset;
              return InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  notifier.updateVideoFilter(
                    filter.copyWith(
                      preset: preset,
                      intensity: preset == VideoFilterPreset.original
                          ? 0.0
                          : (filter.intensity <= 0.05 ? 0.85 : filter.intensity),
                    ),
                  );
                },
                child: Container(
                  width: 112,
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
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: _swatchForPreset(preset),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        l10n.isArabic ? preset.labelAr : preset.labelEn,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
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
        if (filter.preset != VideoFilterPreset.original)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        l10n.filterIntensity,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${(filter.intensity * 100).round()}%',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  Slider(
                    min: 0.0,
                    max: 1.0,
                    value: filter.intensity.clamp(0.0, 1.0),
                    onChanged: (v) => notifier.updateVideoFilter(
                      filter.copyWith(intensity: v),
                      recordHistory: false,
                    ),
                    onChangeEnd: (v) => notifier.updateVideoFilter(
                      filter.copyWith(intensity: v),
                      recordHistory: true,
                    ),
                  ),
                  Text(
                    filter.preset.subtitleAr,
                    style: const TextStyle(fontSize: 11.5, color: Colors.white60),
                  ),
                ],
              ),
            ),
          ),
        if (widget.showAdvancedMotionAndColor) ...[
          const SizedBox(height: 10),
          Text(
            l10n.motionEffects,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: VideoMotionEffect.values.map((m) {
              return ChoiceChip(
                label: Text(l10n.isArabic ? m.labelAr : m.labelEn),
                selected: filter.motionEffect == m,
                onSelected: (_) => notifier.updateVideoFilter(
                  filter.copyWith(motionEffect: m),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          ExpansionTile(
            initiallyExpanded: _advancedExpanded,
            onExpansionChanged: (v) => setState(() => _advancedExpanded = v),
            title: Text(
              l10n.advancedColorControls,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            children: [
              _OffsetSlider(
                label: 'Brightness',
                value: filter.brightnessOffset,
                min: -0.25,
                max: 0.25,
                onChanged: (v) => notifier.updateVideoFilter(
                  filter.copyWith(brightnessOffset: v),
                  recordHistory: false,
                ),
              ),
              _OffsetSlider(
                label: 'Contrast',
                value: filter.contrastOffset,
                min: -0.25,
                max: 0.25,
                onChanged: (v) => notifier.updateVideoFilter(
                  filter.copyWith(contrastOffset: v),
                  recordHistory: false,
                ),
              ),
              _OffsetSlider(
                label: 'Saturation',
                value: filter.saturationOffset,
                min: -0.35,
                max: 0.45,
                onChanged: (v) => notifier.updateVideoFilter(
                  filter.copyWith(saturationOffset: v),
                  recordHistory: false,
                ),
              ),
              _OffsetSlider(
                label: 'Warmth',
                value: filter.warmthOffset,
                min: -0.15,
                max: 0.15,
                onChanged: (v) => notifier.updateVideoFilter(
                  filter.copyWith(warmthOffset: v),
                  recordHistory: false,
                ),
              ),
              _OffsetSlider(
                label: 'Sharpness',
                value: filter.sharpnessOffset,
                min: 0.0,
                max: 0.8,
                onChanged: (v) => notifier.updateVideoFilter(
                  filter.copyWith(sharpnessOffset: v),
                  recordHistory: false,
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => notifier.updateVideoFilter(
                    VideoFilterConfig(
                      preset: filter.preset,
                      intensity: filter.intensity,
                    ),
                  ),
                  child: const Text('Reset Fine Tuning'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  List<Color> _swatchForPreset(VideoFilterPreset p) {
    switch (p) {
      case VideoFilterPreset.original:
        return [Colors.grey, Colors.blueGrey];
      case VideoFilterPreset.vibrantShop:
        return [const Color(0xFFFF7A00), const Color(0xFF00E676)];
      case VideoFilterPreset.warmFresh:
        return [const Color(0xFFFF9E44), const Color(0xFFFFD600)];
      case VideoFilterPreset.naturalClean:
        return [const Color(0xFF38BDF8), Colors.white];
      case VideoFilterPreset.outdoorClarity:
        return [const Color(0xFF00E5FF), const Color(0xFF3B82F6)];
      case VideoFilterPreset.cinematicWarm:
        return [const Color(0xFFB45309), const Color(0xFF1F2937)];
      case VideoFilterPreset.lowLightBoost:
        return [const Color(0xFFA78BFA), const Color(0xFFFDE047)];
    }
  }
}

class _OffsetSlider extends StatelessWidget {
  const _OffsetSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(label, style: const TextStyle(fontSize: 12)),
        ),
        Expanded(
          child: Slider(
            min: min,
            max: max,
            value: value.clamp(min, max),
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 42,
          child: Text(
            value.toStringAsFixed(2),
            style: const TextStyle(fontSize: 11),
          ),
        ),
      ],
    );
  }
}
