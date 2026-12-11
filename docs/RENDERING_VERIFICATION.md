# ReelsSub 2.0 Visual & FFmpeg/libass Rendering Verification Report

## Test Environment
- **Source Video**: Real portrait Egyptian Arabic commercial reel `/home/abdofci/Downloads/WhatsApp Video 2026-12-11 at 2.52.04 PM.mp4` (`480x864`, `93.03s`, H.264). Source file was never modified.
- **FFmpeg Engine**: `/usr/bin/ffmpeg` with `--enable-libass --enable-libfribidi --enable-libx264` (`libass9 0.14.0`, `libfribidi0 1.0.8`, `libharfbuzz0b 2.6.4`).
- **Fonts**: Bundled static OFL `.ttf` fonts from [assets/fonts/](file:///opt/odoo19/reels_sub/assets/fonts) (`Lalezar-Regular.ttf`, `Cairo-Bold.ttf`, `Alexandria-Bold.ttf`, `Tajawal-Bold.ttf`, `ArefRuqaa-Bold.ttf`, `IBMPlexSansArabic-Bold.ttf`). `libass` `fontselect` confirmed every family resolved to the bundled `.ttf` file rather than falling back for Arabic glyphs.
- **Verified Frame Artifacts**: Saved outside the Git repo under the scratch visual-verification folder (`orange_sticker_vibrant.png`, `golden_karaoke_warm.png`, `price_impact_outdoor.png`, `before_original.png`).

---

## Visual Verification Cases & Findings

### 1. Real Bug Discovered & Fixed: `libass` Mixed RTL + Leading-Latin Corruption (`POV:`)
- **Initial Observation (Render Pass 1)**:
  - On `orange_sticker_vibrant.png`, an Opening Hook starting with ASCII Latin inside an Arabic line (`\u200FPOV: لما تلاقي عروض طيور بالسعر ده`) rendered `POV:` as corrupted glyphs (`È Ê Ì Â` / `S R Y w`), while trailing or mid-line Latin (`Fresh عرض ...` vs `عرض ... Fresh`) worked cleanly.
  - A controlled 7-row `libass` diagnostic sheet isolated the trigger: raw `U+200F` (RLM) placed immediately before a leading ASCII token causes glyph index shifting in `libass 0.14`/FriBidi+HarfBuzz across **all** bundled fonts (`Cairo`, `Alexandria`, `Lalezar`, `IBM Plex Sans Arabic`).
- **Fix Implemented & Verified**:
  - Updated [ass_generator.dart](file:///opt/odoo19/reels_sub/lib/services/ass_generator.dart) to wrap leading-Latin mixed Arabic lines in Unicode directional isolates (`\u2067\u2066POV:\u2069 ...\u2069`) instead of raw `\u200F`.
  - **Re-Render Result (Pass 2)**: `POV: لما تلاقي عروض طيور بالسعر ده` rendered crisp, properly shaped, with `POV:` anchored cleanly in RTL flow and zero corrupted glyphs.

### 2. Hook vs. Top-Right Logo Spacing Refinement
- **Initial Observation (Pass 1)**: Opening Hook default `posY = 0.17` placed text close to the top-right logo (`posY = 0.11`, `scale = 0.18`).
- **Fix Implemented & Verified**: Refined Opening Hook default `posY` to `0.21` in [overlay_layer.dart](file:///opt/odoo19/reels_sub/lib/models/overlay_layer.dart) and Logo defaults to `posX = 0.85, posY = 0.09, scale = 0.14` across `OverlayLayer` and [brand_kit.dart](file:///opt/odoo19/reels_sub/lib/models/brand_kit.dart). Re-rendered frame showed clean separation between top-right PNG logo and Opening Hook text.

### 3. Caption Outline Color Isolation Under Warm Filters
- **Measurement**: Sampled lower-third caption outline pixels in `orange_sticker_vibrant.png` (`Vibrant Shop` filter active before PNG overlay and `libass`).
- **Measured Result**: `736` pure outline pixels measured average RGB = `(253.2, 253.2, 252.8)` (`|R - B| = 0.4`), confirming that video color grading does **not** tint white caption outlines.

### 4. Multi-Preset Visual Checks (All 4 Frames Inspected)
| Sample Render | Preset + Filter | Resolution & A/V Sync (`ffprobe`) | Elapsed (`4s` clip) | Visual Verdict |
| :--- | :--- | :--- | :---: | :--- |
| `orange_sticker_vibrant` | `Orange Sticker Pop` (`Lalezar`, `\frz-3.2`) + `Vibrant Shop` + Layer-1 `POV` Hook + PNG Logo | `480x864`, `4.022s`, `2` streams (video+audio) | `2.57s` | Crisp yellow/orange sticker fill, pure white outline, clean connected Arabic, crisp logo & Hook after RLI/LRI fix |
| `golden_karaoke_warm` | `Golden Karaoke Focus` (`Cairo`, `#FF8C00` active, `45%` white `&H8C&`) + `Warm Fresh` | `480x864`, `4.022s`, `2` streams (video+audio) | `2.18s` | Active word `البانيه` stands out clearly in warm orange; inactive words cleanly dimmed to 45% opacity; natural warm tones on poultry footage |
| `price_impact_outdoor` | `Commercial Price Impact` (`Alexandria`, mixed `100% Fresh عرض 5 أجواز \N بـ 1300 جنيه`) + `Outdoor Clarity` | `480x864`, `4.022s`, `2` streams (video+audio) | `2.41s` | Zero clipping, connected Arabic, balanced mixed English+numbers LTR runs inside RTL line, high readability |
| `before_original` | No filter, no overlays (reference frame) | `480x864` | — | Direct visual baseline confirming non-destructive natural enhancements in filtered samples |

---

## Flutter Live Preview vs. Export Consistency Notes
- **Canonical Alignment**: Both `LiveCaptionOverlay` and `AssGenerator` consume `CanonicalRenderSpec` for resolution-independent sizing, deterministic rotation, and emphasis scaling.
- **Verified on Local `ffmpeg + libass`**: Real burned-in `.ass` export pipeline, font shaping, color isolation, and `5s` clip `-ss` sync.
- **Still Pending on Physical Android Device**: Visual side-by-side comparison of live `Flutter` UI `ColorFiltered` + `LiveCaptionOverlay` preview vs. `ffmpeg_kit_flutter_new` burned MP4 on device displays (cannot run Flutter GUI locally due to zero-local-Flutter constraint).
