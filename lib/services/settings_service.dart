import 'package:shared_preferences/shared_preferences.dart';

/// Persists API keys and Gemini proofreading preferences locally.
class SettingsService {
  static const String _keyGroqApiKey = 'groq_api_key';
  static const String _keyGeminiApiKey = 'gemini_api_key';
  static const String _keyGeminiAutoFix = 'gemini_auto_fix_enabled';

  Future<({String groqApiKey, String geminiApiKey, bool geminiAutoFixEnabled})>
      load() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      groqApiKey: prefs.getString(_keyGroqApiKey) ?? '',
      geminiApiKey: prefs.getString(_keyGeminiApiKey) ?? '',
      geminiAutoFixEnabled: prefs.getBool(_keyGeminiAutoFix) ?? true,
    );
  }

  Future<void> save({
    required String groqApiKey,
    required String geminiApiKey,
    required bool geminiAutoFixEnabled,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyGroqApiKey, groqApiKey.trim());
    await prefs.setString(_keyGeminiApiKey, geminiApiKey.trim());
    await prefs.setBool(_keyGeminiAutoFix, geminiAutoFixEnabled);
  }
}
