# Melopii

**Melopii** is a high-precision Android music player and real-time DSP audio engine built with **Flutter**, **Rust** (`symphonia` + `oboe`), and **Kotlin**. Designed around fluid spring/morph physics, a 64-bit internal DSP pipeline, and a reactive visualizer engine, Melopii pairs audiophile-grade playback with a clean, expressive interface.

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                   Flutter UI Layer (Dart)                   │
│  • Morphing Player (Tile <-> Mini-Bar <-> Full Player)      │
│  • Library Browser (Category List, Folders, Albums, Grid)   │
│  • Dual-Tab Equalizer & Decks (10-Band ISO, FX, Limiter)    │
│  • Reactive Milkdrop-Style Visualizers & LRC/Online Lyrics  │
└──────────────────────────┬──────────────────────────────────┘
                           │ dart:ffi (Zero-Copy / Pre-Alloc)
┌──────────────────────────▼──────────────────────────────────┐
│                 Rust Audio & DSP Engine                     │
│  • Symphonia Multi-Codec Decoder (FLAC, MP3, AAC, OGG, WAV) │
│  • 64-bit Biquad 10-Band ISO EQ + Tone + Loudness Contour   │
│  • Echoic/Angelic Virtualizer & 6-Knob Reverb/Echo Tank     │
│  • 3D Azimuth Rotation, Granular Pitch Shift, Soft Limiter  │
│  • Real-Time 48-Bin DFT Spectrum & Peak Telemetry           │
│  • Oboe Low-Latency Android Audio Output + Gapless/Crossfade│
└──────────────────────────┬──────────────────────────────────┘
                           │ MethodChannel
┌──────────────────────────▼──────────────────────────────────┐
│               Android Platform Layer (Kotlin)               │
│  • Foreground MediaSession Service & Lockscreen Art         │
│  • Quick Settings Tile, Audio Focus & Headset/BT Resume     │
│  • AutoEQ SQLite Database & System Global DSP Bridge        │
└─────────────────────────────────────────────────────────────┘
```

---

## Key Features

### 1. Real-Time Rust DSP Engine (`rust/src/dsp.rs`, `rust/src/player.rs`)
- **10-Band ISO Graphic Equalizer** (`31 Hz – 16 kHz`) with 64-bit biquad peaking filters, `-15 dB` to `+15 dB` preamp, and **AutoEQ** headphone profile lookup.
- **Tone & Output**: Bass low-shelf (`100 Hz`), Treble high-shelf (`8 kHz`), Master Volume, and anti-clipping **Soft Limiter**.
- **Master Deck**:
  - **Balance** (`L100 – Center – R100`)
  - **Virtualization** (decorrelated early reflections + subtle LFO shimmer for an echoic/angelic spatial stage)
  - **Tempo** (`0.50x – 2.00x`)
- **6-Knob Reverb & Echo Deck**: `Room Size`, `Damping`, `Pre-Delay` (`0–150 ms`), `Stereo Width`, `Echo Decay`, and `Wet Mix`.
- **Advanced Deck**:
  - **3D Sound Rotation**: Smooth azimuth panning + Interaural Time Difference (ITD) orbiting.
  - **Pitch Shift**: Real-time Hann-windowed dual-head pitch shifter (`-12` to `+12` semitones) independent of tempo.
  - **Loudness**: Dynamic Fletcher-Munson contour + makeup gain.
- **Sound Enhancement Modes**:
  - **Sound Boost**: Clean upward gain with smooth `tanh` soft-saturation and brickwall safety limiting (no digital clipping).
  - **Sound Optimize**: `28 Hz` sub-sonic rumble high-pass filter, `-1.5 dB` anti-mud dip (`260 Hz`), and `+2.0 dB` air clarity shelf (`9 kHz`).

### 2. Morphing Player & Visualizer Engine (`lib/widgets/morphing_player.dart`, `lib/widgets/milk_visualizer.dart`)
- **Playlist-to-Player Morphing**: Tapping a track expands the player directly from the track tile; swiping down returns to the active playing list (folder, album, artist, or playlist) and shrinks back into the tile while the mini-player slides up from the bottom bar.
- **100+ Reactive Visualizer Presets** across 8 styles with 3 display modes (`Overshadow`, `With Album Art / Disc`, `Full Screen`) and auto-advance modes (`Off`, `Random`, `Linear`, `Follow Music`).
- **Disc Mode**: Seamless square-to-vinyl morph, opposite-rotating curved album label, and DJ scratch/scrubbing physics.
- **Clamped Soundwave Seekbars**: Multiple reactive seekbar styles (`Soundwave`, `Center Beam`, `Snake`, `Bars`, `Pill`, `Minimal`) strictly clamped inside their bounds.

### 3. Poweramp-Style Library Navigation (`lib/screens/library_tab.dart`)
- **Root Library List**: Clean category list (`All Songs`, `Folders`, `Folders Hierarchy`, `Albums`, `Artists`, `Genres`, `Playlists`, `Top Rated`, `Queue`) with tinted circular icon badges.
- **Context-Aware Flow**: Swipe down from the player → currently playing list → Back → Main Library.
- **Pinch-to-Zoom & Multi-Select**: Pinch in/out between folders and tracks, long-press album art for quick actions, or long-press rows for batch multi-selection.

---

## Project Structure

```
├── android/                  # Kotlin Android host, MediaSession service, Quick Settings tile
├── lib/
│   ├── main.dart             # App shell, state persistence, FFI/platform orchestration
│   ├── data/                 # Built-in EQ presets & 100+ Milk visualizer configs
│   ├── engine/               # Dart FFI bindings (soundwebs_ffi.dart), art cache, telemetry
│   ├── screens/              # LibraryTab, EqTab (Equalizer + Decks & FX), SettingsTab
│   ├── theme/                # Adaptive Material You frosted glass theme & spring helpers
│   └── widgets/              # MorphingPlayerOverlay, WaveSeekbar, EqCurveView, RotaryKnob
└── rust/
    ├── Cargo.toml            # soundwebs_engine crate (cdylib)
    └── src/
        ├── lib.rs            # C ABI FFI exports
        ├── dsp.rs            # 64-bit DSP pipeline, 6-knob reverb, 3D/pitch/virtualizer
        └── player.rs         # Symphonia decoder, gapless/crossfade, Oboe stream
```

---

## Building From Source

### Prerequisites
- **Flutter SDK** (`>= 3.24`) & **Dart**
- **Rust** (`rustup` + `aarch64-linux-android` target + Android NDK)
- **Android SDK** (API 35) & **JDK 17**

### 1. Build the Rust Native Library (`arm64-v8a`)
```bash
cd rust
cargo ndk -t arm64-v8a -o ../android/app/src/main/jniLibs build --release
```

### 2. Build the Android APK
```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```
