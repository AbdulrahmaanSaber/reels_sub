import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/l10n/app_localizations.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/providers/editor_provider.dart';
import 'package:reels_sub/providers/settings_provider.dart';
import 'package:reels_sub/services/gemini_proofread_service.dart';
import 'package:reels_sub/services/settings_service.dart';
import 'package:reels_sub/widgets/brand_kit_manager_sheet.dart';
import 'package:reels_sub/widgets/personal_dictionary_sheet.dart';
import 'package:reels_sub/widgets/pipeline_inspector_sheet.dart';

class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key});

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  late final TextEditingController _groqController;
  late final TextEditingController _geminiController;
  late final TextEditingController _geminiModelController;
  late final TextEditingController _geminiFallbackController;

  late ProcessingPreset _processingPreset;
  late AppLanguage _language;
  late AppThemePreference _themePref;
  late bool _geminiAutoFix;
  late bool _geminiAutoFallback;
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
    _processingPreset = settings.processingPreset;
    _language = settings.language;
    _themePref = settings.themePreference;
    _groqController = TextEditingController(text: settings.groqApiKey);
    _geminiController = TextEditingController(text: settings.geminiApiKey);
    _geminiModelController = TextEditingController(text: settings.geminiModel);
    _geminiFallbackController = TextEditingController(
      text: settings.geminiFallbackModels.join(', '),
    );
    _geminiAutoFix = settings.geminiAutoFixEnabled;
    _geminiAutoFallback = settings.geminiAutoFallbackEnabled;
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
    _geminiFallbackController.dispose();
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
      final nextSelected = models.contains(current) ? current : models.first;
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
    final parsedFallback = _geminiFallbackController.text
        .split(RegExp(r'[\n,]+'))
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty)
        .toList(growable: false);

    await ref.read(settingsProvider.notifier).saveSettings(
          processingPreset: _processingPreset,
          mode: _processingPreset == ProcessingPreset.offline
              ? TranscriptionMode.offline
              : TranscriptionMode.online,
          groqApiKey: _groqController.text,
          geminiApiKey: _geminiController.text,
          geminiAutoFixEnabled: _geminiAutoFix,
          geminiModel: _geminiModelController.text,
          geminiAutoFallbackEnabled: _geminiAutoFallback,
          geminiFallbackModels: parsedFallback.isEmpty
              ? SettingsService.defaultGeminiFallbackModels
              : parsedFallback,
          geminiSendAudio:
              _processingPreset == ProcessingPreset.highestAccuracy,
          offlineModelId: _offlineModelId,
          language: _language,
          themePreference: _themePref,
        );
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final editorState = ref.watch(editorProvider);
    final editorNotifier = ref.read(editorProvider.notifier);

    return AlertDialog(
      title: Text(
        l10n.settings,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
      ),
      content: SizedBox(
        width: 390,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Simple 3-way Processing Preset
              Text(
                l10n.processingMode,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              ...ProcessingPreset.values.map((preset) {
                final selected = _processingPreset == preset;
                final (title, desc, icon) = switch (preset) {
                  ProcessingPreset.fast => (
                      l10n.modeFast,
                      l10n.modeFastDesc,
                      Icons.flash_on,
                    ),
                  ProcessingPreset.highestAccuracy => (
                      l10n.modeHighestAccuracy,
                      l10n.modeHighestAccuracyDesc,
                      Icons.verified,
                    ),
                  ProcessingPreset.offline => (
                      l10n.modeOffline,
                      l10n.modeOfflineDesc,
                      Icons.offline_bolt,
                    ),
                };
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: selected
                      ? Theme.of(context).colorScheme.primaryContainer
                      : null,
                  child: ListTile(
                    dense: true,
                    leading: Icon(icon),
                    title: Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(desc, style: const TextStyle(fontSize: 11)),
                    trailing: Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    onTap: () => setState(() => _processingPreset = preset),
                  ),
                );
              }),
              const SizedBox(height: 10),

              // 2. App Interface Language & Theme
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<AppLanguage>(
                      initialValue: _language,
                      decoration: InputDecoration(
                        labelText: l10n.language,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: AppLanguage.ar,
                          child: Text('العربية'),
                        ),
                        DropdownMenuItem(
                          value: AppLanguage.en,
                          child: Text('English'),
                        ),
                        DropdownMenuItem(
                          value: AppLanguage.system,
                          child: Text('System'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _language = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<AppThemePreference>(
                      initialValue: _themePref,
                      decoration: InputDecoration(
                        labelText: l10n.theme,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: AppThemePreference.dark,
                          child: Text(l10n.themeDark),
                        ),
                        DropdownMenuItem(
                          value: AppThemePreference.light,
                          child: Text(l10n.themeLight),
                        ),
                        DropdownMenuItem(
                          value: AppThemePreference.system,
                          child: Text(l10n.themeSystem),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _themePref = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 3. Quick Business Tools (Personal Dictionary & Brand Kits)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      showPersonalDictionarySheet(context);
                    },
                    icon: const Icon(Icons.menu_book_outlined, size: 17),
                    label: Text(l10n.personalDictionary),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      showBrandKitManagerSheet(context);
                    },
                    icon: const Icon(Icons.storefront_outlined, size: 17),
                    label: Text(l10n.brandKits),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // 4. Collapsible Advanced Technical Settings
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  l10n.advancedSettings,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                children: [
                  if (_processingPreset != ProcessingPreset.offline) ...[
                    const SizedBox(height: 6),
                    TextField(
                      controller: _groqController,
                      obscureText: _obscureGroq,
                      decoration: InputDecoration(
                        labelText: 'Groq API Key',
                        hintText: 'gsk_...',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureGroq
                                ? Icons.visibility
                                : Icons.visibility_off,
                          ),
                          onPressed: () =>
                              setState(() => _obscureGroq = !_obscureGroq),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _geminiController,
                      obscureText: _obscureGemini,
                      decoration: InputDecoration(
                        labelText: 'Gemini API Key (Optional)',
                        hintText: 'AIza...',
                        border: const OutlineInputBorder(),
                        isDense: true,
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
                    const SizedBox(height: 10),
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
                              labelText: 'Gemini Model',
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
                                      style: const TextStyle(fontSize: 12.5),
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
                          tooltip: 'Refresh Gemini models',
                          onPressed:
                              _isFetchingModels ? null : _fetchGeminiModels,
                          icon: _isFetchingModels
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _geminiModelController,
                      decoration: const InputDecoration(
                        labelText: 'Custom Gemini Model ID',
                        hintText: 'gemini-3.5-flash-lite',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    if (_modelsStatus != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        _modelsStatus!,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Enable Gemini Proofreading',
                        style: TextStyle(fontSize: 13),
                      ),
                      value: _geminiAutoFix,
                      onChanged: (v) => setState(() => _geminiAutoFix = v),
                    ),
                    if (_geminiAutoFix) ...[
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          l10n.geminiAutoFallback,
                          style: const TextStyle(fontSize: 13),
                        ),
                        subtitle: Text(
                          l10n.geminiAutoFallbackDesc,
                          style: const TextStyle(fontSize: 11),
                        ),
                        value: _geminiAutoFallback,
                        onChanged: (v) =>
                            setState(() => _geminiAutoFallback = v),
                      ),
                      if (_geminiAutoFallback) ...[
                        const SizedBox(height: 6),
                        TextField(
                          controller: _geminiFallbackController,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: l10n.geminiFallbackOrder,
                            hintText: SettingsService
                                .defaultGeminiFallbackModels
                                .join(', '),
                            border: const OutlineInputBorder(),
                            isDense: true,
                            suffixIcon: TextButton(
                              onPressed: () {
                                _geminiFallbackController.text = SettingsService
                                    .defaultGeminiFallbackModels
                                    .join(', ');
                              },
                              child: Text(l10n.resetDefaults),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ],
                  const SizedBox(height: 8),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'On-Device Offline Whisper Models',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...OfflineWhisperModel.values.map((model) {
                    final isDownloaded =
                        editorState.downloadedModels.contains(model);
                    final isDownloading = editorState.downloadingModel == model;
                    final isSelected = _offlineModelId == model.id;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () => setState(
                                        () => _offlineModelId = model.id),
                                    child: Row(
                                      children: [
                                        Icon(
                                          isSelected
                                              ? Icons.radio_button_checked
                                              : Icons.radio_button_unchecked,
                                          size: 18,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                model.displayName,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              Text(
                                                model.subtitle,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: Colors.white60,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (isDownloading)
                                  Text(
                                    '${(editorState.modelDownloadProgress * 100).round()}%',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                else if (isDownloaded)
                                  IconButton(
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
                                    onPressed:
                                        editorState.downloadingModel != null
                                            ? null
                                            : () {
                                                setState(() =>
                                                    _offlineModelId = model.id);
                                                editorNotifier
                                                    .downloadOfflineModel(model);
                                              },
                                    icon: const Icon(Icons.download, size: 15),
                                    label: const Text('Get'),
                                  ),
                              ],
                            ),
                            if (isDownloading)
                              LinearProgressIndicator(
                                value: editorState.modelDownloadProgress > 0
                                    ? editorState.modelDownloadProgress
                                    : null,
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      showPipelineInspectorSheet(context);
                    },
                    icon: const Icon(Icons.receipt_long, size: 17),
                    label: Text(l10n.pipelineLogs),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
