import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/services/settings_service.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.groqApiKey = '',
    this.geminiApiKey = '',
    this.geminiAutoFixEnabled = true,
    this.isLoaded = false,
  });

  final String groqApiKey;
  final String geminiApiKey;
  final bool geminiAutoFixEnabled;
  final bool isLoaded;

  bool get hasGroqKey => groqApiKey.trim().isNotEmpty;
  bool get hasGeminiKey => geminiApiKey.trim().isNotEmpty;

  AppSettings copyWith({
    String? groqApiKey,
    String? geminiApiKey,
    bool? geminiAutoFixEnabled,
    bool? isLoaded,
  }) {
    return AppSettings(
      groqApiKey: groqApiKey ?? this.groqApiKey,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      geminiAutoFixEnabled: geminiAutoFixEnabled ?? this.geminiAutoFixEnabled,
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
    final loaded = await _service.load();
    state = AppSettings(
      groqApiKey: loaded.groqApiKey,
      geminiApiKey: loaded.geminiApiKey,
      geminiAutoFixEnabled: loaded.geminiAutoFixEnabled,
      isLoaded: true,
    );
  }

  Future<void> saveSettings({
    required String groqApiKey,
    required String geminiApiKey,
    required bool geminiAutoFixEnabled,
  }) async {
    final trimmedGroq = groqApiKey.trim();
    final trimmedGemini = geminiApiKey.trim();
    await _service.save(
      groqApiKey: trimmedGroq,
      geminiApiKey: trimmedGemini,
      geminiAutoFixEnabled: geminiAutoFixEnabled,
    );
    state = state.copyWith(
      groqApiKey: trimmedGroq,
      geminiApiKey: trimmedGemini,
      geminiAutoFixEnabled: geminiAutoFixEnabled,
      isLoaded: true,
    );
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
