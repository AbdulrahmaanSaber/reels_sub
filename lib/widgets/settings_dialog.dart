import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/services/gemini_proofread_service.dart';
import 'package:reels_sub/services/settings_service.dart';

class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key});

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  late final TextEditingController _groqController;
  late final TextEditingController _geminiController;
  late final TextEditingController _geminiModelController;

  late TranscriptionMode _mode;
  late bool _geminiAutoFix;
  late bool _geminiSendAudio;
  late String _offlineModelId;

  bool _obscureGroq = true;
  bool _obscureGemini = true;
  bool _isFetchingModels = false;
  String? _modelsStatus;
  List<String> _fetchedModels = const [
    SettingsService.defaultGeminiModel,
    'gemini-3.6-flash',
    'gemini-3.5-flash',
    'gemini-3.1-flash-lite',
    'gemini-flash-lite-latest',
  ];

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    _mode = settings.mode;
    _groqController = TextEditingController(text: settings.groqApiKey);
    _geminiController = TextEditingController(text: settings.geminiApiKey);
    _geminiModelController = TextEditingController(text: settings.geminiModel);
    _geminiAutoFix = settings.geminiAutoFixEnabled;
    _geminiSendAudio = settings.geminiSendAudio;
    _offlineModelId = settings.offlineModelId;

    if (!_fetchedModels.contains(settings.geminiModel)) {
      _fetchedModels = [settings.geminiModel, ..._fetchedModels];
    }

    Future.microtask(
      () => ref.read(editorProvider.notifier).refreshDownloadedModels(),
    );
  }

  @override
  void dispose() {
    _groqController.dispose();
    _geminiController.dispose();
    _geminiModelController.dispose();
    super.dispose();
  }

  Future<void> _fetchGeminiModels() async {
    final key = _geminiController.text.trim();
    if (key.isEmpty) {
      setState(() => _modelsStatus = 'Enter your Gemini API Key first.');
      return;
    }

    setState(() {
      _isFetchingModels = true;
      _modelsStatus = 'Fetching live models from Google AI...';
    });

    try {
      final models = await GeminiProofreadService().fetchAvailableModels(
        apiKey: key,
      );
      if (!mounted) return;
      if (models.isEmpty) {
        setState(() {
          _isFetchingModels = false;
          _modelsStatus = 'No generateContent Gemini models returned.';
        });
        return;
      }

      final current = _geminiModelController.text.trim();
      final nextSelected =
          models.contains(current) ? current : models.first;
      setState(() {
        _fetchedModels = models;
        _geminiModelController.text = nextSelected;
        _isFetchingModels = false;
        _modelsStatus = 'Loaded ${models.length} active Gemini models.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isFetchingModels = false;
        _modelsStatus = 'Fetch failed: $e';
      });
    }
  }

  Future<void> _save() async {
    await ref.read(settingsProvider.notifier).saveSettings(
          mode: _mode,
          groqApiKey: _groqController.text,
          geminiApiKey: _geminiController.text,
          geminiAutoFixEnabled: _geminiAutoFix,
          geminiModel: _geminiModelController.text,
          geminiSendAudio: _geminiSendAudio,
          offlineModelId: _offlineModelId,
        );
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final editorState = ref.watch(editorProvider);
    final editorNotifier = ref.read(editorProvider.notifier);

    return AlertDialog(
      backgroundColor: const Color(0xFF1A1A24),
      title: const Text(
        'Engine & Model Settings',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
      ),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<TranscriptionMode>(
                segments: const [
                  ButtonSegment(
                    value: TranscriptionMode.online,
                    icon: Icon(Icons.cloud_outlined, size: 18),
                    label: Text('Online'),
                  ),
                  ButtonSegment(
                    value: TranscriptionMode.offline,
                    icon: Icon(Icons.offline_bolt_outlined, size: 18),
                    label: Text('Offline'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) {
                  setState(() => _mode = selection.first);
                },
              ),
              const SizedBox(height: 14),
              if (_mode == TranscriptionMode.online) ...[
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
                      onPressed: () =>
                          setState(() => _obscureGroq = !_obscureGroq),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _geminiController,
                  obscureText: _obscureGemini,
                  decoration: InputDecoration(
                    labelText: 'Gemini API Key (Optional)',
                    hintText: 'AIza...',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureGemini
                            ? Icons.visibility
                            : Icons.visibility_off,
                      ),
                      onPressed: () =>
                          setState(() => _obscureGemini = !_obscureGemini),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _fetchedModels.contains(
                          _geminiModelController.text.trim(),
                        )
                            ? _geminiModelController.text.trim()
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Pick Gemini Model',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: _fetchedModels
                            .map(
                              (m) => DropdownMenuItem(
                                value: m,
                                child: Text(
                                  m,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _geminiModelController.text = v);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      tooltip: 'Fetch live Gemini models',
                      onPressed: _isFetchingModels ? null : _fetchGeminiModels,
                      icon: _isFetchingModels
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _geminiModelController,
                  decoration: const InputDecoration(
                    labelText: 'Or type custom Gemini Model ID',
                    hintText: 'e.g. gemini-3.5-flash-lite',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (_modelsStatus != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _modelsStatus!,
                    style: const TextStyle(fontSize: 11, color: Colors.white70),
                  ),
                ],
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Auto-fix Egyptian Arabic with Gemini',
                    style: TextStyle(fontSize: 13.5),
                  ),
                  subtitle: const Text(
                    'Auto-heals if a model returns 404',
                    style: TextStyle(fontSize: 11.5, color: Colors.white60),
                  ),
                  value: _geminiAutoFix,
                  onChanged: (v) => setState(() => _geminiAutoFix = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Send audio directly to Gemini',
                    style: TextStyle(fontSize: 13.5),
                  ),
                  subtitle: const Text(
                    'Helps Gemini hear noisy Egyptian words & prices',
                    style: TextStyle(fontSize: 11.5, color: Colors.white60),
                  ),
                  value: _geminiSendAudio,
                  onChanged: _geminiAutoFix
                      ? (v) => setState(() => _geminiSendAudio = v)
                      : null,
                ),
              ] else ...[
                const Text(
                  'On-Device Whisper Models (100% Offline)',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                  ),
                ),
                const SizedBox(height: 8),
                ...OfflineWhisperModel.values.map((model) {
                  final isDownloaded =
                      editorState.downloadedModels.contains(model);
                  final isDownloading = editorState.downloadingModel == model;
                  final isSelected = _offlineModelId == model.id;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF28204A)
                          : const Color(0xFF12121A),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF7C5CFF)
                            : Colors.white12,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () =>
                                    setState(() => _offlineModelId = model.id),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          isSelected
                                              ? Icons.radio_button_checked
                                              : Icons.radio_button_unchecked,
                                          size: 18,
                                          color: isSelected
                                              ? const Color(0xFFFFD600)
                                              : Colors.white54,
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            model.displayName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                        if (model.isRecommended) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFD600)
                                                  .withValues(alpha: 0.2),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'Best',
                                              style: TextStyle(
                                                fontSize: 10,
                                                color: Color(0xFFFFD600),
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      model.subtitle,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Colors.white60,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (isDownloading)
                              SizedBox(
                                width: 48,
                                child: Text(
                                  '${(editorState.modelDownloadProgress * 100).round()}%',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFFFFD600),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              )
                            else if (isDownloaded)
                              IconButton(
                                tooltip: 'Delete model',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.redAccent,
                                  size: 20,
                                ),
                                onPressed: () =>
                                    editorNotifier.deleteOfflineModel(model),
                              )
                            else
                              FilledButton.tonalIcon(
                                onPressed: editorState.downloadingModel != null
                                    ? null
                                    : () {
                                        setState(
                                          () => _offlineModelId = model.id,
                                        );
                                        editorNotifier
                                            .downloadOfflineModel(model);
                                      },
                                icon: const Icon(Icons.download, size: 16),
                                label: const Text('Get'),
                              ),
                          ],
                        ),
                        if (isDownloading) ...[
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: editorState.modelDownloadProgress > 0
                                ? editorState.modelDownloadProgress
                                : null,
                            minHeight: 5,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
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
