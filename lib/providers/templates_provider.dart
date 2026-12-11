import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:reels_sub/services/custom_template_service.dart';

@immutable
class TemplatesState {
  const TemplatesState({
    this.favoriteIds = const {},
    this.recentIds = const [],
    this.customTemplates = const [],
    this.isLoaded = false,
  });

  final Set<String> favoriteIds;
  final List<String> recentIds;
  final List<CustomCaptionTemplate> customTemplates;
  final bool isLoaded;

  TemplatesState copyWith({
    Set<String>? favoriteIds,
    List<String>? recentIds,
    List<CustomCaptionTemplate>? customTemplates,
    bool? isLoaded,
  }) {
    return TemplatesState(
      favoriteIds: favoriteIds ?? this.favoriteIds,
      recentIds: recentIds ?? this.recentIds,
      customTemplates: customTemplates ?? this.customTemplates,
      isLoaded: isLoaded ?? this.isLoaded,
    );
  }
}

class TemplatesNotifier extends Notifier<TemplatesState> {
  final CustomTemplateService _service = CustomTemplateService();

  @override
  TemplatesState build() {
    Future.microtask(_load);
    return const TemplatesState();
  }

  Future<void> _load() async {
    try {
      final loaded = await _service.loadAll();
      state = TemplatesState(
        favoriteIds: loaded.favorites,
        recentIds: loaded.recents,
        customTemplates: loaded.customTemplates,
        isLoaded: true,
      );
    } catch (_) {
      state = const TemplatesState(isLoaded: true);
    }
  }

  Future<void> toggleFavorite(String presetId) async {
    final favs = Set<String>.from(state.favoriteIds);
    if (!favs.add(presetId)) {
      favs.remove(presetId);
    }
    state = state.copyWith(favoriteIds: favs);
    await _service.saveFavorites(favs);
  }

  Future<void> recordRecent(String presetId) async {
    final next = [
      presetId,
      ...state.recentIds.where((id) => id != presetId),
    ].take(8).toList(growable: false);
    state = state.copyWith(recentIds: next);
    await _service.saveRecents(next);
  }

  Future<void> saveCustomTemplate({
    required String name,
    required SubtitleStyleConfig style,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final tpl = CustomCaptionTemplate(
      id: 'tpl_${DateTime.now().millisecondsSinceEpoch}',
      name: trimmed,
      style: style,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    final next = [tpl, ...state.customTemplates];
    state = state.copyWith(customTemplates: next);
    await _service.saveCustomTemplates(next);
  }

  Future<void> renameCustomTemplate(String id, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty) return;
    final next = state.customTemplates
        .map((t) => t.id == id ? t.copyWith(name: trimmed) : t)
        .toList(growable: false);
    state = state.copyWith(customTemplates: next);
    await _service.saveCustomTemplates(next);
  }

  Future<void> duplicateCustomTemplate(CustomCaptionTemplate source) async {
    final copy = CustomCaptionTemplate(
      id: 'tpl_${DateTime.now().millisecondsSinceEpoch}',
      name: '${source.name} (Copy)',
      style: source.style,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
    );
    final next = [copy, ...state.customTemplates];
    state = state.copyWith(customTemplates: next);
    await _service.saveCustomTemplates(next);
  }

  Future<void> deleteCustomTemplate(String id) async {
    final next =
        state.customTemplates.where((t) => t.id != id).toList(growable: false);
    state = state.copyWith(customTemplates: next);
    await _service.saveCustomTemplates(next);
  }
}

final templatesProvider = NotifierProvider<TemplatesNotifier, TemplatesState>(
  TemplatesNotifier.new,
);
