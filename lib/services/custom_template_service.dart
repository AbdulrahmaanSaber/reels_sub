import 'dart:convert';

import 'package:reels_sub/models/subtitle_style_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists favorite template IDs, recently used preset IDs, and custom saved
/// caption templates.
class CustomTemplateService {
  static const String _keyFavorites = 'reels_sub_favorite_templates_v1';
  static const String _keyRecents = 'reels_sub_recent_templates_v1';
  static const String _keyCustomCaptionTemplates =
      'reels_sub_custom_caption_templates_v1';

  Future<
      ({
        Set<String> favorites,
        List<String> recents,
        List<CustomCaptionTemplate> customTemplates,
      })> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final favs = (prefs.getStringList(_keyFavorites) ?? const []).toSet();
    final recents = prefs.getStringList(_keyRecents) ?? const [];

    final customTemplates = <CustomCaptionTemplate>[];
    final rawCustom = prefs.getString(_keyCustomCaptionTemplates);
    if (rawCustom != null && rawCustom.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCustom);
        if (decoded is List) {
          for (final item in decoded.whereType<Map>()) {
            customTemplates.add(
              CustomCaptionTemplate.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      } catch (_) {}
    }

    return (
      favorites: favs,
      recents: recents,
      customTemplates: customTemplates,
    );
  }

  Future<void> saveFavorites(Set<String> favorites) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyFavorites, favorites.toList(growable: false));
  }

  Future<void> saveRecents(List<String> recents) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_keyRecents, recents.take(10).toList());
  }

  Future<void> saveCustomTemplates(List<CustomCaptionTemplate> templates) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyCustomCaptionTemplates,
      jsonEncode(templates.map((t) => t.toJson()).toList(growable: false)),
    );
  }
}
