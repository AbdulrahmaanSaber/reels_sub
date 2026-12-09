# ReelsSub

Android MVP app in Flutter for creating, styling, and burning Arabic (Egyptian dialect) Reels subtitles locally into videos using FFmpeg + `libass`.

## Features
- **Stage 1 (Exact Timestamps)**: Extracts 16 kHz mono MP3 audio via FFmpeg and transcribes with Groq Whisper (`whisper-large-v3-turbo`) at word-level granularity, plus offline **Demo** and **Import .SRT** modes.
- **Stage 2 (Egyptian Arabic Proofreading)**: Optional Gemini 2.5 Flash JSON proofreading that fixes Egyptian colloquial spelling, weights, and prices while strictly preserving word array length and timestamps.
- **CapCut-Style Editor**: Live RTL video overlay with vertical drag positioning (`marginV`), multiline editing (Enter inserts `\N` line breaks), split at cursor, merge with next, and per-block or keyword auto-highlighting.
- **Local Burn-in**: Generates UTF-8 `.ass` files with bundled Bold Arabic fonts (`Cairo`, `Tajawal`, `Alexandria`) and burns them locally via `ffmpeg_kit_flutter_new` (`libass` + `fribidi` + `harfbuzz` + `libx264`).

## CI Build
Every push to `main` triggers `.github/workflows/build-apk.yml` to run `flutter analyze`, `flutter test`, and `flutter build apk --release`, uploading `ReelsSub-APK` as an artifact.
