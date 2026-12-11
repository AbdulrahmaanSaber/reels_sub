import 'package:reels_sub/models/caption_block.dart';
import 'package:reels_sub/models/personal_dictionary.dart';
import 'package:reels_sub/models/review_item.dart';
import 'package:reels_sub/models/word_token.dart';
import 'package:reels_sub/services/smart_highlight_service.dart';

/// Generates a prioritized, non-fabricated list of words worth quick review
/// (prices/numbers first, then Groq vs Gemini changes, dictionary rules,
/// repeats, timing anomalies, or real ASR model confidence).
class SmartReviewService {
  const SmartReviewService._();

  static final RegExp _digitRegex = RegExp(r'\d|[٠-٩]');

  static List<ReviewItem> buildReviewQueue({
    required List<WordToken> originalAsrTokens,
    required List<WordToken> aiCorrectedTokens,
    required List<CaptionBlock> blocks,
    List<DictionaryEntry> dictionaryEntries = const [],
    String? activeBrandKitId,
  }) {
    final items = <ReviewItem>[];
    final seenTokenIndices = <int>{};

    final rawByIndex = <int, WordToken>{
      for (final t in originalAsrTokens) t.index: t,
    };

    final dictMap = <String, String>{};
    for (final e in dictionaryEntries) {
      if (!e.isEnabled || !e.isCorrectionPair) continue;
      if (e.brandKitId != null && e.brandKitId != activeBrandKitId) continue;
      dictMap[e.wrongText.trim()] = e.correctText.trim();
    }

    for (var bIdx = 0; bIdx < blocks.length; bIdx++) {
      final block = blocks[bIdx];
      for (var wIdx = 0; wIdx < block.words.length; wIdx++) {
        final current = block.words[wIdx];
        final raw = rawByIndex[current.index];
        final prevWord = wIdx > 0 ? block.words[wIdx - 1] : null;
        final nextWordText =
            wIdx + 1 < block.words.length ? block.words[wIdx + 1].text : null;

        final isCommercial = SmartHighlightService.isPriceOrDiscount(
              current.text,
              nextWord: nextWordText,
            ) ||
            (raw != null &&
                SmartHighlightService.isPriceOrDiscount(
                  raw.text,
                  nextWord: nextWordText,
                ));

        // 1. Discrepancies between raw ASR & current/AI text (highest value!).
        if (raw != null &&
            _clean(raw.text) != _clean(current.text) &&
            !seenTokenIndices.contains(current.index)) {
          final numericChanged = _extractDigits(raw.text) !=
                  _extractDigits(current.text) ||
              isCommercial;
          seenTokenIndices.add(current.index);
          items.add(
            ReviewItem(
              id: 'rev_${current.index}',
              blockIndex: bIdx,
              wordIndex: current.index,
              timestampSeconds: current.start,
              originalText: raw.text,
              suggestedText: current.text,
              reason: numericChanged
                  ? ReviewReason.priceOrNumberChange
                  : ReviewReason.aiEditedWord,
              severity: numericChanged
                  ? ReviewSeverity.high
                  : ReviewSeverity.medium,
            ),
          );
          continue;
        }

        // 2. Highlighted/flagged price token without change (still worth a fast check).
        if (_digitRegex.hasMatch(current.text) &&
            !seenTokenIndices.contains(current.index) &&
            (current.isEstimatedTiming ||
                (raw != null && raw.text != current.text))) {
          seenTokenIndices.add(current.index);
          items.add(
            ReviewItem(
              id: 'rev_price_${current.index}',
              blockIndex: bIdx,
              wordIndex: current.index,
              timestampSeconds: current.start,
              originalText: raw?.text ?? current.text,
              suggestedText: current.text,
              reason: ReviewReason.priceOrNumberChange,
              severity: ReviewSeverity.high,
            ),
          );
          continue;
        }

        // 3. Dictionary suggestion not yet applied.
        final cleanCur = _clean(current.text);
        final dictFix = dictMap[cleanCur];
        if (dictFix != null &&
            dictFix != cleanCur &&
            !seenTokenIndices.contains(current.index)) {
          seenTokenIndices.add(current.index);
          items.add(
            ReviewItem(
              id: 'rev_dict_${current.index}',
              blockIndex: bIdx,
              wordIndex: current.index,
              timestampSeconds: current.start,
              originalText: current.text,
              suggestedText: dictFix,
              reason: ReviewReason.dictionaryMatch,
              severity: ReviewSeverity.medium,
            ),
          );
          continue;
        }

        // 4. Genuine low ASR confidence (only when model actually provides one!).
        if (current.confidence != null &&
            current.confidence! < 0.65 &&
            !seenTokenIndices.contains(current.index)) {
          seenTokenIndices.add(current.index);
          items.add(
            ReviewItem(
              id: 'rev_conf_${current.index}',
              blockIndex: bIdx,
              wordIndex: current.index,
              timestampSeconds: current.start,
              originalText: raw?.text ?? current.text,
              suggestedText: current.text,
              reason: ReviewReason.lowAsrConfidence,
              severity: ReviewSeverity.medium,
              isModelConfidence: true,
              modelConfidenceValue: current.confidence,
            ),
          );
          continue;
        }

        // 5. Consecutive repeated word (e.g. Whisper stutter "غالطة غالطة").
        if (prevWord != null &&
            cleanCur.length >= 2 &&
            cleanCur == _clean(prevWord.text) &&
            !seenTokenIndices.contains(current.index)) {
          seenTokenIndices.add(current.index);
          items.add(
            ReviewItem(
              id: 'rev_rep_${current.index}',
              blockIndex: bIdx,
              wordIndex: current.index,
              timestampSeconds: current.start,
              originalText: '${prevWord.text} ${current.text}',
              suggestedText: current.text,
              reason: ReviewReason.repeatedWord,
              severity: ReviewSeverity.low,
            ),
          );
        }
      }
    }

    // Prioritize high (prices/numbers) -> medium -> low, then chronological.
    items.sort((a, b) {
      final sev = a.severity.index.compareTo(b.severity.index);
      if (sev != 0) return sev;
      return a.timestampSeconds.compareTo(b.timestampSeconds);
    });
    return items;
  }

  static String _clean(String raw) => raw
      .trim()
      .replaceAll(RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true), '');

  static String _extractDigits(String raw) =>
      raw.replaceAll(RegExp(r'[^0-9٠-٩]'), '');
}
