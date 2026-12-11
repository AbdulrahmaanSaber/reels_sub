# ReelsSub 2.0 Changelog

## [2.0.0+2] — Local Branch `feat/reelssub-2.0` (2026-12-11)

### Added
- **Project-Oriented Consumer UX (`Quick Mode` + `Pro Mode`)**:
  - Redesigned `HomeScreen` with Recent/Draft/Exported project cards, missing-video recovery, rename/duplicate/delete, Quick Start with commercial templates, and active Brand Kit indicator.
  - Bilingual **Arabic (default RTL) & English** localization (`AppLocalizations`) + Light/Dark/System themes (`AppTheme`).
  - `Quick Mode` default workflow (Templates, Filters, Hook & Brand, Text & Review) + seamless `Pro Mode` toggle (+ Style, Timeline, Overlays) sharing unified `Undo/Redo` (`EditorHistory`).
- **14 Commercial Caption Presets & 6 One-Tap Commercial Templates**:
  - Presets including `Orange Sticker Pop` (`Lalezar`, `#FF7A00`, `#FFFFFF` outline, deterministic `\frz`), `Golden Karaoke Focus` (`#FF8C00` active, 45% `#FFFFFF` inactive), `Bold White Sticker`, `Commercial Price Impact`, `Modern Street Promo`, `Minimal Commercial`, plus 8 refined presets.
  - One-tap composite templates: `Street Offers`, `Fresh Products`, `Daily Promotions`, `Viral Shop Reel`, `Premium Business`, `Outdoor Market`, plus user-saved custom templates.
- **Egyptian Commercial Speech Intelligence**:
  - Spoken Egyptian number/price/unit formatting (`مية وخمسين جنيه` → `150 جنيه`, `اتنين ونص كيلو` → `2.5 كيلو`, `خصم خمسة وعشرين في المية` → `خصم 25%`) with Western/Arabic-Indic numeral toggle.
  - `WordAlignmentService` anchor-preserving timing alignment (`isEstimatedTiming`).
  - `GroupingMode.smart` keeping price+currency, quantity+unit, and negation phrases together.
  - `PersonalDictionaryService` whole-word/phrase rules + vocabulary hints injected into online/offline prompts.
  - `SmartReviewService` + `SmartReviewSheet` prioritizing price/numeric discrepancies with 1-tap audio snippet playback and pre-export non-blocking warning.
- **Independent Overlays, Brand Kits, Video Color Filters & Safe Zones**:
  - Layer-1 ASS overlays (`Opening Hook / POV`, promo badges, contact info bar) and transparent PNG logo watermarks.
  - `BrandKitManagerSheet` for saving reusable shop name, logo, colors, font, WhatsApp/phone, vocabulary, and template defaults.
  - Non-destructive `VideoFilterConfig` (6 commercial filters + Original, 0–100% intensity slider, optional manual color offsets, optional subtle motion zoom, before/after hold toggle).
  - Configurable `SafeZoneOverlay` for Instagram Reels, Facebook Reels, TikTok, and YouTube Shorts.
  - Lightweight `TimelineTab` (global sync offset +/- 100ms/250ms/500ms, per-block bounds, pause/silence scan).
  - Simplified `ExportDialog` (`720p` / `1080p` / `Original`, burned MP4 / standalone `.srt` / `.ass`, and real-pipeline `5s` Export Preview).
- **3 Additional OFL Arabic Fonts**:
  - Bundled `Lalezar-Regular.ttf`, `ArefRuqaa-Bold.ttf`, and `IBMPlexSansArabic-Bold.ttf` alongside `Cairo-Bold.ttf`, `Tajawal-Bold.ttf`, and `Alexandria-Bold.ttf`.

### Fixed
- Resolved a real `libass` mixed-script bug discovered during local FFmpeg visual rendering where prepending raw `\u200F` directly before leading Latin characters (e.g., `POV:`) corrupted Latin glyphs across bundled fonts; fixed with Unicode `RLI`/`LRI`/`PDI` isolates (`\u2067\u2066...\u2069`).
- Scoped high-frequency video playback position updates in `EditorScreen` via `ValueNotifier` so timeline playhead and live overlay update without rebuilding the entire editor tree.
- Separated caption/logo rendering from video color filters so white caption outlines remain neutral white during warm grading.
- Added atomic `.tmp` + rename saves and failure cleanup for aborted FFmpeg renders.
