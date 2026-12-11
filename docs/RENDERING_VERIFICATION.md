# ReelsSub 2.0 Visual & FFmpeg/libass Rendering Verification Report

## Test Environment
- **Source Video**: Real portrait Egyptian Arabic commercial reel `/home/abdofci/Downloads/WhatsApp Video 2026-12-11 at 2.52.04 PM.mp4` (`480x864`, `93.03s`, H.264 + AAC). Original file remained untouched.
- **Local FFmpeg/libass**: `/usr/bin/ffmpeg` (`libass9 0.14.0`, `libfribidi0 1.0.8`, `libharfbuzz0b 2.6.4`) + bundled OFL fonts from `assets/fonts/`.
- **Android Native Verification Status**: CI APK inspection confirmed `libffmpegkit.so`, `libavfilter.so`, `libavcodec.so`, `libavformat.so`, `libavutil.so`, `libswscale.so`, and all bundled `assets/fonts/*.ttf` assets are packaged inside both `arm64-v8a` and `armeabi-v7a` release APKs. On-device rendering via `ffmpeg_kit_flutter_new` awaits physical Android phone UAT.

---

## Verified Rendered Samples (All 7 Clips + PNG Frames Visually Inspected)

| Sample Name | Configuration Tested | Output Resolution & A/V Streams (`ffprobe`) | Encode Time | Visual & Technical Findings |
| :--- | :--- | :--- | :---: | :--- |
| `01_orange_sticker_pop` | `Lalezar` `88pt`, `#FF7A00`, white outline `7.5`, deterministic `\frz`, bounce pop | `480x864`, `v_dur=4.000000s`, `a_dur=4.000000s`, `1606 KB` | `1.15s` | Bold Arabic glyphs, thick neutral white outline, clean pop readability (`150 جنيه` Highlight) |
| `02_golden_karaoke_focus` | `Cairo` `74pt`, active `#FF8C00` `88pt`, inactive white at `45%` (`\alpha&H8C&`) | `480x864`, `v_dur=4.000000s`, `a_dur=4.000000s`, `1644 KB` | `1.14s` | Active word `البانيه` crisp in `#FF8C00`; inactive phrase words stably dimmed at `45%`; no horizontal jump |
| `03_commercial_price_impact` | `Alexandria` `76pt` / `96pt`, mixed Arabic/English (`100% Fresh عرض 5 أجواز \N بـ 1300 جنيه`) | `480x864`, `v_dur=4.000000s`, `a_dur=4.000000s`, `1739 KB` | `1.13s` | Connected Arabic letters, clean LTR `100% Fresh` & digits inside RTL flow, strong contrast, zero clipping |
| `04_street_offers` | `Orange Sticker Pop` + `Vibrant Shop` (`colorbalance` + `eq` + `unsharp`) | `480x864`, `v_dur=4.000000s`, `a_dur=4.000000s`, `1913 KB` | `1.67s` | Vibrant colors without highlight clipping; sampled `736` white outline pixels measured avg RGB `(253.2, 253.2, 252.8)` proving filter never tints captions |
| `05_fresh_products` | `Commercial Price Impact` + `Warm Fresh` (`colorbalance` + `eq` + `unsharp`) | `480x864`, `v_dur=4.000000s`, `a_dur=4.000000s`, `1945 KB` | `1.72s` | Natural warm product tone enhancement on poultry footage; yellow/white price lines remain crisp |
| `06_viral_shop_reel` | `Orange Sticker Pop` + `Vibrant Shop` + Layer-1 `POV:` Opening Hook + top-right PNG logo (`0.85, 0.09, scale 0.14`) | `480x864`, `v_dur=4.000000s`, `a_dur=4.000000s`, `2046 KB` | `2.14s` | Opening Hook `POV: لما تلاقي عروض طيور بالسعر ده` shaped cleanly via `RLI/LRI/PDI` isolates; clean separation from top-right PNG logo |
| `07_nonzero_preview_sync` | `-ss 10.00 -t 5.00` output-seeking with caption timed `0:00:10.50 -> 0:00:14.50` | `480x864`, `start_time=0.000000s`, `v_dur=5.000000s` (`300` frames), `a_dur=5.000000s` (`236` frames), `format_dur=5.022s`, `2340 KB` | `1.80s` | `تزامن الدقيقة 10.5 بنجاح` appeared accurately during the `t=10.5s..14.5s` window with synchronized A/V streams |

---

## Resolved Issues & Known Preview/Export Differences
1. **Resolved `libass` Mixed RTL + Leading-Latin Glyph Bug**: Raw `\u200F` (RLM) directly before ASCII tokens (such as `POV:`) corrupted leading Latin glyphs in `libass 0.14`. Replaced with Unicode directional isolates (`\u2067\u2066...\u2069`) in [ass_generator.dart](file:///opt/odoo19/reels_sub/lib/services/ass_generator.dart) and covered by unit tests.
2. **Flutter Live Preview vs. Final FFmpeg Output**:
   - **Live Caption Positioning & Style**: Both Flutter `LiveCaptionOverlay` and `AssGenerator` consume `CanonicalRenderSpec`, while **not yet pixel-compared side-by-side against an Android device Flutter framebuffer** (no Android emulator/device runtime available locally).
   - **Live Color Filters**: In-editor color filters preview in real time using Flutter `ColorFilter.matrix` (`eq` + `colorbalance` approximation). Final sharpness (`unsharp`) and exact color balance curves are applied by FFmpeg during **Preview 5s Render** and **Full Export**.
