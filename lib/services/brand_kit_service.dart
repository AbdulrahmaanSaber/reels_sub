import 'dart:convert';

import 'package:reels_sub/models/brand_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists reusable shop/creator Brand Kits locally.
class BrandKitService {
  static const String _keyBrandKits = 'reels_sub_brand_kits_v1';

  Future<List<BrandKit>> loadBrandKits() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyBrandKits);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => BrandKit.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveBrandKits(List<BrandKit> kits) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyBrandKits,
      jsonEncode(kits.map((k) => k.toJson()).toList(growable: false)),
    );
  }
}
