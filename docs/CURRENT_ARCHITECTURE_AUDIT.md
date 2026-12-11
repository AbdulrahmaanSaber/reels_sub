# ReelsSub — Baseline Architecture Audit (Before v2.0 Upgrade)

**Repository:** `/opt/odoo19/reels_sub`  
**Audit Commit:** `76cff01` (branch `main`, clean working tree except untracked `promo_video/package-lock.json`)  
**App Version:** `1.0.0+1` (`sdk: ^3.10.0`)  
**Tooling Environment:** Zero local Flutter/Dart/Android SDK (verified statically + remote GitHub Actions CI `ubuntu-latest`, Flutter `3.50.2`, Dart `3.14.2`, Java 17, Gradle `9.5.0`, AGP `9.3.1`); local `/usr/bin/ffmpeg` and `/usr/bin/ffprobe` available with `ass`, `eq`, `colorbalance`, `unsharp`, `overlay`, `scale`, `zoompan`, and `silencedetect`.

---

## 1. Existing Architecture & Inventory

### State Management & Providers
- **Framework:** `flutter_riverpod: ^3.5.0` using modern Riverpod 3 `Notifier` / `NotifierProvider` (`SettingsNotifier`, `EditorNotifier`).
- **Settings (`lib/providers/settings_provider.dart`, `lib/services/settings_service.dart`):** Persisted in `SharedPreferences`: Online/Offline mode, Groq API key, Gemini API key, Gemini model (`gemini-3.5-flash-lite` default + auto-migration for retired `2.5-*`), `geminiAutoFixEnabled`, `geminiSendAudio`, and `OfflineWhisperModel` (`smallQ5`, `mediumQ5`, `largeV3TurboQ5`).
- **Editor State (`lib/providers/editor_provider.dart`):** Ephemeral in-memory `EditorState` holding active `videoPath`, `VideoMetadata`, `List<CaptionBlock>`, `SubtitleStyleConfig`, live `TranscriptionReport`, chunked offline progress, and export progress.

### Transcription & Normalization Pipeline
- **Online Pipeline (`stt_service.dart` + `gemini_proofread_service.dart`):**
  - FFmpeg extracts 16 kHz mono MP3.
  - Groq `whisper-large-v3-turbo` returns `verbose_json` word-level timestamps.
  - Gemini (`gemini-3.5-flash-lite` default with `thinkingConfig: {thinkingLevel: MINIMAL}`, `maxOutputTokens: 16384`, `responseSchema`) proofreads indexed words (`[{"i": int, "w": string}]`) with inline MP3 context, index-safe partial merge (>=70% coverage), 404 self-heal, 503/empty/timeout failover, and 429 text-only retry.
- **Offline Pipeline (`local_whisper_service.dart` + `egyptian_normalizer.dart`):**
  - FFmpeg extracts 16 kHz mono PCM WAV (5s test preview or 20s chunks for >25s videos).
  - `whisper_ggml_plus: ^1.5.2` transcribes locally (`vadMode: disabled`, `vadModelPath: ''` avoiding `nlohmann::json` null crash).
  - `EgyptianDialectNormalizer` converts Arabic-Indic digits to Western digits and fixes basic colloquial words + strips CJK/bracket hallucinations.

### Rendering & Export Pipeline
- **Preview (`lib/widgets/live_caption_overlay.dart`):** Flutter `RichText` stroke+fill stack driven by `EditorScreen._onPlayerTick`.
- **ASS Generator (`lib/services/ass_generator.dart`):** Pure Dart UTF-8 ASS generator adapting `PlayResX`/`PlayResY` (`1080x1920` / `1920x1080`), RLM (`\u200F`) hints on Arabic/digit lines, `\N` breaks, regex auto-highlight (`\d+|جنيه|كيلو|أجواز|عرض|خصم|بلاش|بدل`), 6 templates, and 6 animations.
- **FFmpeg Export (`lib/services/ffmpeg_service.dart`):** `ffmpeg_kit_flutter_new: ^5.0.0` (`full-gpl` with `libass`, `fribidi`, `harfbuzz`) burns ASS with bundled static TTFs via `fontsdir`, `libx264 -crf 18 -preset fast -c:a copy`, saves via `gal`, shares via `share_plus`.

### Android & CI Baseline
- `minSdk = 24`, `targetSdk = 35`, `useLegacyPackaging = true`, split-per-ABI APKs (`arm64-v8a` ~37.55 MB, `armeabi-v7a` ~56.84 MB) signed and verified with `apksigner` on GitHub Actions (`build-apk.yml`).

---

## 2. Actual Architectural Gaps Identified

1. **No Project Persistence or Crash Recovery:** Closing the app or picking another video immediately discards transcripts, edits, styling, and blocks; users cannot resume drafts or re-export without re-transcribing.
2. **Whole-Screen Rebuilds During Playback (`EditorScreen._onPlayerTick`):** Calling `setState(() { _positionSeconds = pos; })` every ~20ms rebuilds the entire `EditorScreen` including the bottom `TabBarView` rather than scoping updates to the video playhead/overlay.
3. **Preview vs. ASS Divergence Risk:** Horizontal dragging, deterministic per-block rotation, box padding, inactive-word opacity, shadows, overlays, and color filters lacked a single shared canonical geometry/style specification (`CanonicalRenderSpec`).
4. **Lost Raw ASR vs. AI Correction Separation:** `EditorNotifier` overwrites `tokens` in place after Gemini runs (`rawTokens` only kept as joined string in `TranscriptionReport`), making word-level review of price/number discrepancies impossible.
5. **Strict Word-Count Coupling in `updateBlockFromEditableText` & No Alignment:** Editing words that changes word count immediately discards all original per-word timestamps in that block using linear redistribution instead of anchor-preserving alignment.
6. **Limited Grouping Intelligence:** `CaptionEditorLogic.autoGroupTokens` only checks `maxWordsPerBlock` and silence gaps, potentially splitting `150` from `جنيه` or `3` from `كيلو` across two blocks.
7. **Consumer UX & Technical Friction:** English-only UI with prominent `Re-STT`, `Pipeline Logs`, API/model settings, and zero onboarding for non-technical shop owners (no Quick/Pro split, no Brand Kits, no Opening Hooks/POV, no Video Color Filters, no Undo/Redo, no Personal Dictionary, no Safe Zones, no Export Resolution selector).
8. **Missing Arabic Commercial Display Fonts:** Only `Cairo`, `Tajawal`, `Alexandria` were bundled; heavy display fonts suitable for viral sticker captions (`Lalezar`, `Aref Ruqaa`, `IBM Plex Sans Arabic`) were absent.
