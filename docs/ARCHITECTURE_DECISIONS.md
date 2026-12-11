# ReelsSub 2.0 Architecture Decisions (ADR Summary)

All decisions below were made to upgrade ReelsSub in-place on `feat/reelssub-2.0` while preserving 100% of v1 online (`Groq + Gemini`), offline (`whisper_ggml_plus`), and `ffmpeg_kit_flutter_new` capabilities.

## ADR-01: Shared `CanonicalRenderSpec` for Preview & Export
- **Decision**: Centralize resolution mapping (`PlayResX`/`PlayResY`), coordinate mapping, emphasis scaling, deterministic rotation seeding (`hash` of `block.id` + `block.start`), and safe-zone defaults inside `lib/models/canonical_render_spec.dart`.
- **Rationale**: Prevents preview/export divergence across 9:16 portrait, 16:9 landscape, and arbitrary Android viewports without duplicating scaling formulas between `LiveCaptionOverlay` and `AssGenerator`.

## ADR-02: Single-Pass FFmpeg Filter Graph Ordering
- **Decision**: Enforce fixed pipeline ordering in `FFmpegService.buildBurnCommandGraph`:
  1. Video color enhancement (`colorbalance` → `eq` → `unsharp`)
  2. Optional subtle video motion zoom
  3. Safe resolution scaling (never upscales source)
  4. Transparent PNG logo/watermark `overlay` compositing
  5. `libass` subtitle rendering (`ass=...:fontsdir=...`) as the final video stage
- **Rationale**: Warm commercial filters (`Warm Fresh`, `Vibrant Shop`, `Cinematic Warm`) enhance product footage without ever tinting white caption outlines, highlight yellow/orange fills, or shop logos.

## ADR-03: Dual-Mode State Continuity (`Quick Mode` & `Pro Mode`)
- **Decision**: Bind both `Quick Mode` (4 tabs) and `Pro Mode` (6 tabs) to the same `EditorNotifier` / `EditorState` and `ReelProject` model.
- **Rationale**: Switching between beginner-friendly `Quick Mode` and advanced `Pro Mode` preserves all captions, edits, overlays, filters, and undo/redo history without re-transcribing or re-creating the project.

## ADR-04: Atomic JSON Draft Persistence & Debounced Auto-Save
- **Decision**: Persist project drafts as versioned JSON files (`schemaVersion = 1`) via `ProjectStorageService` using `.tmp` write + atomic rename under app documents, storing only file path references to videos and thumbnails, triggered on an 800 ms debounce timer.
- **Rationale**: Guarantees crash recovery and zero disk I/O jank during caption drag/slider gestures without storing large video BLOBs in storage.

## ADR-05: Conservative Local Egyptian Dialect & DP Word Alignment
- **Decision**: Keep numeric phrasing conversion (`EgyptianDialectNormalizer.formatSpokenEgyptianNumbers`) scoped to unambiguous number+unit/currency/discount spans, and align modified word lists using `WordAlignmentService` (LCS/Levenshtein anchor preservation).
- **Rationale**: Conversational words (e.g., `واحد صاحبي`) are never altered, real spoken prices are preserved, and inserted/split words estimate only their local bounding interval (`isEstimatedTiming = true`) without shifting downstream timestamps.

## ADR-06: Unicode Directional Isolates (`RLI`/`LRI`/`PDI`) for `libass` Mixed RTL+Latin
- **Decision**: Wrap Arabic lines starting with Latin tokens (such as `POV: لما تلاقي...` or `Fresh عرض...`) in Unicode `\u2067\u2066...\u2069...\u2069` rather than prepending raw `\u200F`.
- **Rationale**: Empirical `libass 0.14` testing across our bundled fonts proved raw `\u200F` directly before leading ASCII characters corrupted Latin glyphs into unrelated glyph indices, while directional isolates preserve both Latin glyphs and RTL flow.

## ADR-07: Evidence-Only Smart Review Flags
- **Decision**: Flag numeric/price diffs, Groq vs. Gemini changes, dictionary rules, and real ASR confidence (`modelConfidenceValue`) when available, leaving `isModelConfidence = false` and `modelConfidenceValue = null` for heuristic checks.
- **Rationale**: Never fabricates fake confidence percentages while prioritizing high-impact commercial errors (prices, quantities, discounts) before export.
