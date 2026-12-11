import 'dart:convert';

import 'package:reels_sub/models/personal_dictionary.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists custom Egyptian dialect, shop, and product vocabulary and applies
/// safe whole-word/phrase dictionary replacements without corrupting valid text.
class PersonalDictionaryService {
  static const String _keyDictionary = 'reels_sub_personal_dictionary_v1';

  Future<List<DictionaryEntry>> loadEntries() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyDictionary);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => DictionaryEntry.fromJson(Map<String, dynamic>.from(m)))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveEntries(List<DictionaryEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyDictionary,
      jsonEncode(entries.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  /// Extracts concise vocabulary hints (max 25 terms) for Whisper / Gemini prompts.
  static List<String> buildVocabularyHints(
    List<DictionaryEntry> entries, {
    List<String> extraBrandVocab = const [],
    String? activeBrandKitId,
  }) {
    final hints = <String>{};
    for (final v in extraBrandVocab) {
      final t = v.trim();
      if (t.isNotEmpty) hints.add(t);
    }
    for (final entry in entries) {
      if (!entry.isEnabled) continue;
      if (entry.brandKitId != null &&
          activeBrandVocabMatches(entry.brandKitId, activeBrandKitId)) {
        // Always include matching brand entries; skip unrelated brand kits.
      } else if (entry.brandKitId != null &&
          entry.brandKitId != activeBrandKitId) {
        continue;
      }
      final t = entry.correctText.trim();
      if (t.isNotEmpty) hints.add(t);
    }
    return hints.take(25).toList(growable: false);
  }

  static bool activeBrandVocabMatches(String? entryKit, String? activeKit) {
    return entryKit != null && activeKit != null && entryKit == activeKit;
  }

  /// Applies enabled exact whole-token / multi-word phrase replacements safely.
  /// Never performs partial-substring replacement inside longer unrelated words.
  static List<WordToken> applyCorrections(
    List<WordToken> tokens,
    List<DictionaryEntry> entries, {
    String? activeBrandKitId,
  }) {
    if (tokens.isEmpty || entries.isEmpty) return tokens;

    final activePairs = entries.where((e) {
      if (!e.isEnabled || !e.isCorrectionPair) return false;
      if (e.brandKitId != null && e.brandKitId != activeBrandKitId) {
        return false;
      }
      return true;
    }).toList();
    if (activePairs.isEmpty) return tokens;

    // Sort longest wrong phrase first so multi-word rules match before 1-word ones.
    activePairs.sort((a, b) => b.wrongText.length.compareTo(a.wrongText.length));

    final out = List<WordToken>.from(tokens);
    final singleWordMap = <String, String>{};
    final multiWordRules = <({List<String> wrongWords, String replacement})>[];

    for (final pair in activePairs) {
      final wrongParts = pair.wrongText
          .trim()
          .split(RegExp(r'\s+'))
          .where((w) => w.isNotEmpty)
          .toList();
      if (wrongParts.isEmpty) continue;
      if (wrongParts.length == 1) {
        singleWordMap[wrongParts.first] = pair.correctText.trim();
      } else {
        multiWordRules.add((
          wrongWords: wrongParts,
          replacement: pair.correctText.trim(),
        ));
      }
    }

    // 1. Multi-word phrase exact sequence matching (merges timestamps cleanly).
    for (final rule in multiWordRules) {
      final seqLen = rule.wrongWords.length;
      var i = 0;
      while (i <= out.length - seqLen) {
        var matched = true;
        for (var k = 0; k < seqLen; k++) {
          final stripped = _stripOuterPunct(out[i + k].text).core;
          if (stripped != rule.wrongWords[k]) {
            matched = false;
            break;
          }
        }
        if (matched) {
          final first = out[i];
          final last = out[i + seqLen - 1];
          final leading = _stripOuterPunct(first.text).prefix;
          final trailing = _stripOuterPunct(last.text).suffix;
          final repWords = rule.replacement
              .split(RegExp(r'\s+'))
              .where((w) => w.isNotEmpty)
              .toList();
          final mergedSpan = (last.end > first.start ? last.end : first.start + 0.2) -
              first.start;
          final replacements = List<WordToken>.generate(repWords.length, (rIdx) {
            final step = mergedSpan / repWords.length;
            final txt = '${rIdx == 0 ? leading : ''}${repWords[rIdx]}'
                '${rIdx == repWords.length - 1 ? trailing : ''}';
            return WordToken(
              index: first.index + rIdx,
              text: txt,
              start: first.start + rIdx * step,
              end: first.start + (rIdx + 1) * step,
              startsNewLine: rIdx == 0 ? first.startsNewLine : false,
              isEstimatedTiming: repWords.length != seqLen,
            );
          });
          out.replaceRange(i, i + seqLen, replacements);
          i += replacements.length;
        } else {
          i++;
        }
      }
    }

    // 2. Single-token whole-word exact matching (preserving punctuation & timing).
    for (var i = 0; i < out.length; i++) {
      final parts = _stripOuterPunct(out[i].text);
      final rep = singleWordMap[parts.core];
      if (rep != null && rep != parts.core) {
        out[i] = out[i].copyWith(
          index: i,
          text: '${parts.prefix}$rep${parts.suffix}',
        );
      } else {
        out[i] = out[i].copyWith(index: i);
      }
    }

    return out;
  }

  static ({String prefix, String core, String suffix}) _stripOuterPunct(
    String raw,
  ) {
    final m = RegExp(
      r'^([^\p{L}\p{N}]*)(.+?)([^\p{L}\p{N}]*)$',
      unicode: true,
    ).firstMatch(raw.trim());
    if (m == null) return (prefix: '', core: raw.trim(), suffix: '');
    return (
      prefix: m.group(1) ?? '',
      core: m.group(2) ?? raw.trim(),
      suffix: m.group(3) ?? '',
    );
  }
}
