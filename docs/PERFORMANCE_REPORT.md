# ReelsSub 2.0 Performance & Resource Management Report

## Measurement Boundaries
- **Verified Locally**: Native desktop `/usr/bin/ffmpeg` encode timings on short `4.0s` `480x864` clips and single-pass filter-graph efficiency.
- **Architectural / Not Yet Benchmarked on Android Hardware**: Flutter widget frame times, on-device `whisper_ggml_plus` thermal/RAM usage, and physical device MediaCodec/libx264 encode speeds (awaiting APK install on Android hardware).

---

## Implemented Performance Optimizations

### 1. Eliminated Full-Editor Rebuilds During Playback
- **Issue Audited in v1**: Video playback ticks triggered Riverpod state updates on top-level `EditorState`, rebuilding the entire tab bar, timeline, controls, and overlay tree ~10–30x/second.
- **ReelsSub 2.0 Architecture**: [editor_screen.dart](file:///opt/odoo19/reels_sub/lib/screens/editor_screen.dart) uses a dedicated `ValueNotifier<double>` (`_positionNotifier`) and `ValueNotifier<bool>` (`_isPlayingNotifier`). Only the playhead scrubber, time label, and `LiveCaptionOverlay` listen to playback ticks.

### 2. Live Color Filter Preview Without Re-Encoding
- Switching filters (`Vibrant Shop`, `Warm Fresh`, `Outdoor Clarity`, etc.), scrubbing intensity (`0–100%`), or holding the `Before / After` toggle applies a lightweight Flutter `ColorFilter.matrix` on the preview surface only. No FFmpeg render runs until the user taps **Preview 5s Render** or **Export**.

### 3. Single-Pass Export Filter Graph
- Color enhancement, optional motion zoom, safe downscale (never upscaling source), logo compositing, and `libass` subtitle rendering execute in a single FFmpeg decode/encode pass (`buildBurnCommandGraph`), avoiding intermediate uncompressed/re-encoded files.

### 4. Local FFmpeg Rendering Measurements (Host Linux CPU, `480x864` `4.0s` Clips)
- `Orange Sticker Pop` + `Vibrant Shop` (`colorbalance` + `eq` + `unsharp`) + PNG `overlay` + `libass`: **`2.57s`** (`libx264`, `-crf 18`, `-preset fast`).
- `Golden Karaoke Focus` + `Warm Fresh` + `libass`: **`2.18s`**.
- `Commercial Price Impact` + `Outdoor Clarity` + `libass`: **`2.41s`**.

### 5. Disk, Cache & Lifecycle Safety
- **Debounced Auto-Save**: Edits coalesce over an `800ms` debounce window in `EditorNotifier` before atomic `.tmp` + rename writes in `ProjectStorageService`, preventing continuous disk writes during position drags or sliders.
- **Atomic Temp Cleanup**: Cancelled or failed FFmpeg renders delete partial output files (`_safeDeleteOutput`), and source videos are referenced in-place without duplication into app JSON storage.
- **No Unnecessary Re-Transcription**: Template changes, filters, overlays, Brand Kits, undo/redo, and re-opening saved drafts never invalidate cached `originalAsrTokens` / `aiCorrectedTokens` unless **Regenerate Captions** is explicitly tapped.
