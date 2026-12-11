import 'package:flutter/material.dart';

/// Opens a full custom HSV + Hex + Curated Reels color palette dialog and
/// returns the chosen ARGB color `int`, or `null` if cancelled.
Future<int?> showColorPickerDialog(
  BuildContext context, {
  required String title,
  required int initialArgb,
  bool showAlpha = false,
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _ColorPickerDialog(
      title: title,
      initialArgb: initialArgb,
      showAlpha: showAlpha,
    ),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  const _ColorPickerDialog({
    required this.title,
    required this.initialArgb,
    required this.showAlpha,
  });

  final String title;
  final int initialArgb;
  final bool showAlpha;

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  static const List<int> _paletteColors = [
    0xFFFFFFFF,
    0xFF000000,
    0xFFFF1414,
    0xFFFF3B30,
    0xFFFF6D00,
    0xFFFFD600,
    0xFFFFEA00,
    0xFF00E676,
    0xFF00C853,
    0xFF00E5FF,
    0xFF38BDF8,
    0xFF2979FF,
    0xFF7C5CFF,
    0xFFD500F9,
    0xFFFF4081,
    0xFFE2E8F0,
    0xFF94A3B8,
    0xFF1E293B,
    0xFF7F1D1D,
    0xFF78350F,
    0xFF14532D,
    0xFF1E3A8A,
    0xFF4C1D95,
    0xFF831843,
  ];

  late HSVColor _hsv;
  late double _alpha;
  late TextEditingController _hexController;

  @override
  void initState() {
    super.initState();
    final initial = Color(widget.initialArgb);
    _alpha = widget.showAlpha ? ((widget.initialArgb >> 24) & 0xFF) / 255.0 : 1.0;
    _hsv = HSVColor.fromColor(initial.withValues(alpha: 1.0));
    _hexController = TextEditingController(text: _formatHex(_currentArgb));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  int get _currentArgb {
    final base = _hsv.toColor().withValues(alpha: widget.showAlpha ? _alpha : 1.0);
    return base.toARGB32();
  }

  String _formatHex(int argb) {
    final full = argb.toRadixString(16).padLeft(8, '0').toUpperCase();
    return widget.showAlpha ? '#$full' : '#${full.substring(2)}';
  }

  void _syncHexText() {
    final nextText = _formatHex(_currentArgb);
    if (_hexController.text != nextText) {
      _hexController.text = nextText;
    }
  }

  void _applyHexInput(String raw) {
    final clean = raw.trim().replaceAll('#', '');
    if (clean.length != 6 && clean.length != 8) return;
    final parsed = int.tryParse(clean, radix: 16);
    if (parsed == null) return;
    final argb = clean.length == 6 ? (0xFF000000 | parsed) : parsed;
    final color = Color(argb);
    setState(() {
      _alpha = widget.showAlpha ? ((argb >> 24) & 0xFF) / 255.0 : 1.0;
      _hsv = HSVColor.fromColor(color.withValues(alpha: 1.0));
    });
  }

  void _updateSvFromOffset(Offset localPos, Size size) {
    final sat = (localPos.dx / size.width).clamp(0.0, 1.0);
    final val = (1.0 - (localPos.dy / size.height)).clamp(0.0, 1.0);
    setState(() {
      _hsv = _hsv.withSaturation(sat).withValue(val);
      _syncHexText();
    });
  }

  @override
  Widget build(BuildContext context) {
    final selectedColor = Color(_currentArgb);
    final pureHueColor = HSVColor.fromAHSV(1.0, _hsv.hue, 1.0, 1.0).toColor();

    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 310,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 2D Saturation / Value square
              LayoutBuilder(
                builder: (context, constraints) {
                  const boxHeight = 148.0;
                  final boxWidth = constraints.maxWidth;
                  return GestureDetector(
                    onPanDown: (d) => _updateSvFromOffset(
                      d.localPosition,
                      Size(boxWidth, boxHeight),
                    ),
                    onPanUpdate: (d) => _updateSvFromOffset(
                      d.localPosition,
                      Size(boxWidth, boxHeight),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        height: boxHeight,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(color: pureHueColor),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [Colors.white, Colors.transparent],
                                ),
                              ),
                            ),
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Colors.black],
                                ),
                              ),
                            ),
                            Positioned(
                              left: (_hsv.saturation * boxWidth - 9)
                                  .clamp(0.0, boxWidth - 18),
                              top: ((1.0 - _hsv.value) * boxHeight - 9)
                                  .clamp(0.0, boxHeight - 18),
                              child: Container(
                                width: 18,
                                height: 18,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: selectedColor,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 2.5,
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Colors.black54,
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              // Rainbow Hue bar
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    height: 14,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFFFF0000),
                          Color(0xFFFFFF00),
                          Color(0xFF00FF00),
                          Color(0xFF00FFFF),
                          Color(0xFF0000FF),
                          Color(0xFFFF00FF),
                          Color(0xFFFF0000),
                        ],
                      ),
                    ),
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 14,
                      activeTrackColor: Colors.transparent,
                      inactiveTrackColor: Colors.transparent,
                      thumbColor: Colors.white,
                    ),
                    child: Slider(
                      min: 0,
                      max: 360,
                      value: _hsv.hue.clamp(0.0, 360.0),
                      onChanged: (h) {
                        setState(() {
                          _hsv = _hsv.withHue(h);
                          _syncHexText();
                        });
                      },
                    ),
                  ),
                ],
              ),
              if (widget.showAlpha) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Text(
                      'Opacity',
                      style: TextStyle(fontSize: 12, color: Colors.white70),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Slider(
                        min: 0.1,
                        max: 1.0,
                        value: _alpha.clamp(0.1, 1.0),
                        onChanged: (a) {
                          setState(() {
                            _alpha = a;
                            _syncHexText();
                          });
                        },
                      ),
                    ),
                    Text(
                      '${(_alpha * 100).round()}%',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              // Preview + Hex input
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: selectedColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white38, width: 1.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _hexController,
                      onChanged: _applyHexInput,
                      decoration: const InputDecoration(
                        labelText: 'Hex',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _paletteColors.map((argb) {
                  final active = (argb & 0x00FFFFFF) == (_currentArgb & 0x00FFFFFF);
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _hsv = HSVColor.fromColor(Color(argb).withValues(alpha: 1.0));
                        _syncHexText();
                      });
                    },
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Color(argb),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: active ? const Color(0xFF7C5CFF) : Colors.white30,
                          width: active ? 2.5 : 1.0,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_currentArgb),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
