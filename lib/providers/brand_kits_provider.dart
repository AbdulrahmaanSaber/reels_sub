import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/brand_kit.dart';
import 'package:reels_sub/services/brand_kit_service.dart';

@immutable
class BrandKitsState {
  const BrandKitsState({
    this.kits = const [],
    this.isLoaded = false,
  });

  final List<BrandKit> kits;
  final bool isLoaded;

  BrandKit? get defaultKit {
    for (final k in kits) {
      if (k.isDefault) return k;
    }
    return kits.isNotEmpty ? kits.first : null;
  }

  BrandKit? findById(String? id) {
    if (id == null) return null;
    for (final k in kits) {
      if (k.id == id) return k;
    }
    return null;
  }
}

class BrandKitsNotifier extends Notifier<BrandKitsState> {
  final BrandKitService _service = BrandKitService();

  @override
  BrandKitsState build() {
    Future.microtask(_load);
    return const BrandKitsState();
  }

  Future<void> _load() async {
    try {
      final loaded = await _service.loadBrandKits();
      state = BrandKitsState(kits: loaded, isLoaded: true);
    } catch (_) {
      state = const BrandKitsState(isLoaded: true);
    }
  }

  Future<void> upsertKit(BrandKit kit) async {
    var list = List<BrandKit>.from(state.kits);
    if (kit.isDefault) {
      list = list.map((k) => k.copyWith(isDefault: false)).toList();
    }
    final idx = list.indexWhere((k) => k.id == kit.id);
    if (idx >= 0) {
      list[idx] = kit;
    } else {
      list.add(kit);
    }
    state = BrandKitsState(kits: list, isLoaded: true);
    await _service.saveBrandKits(list);
  }

  Future<void> duplicateKit(BrandKit source) async {
    final copy = source.copyWith(
      id: 'kit_${DateTime.now().millisecondsSinceEpoch}',
      name: '${source.name} (Copy)',
      isDefault: false,
    );
    await upsertKit(copy);
  }

  Future<void> deleteKit(String id) async {
    final list = state.kits.where((k) => k.id != id).toList(growable: false);
    state = BrandKitsState(kits: list, isLoaded: true);
    await _service.saveBrandKits(list);
  }

  Future<void> setDefaultKit(String id) async {
    final list = state.kits
        .map((k) => k.copyWith(isDefault: k.id == id))
        .toList(growable: false);
    state = BrandKitsState(kits: list, isLoaded: true);
    await _service.saveBrandKits(list);
  }
}

final brandKitsProvider = NotifierProvider<BrandKitsNotifier, BrandKitsState>(
  BrandKitsNotifier.new,
);
