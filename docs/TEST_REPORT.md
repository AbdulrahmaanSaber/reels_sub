# ReelsSub 2.0 Automated Test & CI Verification Report

## Verification Environment & Scope
- **CI Platform**: GitHub Actions (`ubuntu-latest`, Flutter `3.50.3` stable, Java `17.0.21-2`, Android CMake `3.22.1`, Build-Tools `37.0.0`).
- **Verified Green Run**: [`48884239697`](https://github.com/AbdulrahmaanSaber/reels_sub/actions/runs/48884239697) on branch `feat/reelssub-2.0` (verified code+tests+APK commit: `6b67435`).
- **Local Machine Verification**: Local Python static audits + real native `/usr/bin/ffmpeg` (`libass 0.14.0`, `libfribidi 1.0.8`, `libharfbuzz 2.6.4`) visual rendering & `ffprobe` stream sync verification.
- **Not Yet Executed**: Physical Android phone / Android emulator runtime UAT (pending installation of the built APKs onto a test device).

---

## 1. Static Analysis Results (`flutter analyze --no-fatal-infos`)
- **Result**: **PASSED (0 errors, 0 warnings)**.
- **Informational Messages (29 infos)**:
  - **28 baseline Flutter `3.50.3` deprecation infos** (`deprecated_member_use` on `package:flutter/material.dart`, `GlobalMaterialLocalizations`, and `GlobalCupertinoLocalizations` introduced upstream after Flutter `v3.47.0-0.0.pre` preview split into `material_ui` / `cupertino_ui`).
  - **1 style suggestion** (`use_null_aware_elements` at `lib/services/ffmpeg_service.dart:334`).
  - Previously discovered analyzer issues resolved and verified in CI (`SynchronousFuture` import in `app_localizations.dart`, `ValueListenable` import in `timeline_tab.dart`, unused `playResX` in `live_caption_overlay.dart`, `SubtitleStyleConfig` / `VideoMetadata` test alignment).

---

## 2. Automated Test Suite Results (`flutter test -r expanded`)
- **Result**: **PASSED — 56/56 tests passed in 12s (`0` failures, `0` skipped)**.

| Test File | Passing Cases | Coverage Verified in CI |
| :--- | :---: | :--- |
| [ass_generator_test.dart](file:///opt/odoo19/reels_sub/test/ass_generator_test.dart) | 9 | ARGB→ASS BGR hex, `PlayRes`, cumulative/wordByWord/karaoke/focusFade (`\alpha&H8C&`)/boxHighlight/fullBlock, `Orange Sticker Pop` (`Lalezar`, `#FF7A00`, `#FFFFFF` outline, deterministic `\frz`), `Golden Karaoke Focus`, `Commercial Price Impact`, Layer-1 Hook with `RLI/LRI` isolates (`\u2067\u2066POV:\u2069`), standalone `.srt` generation |
| [caption_editor_logic_test.dart](file:///opt/odoo19/reels_sub/test/caption_editor_logic_test.dart) | 5 | Auto-grouping, 5+2 smart line split, Enter `\n` round-trip, redistribution with 1.4x final hold, cursor split & merge |
| [egyptian_normalizer_test.dart](file:///opt/odoo19/reels_sub/test/egyptian_normalizer_test.dart) | 4 | Arabic digit/spelling normalization, hallucination filtering, `LocalWhisperService.segmentsToWordTokens`, `formatSpokenEgyptianNumbers` (`150 جنيه`, `3 كيلو`, `2.5 كيلو`, `خصم 25%`, conversational `"واحد صاحبي"` untouched), Western/Arabic-Indic numerals |
| [gemini_proofread_service_test.dart](file:///opt/odoo19/reels_sub/test/gemini_proofread_service_test.dart) | 11 | Model selection, 404 self-heal model discovery, length mismatch fallback, HTTP error fallback, >=70% partial index merge, thought-part stripping, 429 audio->text retry, diffs, 503/empty failover to `gemini-3.5-flash-lite`, HTTP 400 `thinkingConfig` retry, `vocabularyHints` payload injection |
| [word_alignment_and_grouping_test.dart](file:///opt/odoo19/reels_sub/test/word_alignment_and_grouping_test.dart) | 5 | `WordAlignmentService` same-length + anchor preservation (`isEstimatedTiming` without downstream shift), `GroupingMode.smart`, `shiftAllTimings` clamping, `updateBlockTiming` overlap/inversion guards |
| [project_and_features_test.dart](file:///opt/odoo19/reels_sub/test/project_and_features_test.dart) | 9 | `ReelProject` JSON & v0→v1 migration (including `updatedAtMs` backfill), `ProjectStorageService` save/list/rename/duplicate/delete, `EditorHistory` undo/redo & `maxDepth`, `PersonalDictionaryService` whole-word/phrase rules, `SmartReviewService` high-severity price diff & non-fabricated `modelConfidenceValue`, `BrandKit`, `CommercialTemplate`, `VideoFilterConfig`, `FFmpegService.buildBurnCommandGraph` order, `parseSilenceDetectLogs` |
| [regression_checks_test.dart](file:///opt/odoo19/reels_sub/test/regression_checks_test.dart) | 10 | Concurrent `saveProject` race safety (8 parallel saves), `.tmp` cleanup preserving `.json`, `isSourceVideoAccessible`, HTTP 403 invalid key fallback, duplicate/out-of-range Gemini indices, `Offline` settings flag, Egyptian fractions (`2.75 كيلو`), rotated portrait `VideoMetadata` (`1920x1080` rot `90°` → `1080x1920`), safe-zone exclusion from ASS export, `0%`/`100%` filter intensity & zero-upscale `buildBurnCommandGraph` |
| [widget_ui_test.dart](file:///opt/odoo19/reels_sub/test/widget_ui_test.dart) | 3 | `HomeScreen` Arabic RTL & `EN` live locale switch on `360x640` with zero overflow, `EditorScreen` Quick Mode (`4` tabs) -> `Street Offers` smart-regrouping -> `Warm Fresh` filter -> Pro Mode (`6` tabs) state continuity on `360x640` with zero overflow, `ExportDialog` reopened project showing high-severity price warning + `720p`/`1080p`/`.SRT`/`.ASS` controls |

---

## 3. UI & Code Issues Discovered & Resolved During CI Verification
1. **360px Small-Phone Header Overflow (`lib/widgets/templates_tab.dart:113`)**: Widget test caught a `71px` `RenderFlex` right overflow between `captionPresets` and `saveCustomTemplate`. Fixed by giving the title `Expanded(..., maxLines: 2, overflow: TextOverflow.ellipsis)` and compacting button padding; re-verified with 0 overflows.
2. **Legacy v0 Project `updatedAtMs` Migration (`lib/models/reel_project.dart:173`)**: Backfilled `map['updatedAtMs'] ??= map['createdAtMs']` in `migrateJson`.
3. **Eager Startup Font Copy & Background I/O Separation (`lib/providers/projects_provider.dart`, `lib/providers/editor_provider.dart`)**: Deferred font extraction to export-time (`exportBurnedVideo`) / video load and introduced Riverpod DI providers (`projectStorageProvider`, `enableBackgroundInitProvider`) for deterministic headless widget tests.
4. **Analyzer Hygiene**: Added scoped `show SynchronousFuture` / `show ValueListenable` imports and removed unused `playResX`.

---

## 4. Verified Release APK Builds (Split Per ABI)
- **arm64-v8a APK**:
  - Artifact: `ReelsSub-arm64-v8a-APK` (`app-arm64-v8a-release.apk`)
  - Size: **`40,546,099` bytes (`39 MiB`)**
  - Manifest (`aapt2`): `package: name='com.reelssub.app' versionCode='2002' versionName='2.0.0' targetSdkVersion='35' native-code='arm64-v8a'`
  - Native `.so` libraries (`15`): `libapp.so`, `libflutter.so`, `libavcodec.so`, `libavfilter.so`, `libavformat.so`, `libavutil.so`, `libffmpegkit.so`, `libwhisper.so`, etc.
  - Signature (`apksigner`): **Verifies** via APK Signature Scheme v2 (`CN=ReelsSub, OU=Mobile, O=ReelsSub, L=Cairo, ST=Cairo, C=EG`, cert SHA-256 `4a0e009cd07f015157d4275b476fc0d151a409b185e6bcb54552c0ef2c27d91f`).
- **armeabi-v7a APK**:
  - Artifact: `ReelsSub-armeabi-v7a-APK` (`app-armeabi-v7a-release.apk`)
  - Size: **`60,928,239` bytes (`59 MiB`)**
  - Manifest (`aapt2`): `package: name='com.reelssub.app' versionCode='1002' versionName='2.0.0' targetSdkVersion='35' native-code='armeabi-v7a'`
  - Native `.so` libraries (`23`, including NEON `.so` variants + `libwhisper.so`, `libffmpegkit.so`).
  - Signature (`apksigner`): **Verifies** via APK Signature Scheme v2 (same release keystore certificate).
