# Clean Ray (`v0.1.0`)

Privacy metadata sanitizer & universal image converter ray gun for macOS — part of the **Arsenal Ray Guns** family (`Mk.VI Type-II Harmonic Phaser`).

## Formats & Privacy Controls
- **JPG (`92% · Limpo`)** — Universal sRGB JPEG with zero GPS/EXIF/IPTC/TIFF
- **PNG (`Sem perda`)** — Lossless sRGB PNG preserving transparency, stripped of metadata
- **AVIF (`Web leve`)** — Compact modern web output (falls back cleanly to HEIC if AVIF encoder unavailable)
- **Privacy (`GPS+EXIF OFF`)** — Re-renders upright sRGB pixels with all private dictionaries nulled
- **Date (`MANTER DATA`)** — Optionally preserves original file creation/modification timestamps
- **Desktop Ray Gun (`⌥⌘K`)** — Shoot any image across Desktop and all 4 Finder views

## Build & Test
```bash
swift test
./Scripts/build-app.sh
```
