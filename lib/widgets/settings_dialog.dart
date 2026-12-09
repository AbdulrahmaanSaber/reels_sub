import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/providers/settings_provider.dart';

class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key});

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  late final TextEditingController _groqController;
  late final TextEditingController _geminiController;
  late bool _geminiAutoFix;
  bool _obscureGroq = true;
  bool _obscureGemini = true;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _groqController = TextEditingController(text: settings.groqApiKey);
    _geminiController = TextEditingController(text: settings.geminiApiKey);
    _geminiAutoFix = settings.geminiAutoFixEnabled;
  }

  @override
  void dispose() {
    _groqController.dispose();
    _geminiController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await ref.read(settingsProvider.notifier).saveSettings(
          groqApiKey: _groqController.text,
          geminiApiKey: _geminiController.text,
          geminiAutoFixEnabled: _geminiAutoFix,
        );
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1A1A24),
      title: const Text(
        'API & Dialect Settings',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _groqController,
              obscureText: _obscureGroq,
              decoration: InputDecoration(
                labelText: 'Groq API Key',
                hintText: 'gsk_...',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureGroq ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscureGroq = !_obscureGroq),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _geminiController,
              obscureText: _obscureGemini,
              decoration: InputDecoration(
                labelText: 'Gemini API Key (Optional)',
                hintText: 'AIza...',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureGemini ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () =>
                      setState(() => _obscureGemini = !_obscureGemini),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Auto-fix Egyptian Arabic with Gemini Flash',
                style: TextStyle(fontSize: 14),
              ),
              subtitle: const Text(
                'Fixes colloquial spelling, weights & prices without shifting timestamps',
                style: TextStyle(fontSize: 12, color: Colors.white60),
              ),
              value: _geminiAutoFix,
              onChanged: (v) => setState(() => _geminiAutoFix = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
