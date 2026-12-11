import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/offline_whisper_model.dart';
import 'package:reels_sub/services/settings_service.dart';

@immutable
class AppSettings {
  const AppSettings({
    this.mode = TranscriptionMode.online,
    this.groqApiKey = '',
    this.geminiApiKey = '',
    this.geminiAutoFixEnabled = true,
    this.geminiModel = SettingsService.defaultGeminiModel,
    this.geminiSendAudio = true,
    this.offlineModelId = 'large_v3_turbo_q5',
    this.isLoaded = false,
  });

  final TranscriptionMode mode;
  final String groqApiKey;
  final String geminiApiKey;
  final bool geminiAutoFixEnabled;
  final String geminiModel;
  final bool geminiSendAudio;
  final String offlineModelId;
  final bool isLoaded;

  bool get hasGroqKey => groqApiKey.trim().isNotEmpty;
  bool get hasGeminiKey => geminiApiKey.trim().isNotEmpty;
  bool get isOffline => mode == TranscriptionMode.offline;
  OfflineWhisperModel get offlineModel =>
      OfflineWhisperModel.fromId(offlineModelId);

  AppSettings copyWith({
    TranscriptionMode? mode,
    String? groqApiKey,
    String? geminiApiKey,
    bool? geminiAutoFixEnabled,
    String? geminiModel,
    bool? geminiSendAudio,
    String? offlineModelId,
    bool? isLoaded,
  }) {
    return AppSettings(
      mode: mode ?? this.mode,
      groqApiKey: groqApiKey ?? this.groqApiKey,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      geminiAutoFixEnabled: geminiAutoFixEnabled ?? this.geminiAutoFixEnabled,
      geminiModel: geminiModel ?? this.geminiModel,
      geminiSendAudio: geminiSendAudio ?? this.geminiSendAudio,
      offlineModelId: offlineModelId ?? this.offlineModelId,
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
      mode: loaded.mode,
      groqApiKey: loaded.groqApiKey,
      geminiApiKey: loaded.geminiApiKey,
      geminiAutoFixEnabled: loaded.geminiAutoFixEnabled,
      geminiModel: loaded.geminiModel,
      geminiSendAudio: loaded.geminiSendAudio,
      offlineModelId: loaded.offlineModelId,
      isLoaded: true,
    );
  }

  Future<void> saveSettings({
    required TranscriptionMode mode,
    required String groqApiKey,
    required String geminiApiKey,
    required bool geminiAutoFixEnabled,
    required String geminiModel,
    required bool geminiSendAudio,
    required String offlineModelId,
  }) async {
    final trimmedGroq = groqApiKey.trim();
    final trimmedGemini = geminiApiKey.trim();
    final trimmedModel = geminiModel.trim().isEmpty
        ? SettingsService.defaultGeminiModel
        : geminiModel.trim();

    await _service.save(
      mode: mode,
      groqApiKey: trimmedGroq,
      geminiApiKey: trimmedGemini,
      geminiAutoFixEnabled: geminiAutoFixEnabled,
      geminiModel: trimmedModel,
      geminiSendAudio: geminiSendAudio,
      offlineModelId: offlineModelId,
    );
    state = state.copyWith(
      mode: mode,
      groqApiKey: trimmedGroq,
      geminiApiKey: trimmedGemini,
      geminiAutoFixEnabled: geminiAutoFixEnabled,
      geminiModel: trimmedModel,
      geminiSendAudio: geminiSendAudio,
      offlineModelId: offlineModelId,
      isLoaded: true,
    );
  }

  Future<void> updateGeminiModel(String modelId) async {
    await saveSettings(
      mode: state.mode,
      groqApiKey: state.groqApiKey,
      geminiApiKey: state.geminiApiKey,
      geminiAutoFixEnabled: state.geminiAutoFixEnabled,
      geminiModel: modelId,
      geminiSendAudio: state.geminiSendAudio,
      offlineModelId: state.offlineModelId,
    );
  }

  Future<void> updateOfflineModel(OfflineWhisperModel model) async {
    await saveSettings(
      mode: state.mode,
      groqApiKey: state.groqApiKey,
      geminiApiKey: state.geminiApiKey,
      geminiAutoFixEnabled: state.geminiAutoFixEnabled,
      geminiModel: state.geminiModel,
      geminiSendAudio: state.geminiSendAudio,
      offlineModelId: model.id,
    );
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
