import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum TranscriptionMode {
  online,
  offline;

  static TranscriptionMode fromName(String? raw) {
    for (final m in values) {
      if (m.name == raw) return m;
    }
    return TranscriptionMode.online;
  }
}

enum ProcessingPreset {
  fast,
  highestAccuracy,
  offline;

  static ProcessingPreset fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return ProcessingPreset.highestAccuracy;
  }
}

enum EditorUiMode {
  quick,
  pro;

  static EditorUiMode fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return EditorUiMode.quick;
  }
}

enum AppLanguage {
  system,
  ar,
  en;

  static AppLanguage fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return AppLanguage.ar; // Arabic-first default for commercial ReelsSub 2.0
  }
}

enum AppThemePreference {
  dark,
  light,
  system;

  static AppThemePreference fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return AppThemePreference.dark;
  }
}

/// Persists transcription mode, API keys, Gemini model, offline model choice,
/// language, theme, Quick/Pro preference, and last-used templates.
class SettingsService {
  static const String _keyMode = 'transcription_mode';
  static const String _keyProcessingPreset = 'processing_preset_v2';
  static const String _keyGroqApiKey = 'groq_api_key';
  static const String _keyGeminiApiKey = 'gemini_api_key';
  static const String _keyGeminiAutoFix = 'gemini_auto_fix_enabled';
  static const String _keyGeminiModel = 'gemini_model';
  static const String _keyGeminiAutoFallback = 'gemini_auto_fallback_enabled';
  static const String _keyGeminiFallbackModels = 'gemini_fallback_models';
  static const String _keyGeminiSendAudio = 'gemini_send_audio';
  static const String _keyOfflineModel = 'offline_whisper_model';
  static const String _keyLanguage = 'app_language_v2';
  static const String _keyTheme = 'app_theme_v2';
  static const String _keyUiMode = 'editor_ui_mode_v2';
  static const String _keyLastCommercialTemplate =
      'last_commercial_template_v2';
  static const String _keyLastCaptionPreset = 'last_caption_preset_v2';

  static const String defaultGeminiModel = 'gemini-3.5-flash-lite';

  static const List<String> defaultGeminiFallbackModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.6-flash',
    'gemini-3.5-flash',
    'gemini-3.1-flash-lite',
    'gemini-flash-lite-latest',
  ];

  static const Set<String> _retiredGeminiModels = {
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
  };

  Future<
      ({
        TranscriptionMode mode,
        ProcessingPreset processingPreset,
        String groqApiKey,
        String geminiApiKey,
        bool geminiAutoFixEnabled,
        String geminiModel,
        bool geminiAutoFallbackEnabled,
        List<String> geminiFallbackModels,
        bool geminiSendAudio,
        String offlineModelId,
        AppLanguage language,
        AppThemePreference themePreference,
        EditorUiMode uiMode,
        String? lastCommercialTemplateId,
        String? lastCaptionPresetId,
      })> load() async {
    final prefs = await SharedPreferences.getInstance();
    final storedModel = prefs.getString(_keyGeminiModel)?.trim();
    final safeModel = (storedModel == null ||
            storedModel.isEmpty ||
            _retiredGeminiModels.contains(storedModel))
        ? defaultGeminiModel
        : storedModel;

    final mode = TranscriptionMode.fromName(prefs.getString(_keyMode));
    final sendAudio = prefs.getBool(_keyGeminiSendAudio) ?? true;
    final storedPreset = prefs.getString(_keyProcessingPreset);
    final processingPreset = storedPreset != null
        ? ProcessingPreset.fromName(storedPreset)
        : (mode == TranscriptionMode.offline
            ? ProcessingPreset.offline
            : (sendAudio
                ? ProcessingPreset.highestAccuracy
                : ProcessingPreset.fast));

    final storedFallbackList = prefs.getStringList(_keyGeminiFallbackModels);
    final sanitizedFallback = (storedFallbackList ?? defaultGeminiFallbackModels)
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty && !_retiredGeminiModels.contains(m))
        .toList(growable: false);

    return (
      mode: mode,
      processingPreset: processingPreset,
      groqApiKey: prefs.getString(_keyGroqApiKey) ?? '',
      geminiApiKey: prefs.getString(_keyGeminiApiKey) ?? '',
      geminiAutoFixEnabled: prefs.getBool(_keyGeminiAutoFix) ?? true,
      geminiModel: safeModel,
      geminiAutoFallbackEnabled: prefs.getBool(_keyGeminiAutoFallback) ?? true,
      geminiFallbackModels: sanitizedFallback.isEmpty
          ? defaultGeminiFallbackModels
          : sanitizedFallback,
      geminiSendAudio: sendAudio,
      offlineModelId: prefs.getString(_keyOfflineModel) ??
          OfflineWhisperModel.largeV3TurboQ5.id,
      language: AppLanguage.fromName(prefs.getString(_keyLanguage)),
      themePreference: AppThemePreference.fromName(prefs.getString(_keyTheme)),
      uiMode: EditorUiMode.fromName(prefs.getString(_keyUiMode)),
      lastCommercialTemplateId: prefs.getString(_keyLastCommercialTemplate),
      lastCaptionPresetId: prefs.getString(_keyLastCaptionPreset),
    );
  }

  Future<void> save({
    required TranscriptionMode mode,
    required ProcessingPreset processingPreset,
    required String groqApiKey,
    required String geminiApiKey,
    required bool geminiAutoFixEnabled,
    required String geminiModel,
    bool geminiAutoFallbackEnabled = true,
    List<String> geminiFallbackModels = defaultGeminiFallbackModels,
    required bool geminiSendAudio,
    required String offlineModelId,
    required AppLanguage language,
    required AppThemePreference themePreference,
    required EditorUiMode uiMode,
    String? lastCommercialTemplateId,
    String? lastCaptionPresetId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMode, mode.name);
    await prefs.setString(_keyProcessingPreset, processingPreset.name);
    await prefs.setString(_keyGroqApiKey, groqApiKey.trim());
    await prefs.setString(_keyGeminiApiKey, geminiApiKey.trim());
    await prefs.setBool(_keyGeminiAutoFix, geminiAutoFixEnabled);
    final trimmedModel = geminiModel.trim();
    await prefs.setString(
      _keyGeminiModel,
      trimmedModel.isEmpty ? defaultGeminiModel : trimmedModel,
    );
    await prefs.setBool(_keyGeminiAutoFallback, geminiAutoFallbackEnabled);
    final cleanFallback = geminiFallbackModels
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty)
        .toList(growable: false);
    await prefs.setStringList(
      _keyGeminiFallbackModels,
      cleanFallback.isEmpty ? defaultGeminiFallbackModels : cleanFallback,
    );
    await prefs.setBool(_keyGeminiSendAudio, geminiSendAudio);
    await prefs.setString(_keyOfflineModel, offlineModelId);
    await prefs.setString(_keyLanguage, language.name);
    await prefs.setString(_keyTheme, themePreference.name);
    await prefs.setString(_keyUiMode, uiMode.name);
    if (lastCommercialTemplateId != null) {
      await prefs.setString(
        _keyLastCommercialTemplate,
        lastCommercialTemplateId,
      );
    }
    if (lastCaptionPresetId != null) {
      await prefs.setString(_keyLastCaptionPreset, lastCaptionPresetId);
    }
  }
}
