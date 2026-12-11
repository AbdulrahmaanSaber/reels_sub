# ReelsSub 2.0 — Implementation Plan

**Branch:** `feat/reelssub-2.0` (branched from `main` at `76cff01`)  
**Target:** Transform ReelsSub 1.0 into a consumer-ready Egyptian Arabic commercial Reels & caption studio while preserving 100% of existing transcription, normalization, ASS, FFmpeg, and Android CI reliability.

---

## Phased Delivery Roadmap

### Phase 0 — Baseline, OFL Arabic Fonts & Docs Foundation
- Branch `feat/reelssub-2.0`.
- Download & verify static OFL Arabic fonts (`Lalezar-Regular.ttf`, `ArefRuqaa-Bold.ttf`, `IBMPlexSansArabic-Bold.ttf`), inspect TTF internal family names, register in `pubspec.yaml`, add `flutter_localizations`, bump to `2.0.0+2`.
- Produce `CURRENT_ARCHITECTURE_AUDIT.md` and `IMPLEMENTATION_PLAN.md`.

### Phase 1 — Core Foundations (Models, Persistence, Undo/Redo, Canonical Spec)
- Extend `WordToken`, `CaptionBlock`, `SubtitleStyleConfig` (preserving all default values).
- Add 14 commercial `SubtitleStylePreset` presets including `Orange Sticker Pop`, `Golden Karaoke Focus`, `Bold White Sticker`, `Commercial Price Impact`, `Modern Street Promo`, and `Minimal Commercial`.
- Add strongly typed models: `ReelProject` (versioned schema + migration), `VideoFilterConfig`, `OverlayLayer`, `CommercialTemplate`, `BrandKit`, `DictionaryEntry`, `ReviewItem`, `SafeZoneConfig`, `ExportConfig`, `CanonicalRenderSpec`.
- Implement atomic `ProjectStorageService`, `BrandKitService`, `PersonalDictionaryService`, `CustomTemplateService`, and `EditorHistory` (Undo/Redo).

### Phase 2 — Localization, Theme System & V2 Providers
- Implement bilingual Arabic RTL / English LTR localization (`AppLocalizations`) with persistent language preference independent of transcription language.
- Add ReelsSub 2.0 Dark & Light Material 3 theme system (`AppTheme`).
- Upgrade `SettingsService` / `SettingsNotifier` with `EditorUiMode` (`quick` default / `pro`), `ProcessingPreset` (`fast` / `highestAccuracy` / `offline`), language, theme, and last-used templates.
- Add Riverpod 3 providers (`projects_provider`, `brand_kits_provider`, `dictionary_provider`, `templates_provider`).

### Phase 3 — Egyptian Caption Intelligence
- Spoken Egyptian numeric formatting (`مية وخمسين جنيه` → `150 جنيه`, `اتنين ونص كيلو` → `2.5 كيلو`, `خصم خمسة وعشرين في المية` → `خصم 25%`) + Western / Arabic-Indic toggle.
- DP/LCS word alignment (`WordAlignmentService`) preserving original anchor timestamps and flagging interpolated timings explicitly.
- Context-aware `Smart` grouping (`Smart`, `Fixed`, `Manual`) keeping prices+currencies, quantities+units, and negations together.
- `SmartHighlightService` (Subtle / Balanced / Strong) + `SmartReviewService` (price-first review queue with audio playback + Add to Dictionary).
- Integrate personal dictionary hints into Groq & Gemini requests safely.

### Phase 4 — Canonical Rendering Engine (`AssGenerator`, `FFmpegService`, `LiveCaptionOverlay`)
- Shared `CanonicalRenderSpec` for resolution-independent coordinates (`1080x1920` / `1920x1080`), deterministic FNV-1a per-block rotation (`\frz`), shadows, inactive opacity, overlays, and safe positioning.
- `FFmpegService` single-pass filter graph ordering: Video Geometry -> Color Filter (`eq`/`colorbalance`/`unsharp`) -> Optional Motion Zoom -> Safe Downscale -> Logo PNG Overlays -> ASS Burn-in (`overlays` on Layer 1 + `captions` on Layer 0) so color filters never tint white captions or logos.
- Standalone `.srt` and `.ass` export, video thumbnail extraction, `silencedetect` helper, and 5-second Export Preview rendering.
- Upgrade `EditorNotifier` with auto-save (debounced 800ms), Undo/Redo, review state, overlays, filters, Brand Kits, timeline adjustments, and `ProcessingPreset`.

### Phase 5 — Consumer UI (Home, Quick/Pro Editor, Overlays, Filters, Timeline, Reviews)
- Project-centric `HomeScreen` (New Video, Recent/Draft projects with thumbnails, Rename/Duplicate/Delete/Re-export, Favorites/Recent templates, Brand Kit pill).
- Performance-optimized `EditorScreen` (`ValueNotifier<double>` scoped playback ticks, Quick Mode 4-tab default vs Pro Mode 6-tab full controls sharing the same project state, live `ColorFiltered` preview with Before/After compare, `SafeZoneOverlay`, direct caption drag/pinch/double-tap).
- Feature widgets: `templates_tab.dart`, `filters_tab.dart`, `overlays_tab.dart`, `timeline_tab.dart`, `style_tab.dart`, `smart_review_sheet.dart`, `brand_kit_manager_sheet.dart`, `personal_dictionary_sheet.dart`, `export_dialog.dart`, `settings_dialog.dart`.

### Phase 6, 7 & 8 — Tests, Real Visual Verification & Docs
- Expand automated unit/persistence/alignment/rendering tests across 6 test files.
- Render real sample commercial clips & extract PNG frames via local FFmpeg + `libass` on real footage to visually verify Arabic shaping, filters, outlines, rotation, overlays, and logos.
- Run comprehensive Python static Dart audit & deliver all 9 required documentation files in `docs/`.
