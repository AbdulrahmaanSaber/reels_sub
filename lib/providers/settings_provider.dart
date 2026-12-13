import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/services/settings_service.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.mode = TranscriptionMode.online,
    this.processingPreset = ProcessingPreset.highestAccuracy,
    this.groqApiKey = '',
    this.geminiApiKey = '',
    this.geminiAutoFixEnabled = true,
    this.geminiModel = SettingsService.defaultGeminiModel,
    this.geminiAutoFallbackEnabled = true,
    this.geminiFallbackModels = SettingsService.defaultGeminiFallbackModels,
    this.geminiSendAudio = true,
    this.offlineModelId = 'large_v3_turbo_q5',
    this.language = AppLanguage.ar,
    this.themePreference = AppThemePreference.dark,
    this.uiMode = EditorUiMode.quick,
    this.lastCommercialTemplateId,
    this.lastCaptionPresetId,
    this.isLoaded = false,
  });

  final TranscriptionMode mode;
  final ProcessingPreset processingPreset;
  final String groqApiKey;
  final String geminiApiKey;
  final bool geminiAutoFixEnabled;
  final String geminiModel;
  final bool geminiAutoFallbackEnabled;
  final List<String> geminiFallbackModels;
  final bool geminiSendAudio;
  final String offlineModelId;
  final AppLanguage language;
  final AppThemePreference themePreference;
  final EditorUiMode uiMode;
  final String? lastCommercialTemplateId;
  final String? lastCaptionPresetId;
  final bool isLoaded;

  bool get hasGroqKey => groqApiKey.trim().isNotEmpty;
  bool get hasGeminiKey => geminiApiKey.trim().isNotEmpty;
  bool get isOffline =>
      mode == TranscriptionMode.offline ||
      processingPreset == ProcessingPreset.offline;
  bool get isQuickMode => uiMode == EditorUiMode.quick;

  OfflineWhisperModel get offlineModel =>
      OfflineWhisperModel.fromId(offlineModelId);

  Locale? get locale {
    switch (language) {
      case AppLanguage.ar:
        return const Locale('ar');
      case AppLanguage.en:
        return const Locale('en');
      case AppLanguage.system:
        return null;
    }
  }

  ThemeMode get themeMode {
    switch (themePreference) {
      case AppThemePreference.dark:
        return ThemeMode.dark;
      case AppThemePreference.light:
        return ThemeMode.light;
      case AppThemePreference.system:
        return ThemeMode.system;
    }
  }

  AppSettings copyWith({
    TranscriptionMode? mode,
    ProcessingPreset? processingPreset,
    String? groqApiKey,
    String? geminiApiKey,
    bool? geminiAutoFixEnabled,
    String? geminiModel,
    bool? geminiAutoFallbackEnabled,
    List<String>? geminiFallbackModels,
    bool? geminiSendAudio,
    String? offlineModelId,
    AppLanguage? language,
    AppThemePreference? themePreference,
    EditorUiMode? uiMode,
    String? lastCommercialTemplateId,
    String? lastCaptionPresetId,
    bool? isLoaded,
  }) {
    return AppSettings(
      mode: mode ?? this.mode,
      processingPreset: processingPreset ?? this.processingPreset,
      groqApiKey: groqApiKey ?? this.groqApiKey,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      geminiAutoFixEnabled: geminiAutoFixEnabled ?? this.geminiAutoFixEnabled,
      geminiModel: geminiModel ?? this.geminiModel,
      geminiAutoFallbackEnabled:
          geminiAutoFallbackEnabled ?? this.geminiAutoFallbackEnabled,
      geminiFallbackModels:
          geminiFallbackModels ?? this.geminiFallbackModels,
      geminiSendAudio: geminiSendAudio ?? this.geminiSendAudio,
      offlineModelId: offlineModelId ?? this.offlineModelId,
      language: language ?? this.language,
      themePreference: themePreference ?? this.themePreference,
      uiMode: uiMode ?? this.uiMode,
      lastCommercialTemplateId:
          lastCommercialTemplateId ?? this.lastCommercialTemplateId,
      lastCaptionPresetId: lastCaptionPresetId ?? this.lastCaptionPresetId,
      isLoaded: isLoaded ?? this.isLoaded,
    );
  }
}

class SettingsNotifier extends Notifier<AppSettings> {
  final SettingsService _service = SettingsService();

  @override
  AppSettings build() {
    Future.microtask(_loadInitial);
    return const AppSettings();
  }

  Future<void> _loadInitial() async {
    try {
      final loaded = await _service.load();
      state = AppSettings(
        mode: loaded.mode,
        processingPreset: loaded.processingPreset,
        groqApiKey: loaded.groqApiKey,
        geminiApiKey: loaded.geminiApiKey,
        geminiAutoFixEnabled: loaded.geminiAutoFixEnabled,
        geminiModel: loaded.geminiModel,
        geminiAutoFallbackEnabled: loaded.geminiAutoFallbackEnabled,
        geminiFallbackModels: loaded.geminiFallbackModels,
        geminiSendAudio: loaded.geminiSendAudio,
        offlineModelId: loaded.offlineModelId,
        language: loaded.language,
        themePreference: loaded.themePreference,
        uiMode: loaded.uiMode,
        lastCommercialTemplateId: loaded.lastCommercialTemplateId,
        lastCaptionPresetId: loaded.lastCaptionPresetId,
        isLoaded: true,
      );
    } catch (_) {
      state = state.copyWith(isLoaded: true);
    }
  }

  Future<void> saveSettings({
    TranscriptionMode? mode,
    ProcessingPreset? processingPreset,
    String? groqApiKey,
    String? geminiApiKey,
    bool? geminiAutoFixEnabled,
    String? geminiModel,
    bool? geminiAutoFallbackEnabled,
    List<String>? geminiFallbackModels,
    bool? geminiSendAudio,
    String? offlineModelId,
    AppLanguage? language,
    AppThemePreference? themePreference,
    EditorUiMode? uiMode,
    String? lastCommercialTemplateId,
    String? lastCaptionPresetId,
  }) async {
    final effectivePreset = processingPreset ??
        (mode != null
            ? (mode == TranscriptionMode.offline
                ? ProcessingPreset.offline
                : ((geminiSendAudio ?? state.geminiSendAudio)
                    ? ProcessingPreset.highestAccuracy
                    : ProcessingPreset.fast))
            : state.processingPreset);

    final effectiveMode = effectivePreset == ProcessingPreset.offline
        ? TranscriptionMode.offline
        : TranscriptionMode.online;

    final effectiveSendAudio = geminiSendAudio ??
        (processingPreset != null
            ? (processingPreset == ProcessingPreset.highestAccuracy)
            : state.geminiSendAudio);

    final trimmedGroq = (groqApiKey ?? state.groqApiKey).trim();
    final trimmedGemini = (geminiApiKey ?? state.geminiApiKey).trim();
    final rawModel = (geminiModel ?? state.geminiModel).trim();
    final trimmedModel =
        rawModel.isEmpty ? SettingsService.defaultGeminiModel : rawModel;

    final nextOfflineModel = offlineModelId ?? state.offlineModelId;
    final nextLanguage = language ?? state.language;
    final nextTheme = themePreference ?? state.themePreference;
    final nextUiMode = uiMode ?? state.uiMode;
    final nextLastComm =
        lastCommercialTemplateId ?? state.lastCommercialTemplateId;
    final nextLastPreset = lastCaptionPresetId ?? state.lastCaptionPresetId;
    final nextAutoFix = geminiAutoFixEnabled ?? state.geminiAutoFixEnabled;
    final nextAutoFallback =
        geminiAutoFallbackEnabled ?? state.geminiAutoFallbackEnabled;
    final nextFallbackModels = (geminiFallbackModels ?? state.geminiFallbackModels)
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty)
        .toList(growable: false);
    final effectiveFallbackModels = nextFallbackModels.isEmpty
        ? SettingsService.defaultGeminiFallbackModels
        : nextFallbackModels;

    await _service.save(
      mode: effectiveMode,
      processingPreset: effectivePreset,
      groqApiKey: trimmedGroq,
      geminiApiKey: trimmedGemini,
      geminiAutoFixEnabled: nextAutoFix,
      geminiModel: trimmedModel,
      geminiAutoFallbackEnabled: nextAutoFallback,
      geminiFallbackModels: effectiveFallbackModels,
      geminiSendAudio: effectiveSendAudio,
      offlineModelId: nextOfflineModel,
      language: nextLanguage,
      themePreference: nextTheme,
      uiMode: nextUiMode,
      lastCommercialTemplateId: nextLastComm,
      lastCaptionPresetId: nextLastPreset,
    );

    state = state.copyWith(
      mode: effectiveMode,
      processingPreset: effectivePreset,
      groqApiKey: trimmedGroq,
      geminiApiKey: trimmedGemini,
      geminiAutoFixEnabled: nextAutoFix,
      geminiModel: trimmedModel,
      geminiAutoFallbackEnabled: nextAutoFallback,
      geminiFallbackModels: effectiveFallbackModels,
      geminiSendAudio: effectiveSendAudio,
      offlineModelId: nextOfflineModel,
      language: nextLanguage,
      themePreference: nextTheme,
      uiMode: nextUiMode,
      lastCommercialTemplateId: nextLastComm,
      lastCaptionPresetId: nextLastPreset,
      isLoaded: true,
    );
  }

  Future<void> updateGeminiModel(String modelId) =>
      saveSettings(geminiModel: modelId);

  Future<void> updateOfflineModel(OfflineWhisperModel model) =>
      saveSettings(offlineModelId: model.id);

  Future<void> updateUiMode(EditorUiMode uiMode) =>
      saveSettings(uiMode: uiMode);

  Future<void> updateLanguage(AppLanguage lang) =>
      saveSettings(language: lang);

  Future<void> updateTheme(AppThemePreference theme) =>
      saveSettings(themePreference: theme);

  Future<void> updateProcessingPreset(ProcessingPreset preset) =>
      saveSettings(processingPreset: preset);
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
