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

/// Persists transcription mode, API keys, Gemini model, and offline model choice.
class SettingsService {
  static const String _keyMode = 'transcription_mode';
  static const String _keyGroqApiKey = 'groq_api_key';
  static const String _keyGeminiApiKey = 'gemini_api_key';
  static const String _keyGeminiAutoFix = 'gemini_auto_fix_enabled';
  static const String _keyGeminiModel = 'gemini_model';
  static const String _keyGeminiSendAudio = 'gemini_send_audio';
  static const String _keyOfflineModel = 'offline_whisper_model';

  static const String defaultGeminiModel = 'gemini-3.5-flash-lite';

  static const Set<String> _retiredGeminiModels = {
    'gemini-2.5-flash',
    'gemini-2.5-flash-lite',
  };

  Future<
      ({
        TranscriptionMode mode,
        String groqApiKey,
        String geminiApiKey,
        bool geminiAutoFixEnabled,
        String geminiModel,
        bool geminiSendAudio,
        String offlineModelId,
      })> load() async {
    final prefs = await SharedPreferences.getInstance();
    final storedModel = prefs.getString(_keyGeminiModel)?.trim();
    final safeModel = (storedModel == null ||
            storedModel.isEmpty ||
            _retiredGeminiModels.contains(storedModel))
        ? defaultGeminiModel
        : storedModel;

    return (
      mode: TranscriptionMode.fromName(prefs.getString(_keyMode)),
      groqApiKey: prefs.getString(_keyGroqApiKey) ?? '',
      geminiApiKey: prefs.getString(_keyGeminiApiKey) ?? '',
      geminiAutoFixEnabled: prefs.getBool(_keyGeminiAutoFix) ?? true,
      geminiModel: safeModel,
      geminiSendAudio: prefs.getBool(_keyGeminiSendAudio) ?? true,
      offlineModelId:
          prefs.getString(_keyOfflineModel) ?? OfflineWhisperModel.largeV3TurboQ5.id,
    );
  }

  Future<void> save({
    required TranscriptionMode mode,
    required String groqApiKey,
    required String geminiApiKey,
    required bool geminiAutoFixEnabled,
    required String geminiModel,
    required bool geminiSendAudio,
    required String offlineModelId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyMode, mode.name);
    await prefs.setString(_keyGroqApiKey, groqApiKey.trim());
    await prefs.setString(_keyGeminiApiKey, geminiApiKey.trim());
    await prefs.setBool(_keyGeminiAutoFix, geminiAutoFixEnabled);
    final trimmedModel = geminiModel.trim();
    await prefs.setString(
      _keyGeminiModel,
      trimmedModel.isEmpty ? defaultGeminiModel : trimmedModel,
    );
    await prefs.setBool(_keyGeminiSendAudio, geminiSendAudio);
    await prefs.setString(_keyOfflineModel, offlineModelId);
  }
}
