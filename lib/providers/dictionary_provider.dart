import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:reels_sub/models/personal_dictionary.dart';
import 'package:reels_sub/services/personal_dictionary_service.dart';

@immutable
class DictionaryState {
  const DictionaryState({
    this.entries = const [],
    this.isLoaded = false,
  });

  final List<DictionaryEntry> entries;
  final bool isLoaded;
}

class DictionaryNotifier extends Notifier<DictionaryState> {
  final PersonalDictionaryService _service = PersonalDictionaryService();

  @override
  DictionaryState build() {
    Future.microtask(_load);
    return const DictionaryState();
  }

  Future<void> _load() async {
    try {
      final loaded = await _service.loadEntries();
      state = DictionaryState(entries: loaded, isLoaded: true);
    } catch (_) {
      state = const DictionaryState(isLoaded: true);
    }
  }

  Future<void> upsertEntry(DictionaryEntry entry) async {
    final list = List<DictionaryEntry>.from(state.entries);
    final idx = list.indexWhere((e) => e.id == entry.id);
    if (idx >= 0) {
      list[idx] = entry;
    } else {
      list.add(entry);
    }
    state = DictionaryState(entries: list, isLoaded: true);
    await _service.saveEntries(list);
  }

  Future<void> addPair({
    required String wrongText,
    required String correctText,
    String? brandKitId,
  }) async {
    final entry = DictionaryEntry(
      id: 'dict_${DateTime.now().microsecondsSinceEpoch}',
      wrongText: wrongText.trim(),
      correctText: correctText.trim(),
      isEnabled: true,
      brandKitId: brandKitId,
    );
    await upsertEntry(entry);
  }

  Future<void> toggleEntry(String id) async {
    final list = state.entries
        .map((e) => e.id == id ? e.copyWith(isEnabled: !e.isEnabled) : e)
        .toList(growable: false);
    state = DictionaryState(entries: list, isLoaded: true);
    await _service.saveEntries(list);
  }

  Future<void> deleteEntry(String id) async {
    final list =
        state.entries.where((e) => e.id != id).toList(growable: false);
    state = DictionaryState(entries: list, isLoaded: true);
    await _service.saveEntries(list);
  }
}

final dictionaryProvider =
    NotifierProvider<DictionaryNotifier, DictionaryState>(
  DictionaryNotifier.new,
);
