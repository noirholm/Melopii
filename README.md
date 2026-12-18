<div align="center">
  <img src="assets/ic_tile_melopii.png" width="128" height="128" alt="Melopii App Icon" />
  <h1>Melopii</h1>
  <p><strong>Audiophile Android Music Player • Real-Time Rust DSP Engine • Hybrid AI Companion</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Version-v0.2.10--beta--nholm-7C4DFF?style=for-the-badge&logo=android&logoColor=white" alt="Version" />
    <img src="https://img.shields.io/badge/Audio_Engine-Rust_Symphonia_%2B_Oboe-B388FF?style=for-the-badge&logo=rust&logoColor=white" alt="Rust DSP" />
    <img src="https://img.shields.io/badge/UI-Flutter_Frosted_Glass-E040FB?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter UI" />
    <img src="https://img.shields.io/badge/ABI-arm64--v8a_(26.5_MB)-651FFF?style=for-the-badge" alt="arm64-v8a" />
  </p>
</div>

---

## ✨ Design Philosophy

**Melopii** pairs a custom **64-bit Rust audio & DSP pipeline** with a fluid, borderless **frosted-glass Material You** interface. Every transition—from tapping a track tile to morphing into the full-screen vinyl/visualizer player, sliding directly across distant tabs, or expanding the inline Sound Search—is driven by spring and ease-out physics tuned for 60–120 Hz Android devices.

<div align="center">
  <table>
    <tr>
      <td align="center"><img src="docs/screenshots/home.png" width="180" alt="Melopii Home" /><br/><sub><b>Home & Personalized Mixes</b></sub></td>
      <td align="center"><img src="docs/screenshots/library.png" width="180" alt="Melopii Library" /><br/><sub><b>Poweramp-Style Library</b></sub></td>
      <td align="center"><img src="docs/screenshots/equalizer.png" width="180" alt="Melopii Equalizer" /><br/><sub><b>64-bit Equalizer & Decks</b></sub></td>
      <td align="center"><img src="docs/screenshots/ai_chat.png" width="180" alt="Melo-Pii AI" /><br/><sub><b>Melo-Pii Hybrid AI & Sound Search</b></sub></td>
    </tr>
  </table>
</div>

---

## 🚀 Key Features

### 1. Real-Time 64-Bit Rust Audio & DSP Engine (`rust/src/dsp.rs`, `rust/src/player.rs`)
- **Multi-Codec Symphonia Decoder + Oboe Output**: Native playback for FLAC, MP3, AAC, OGG, and WAV with gapless playback, crossfade, ReplayGain, and configurable buffer sizes.
- **10-Band / 15-Band / Parametric Equalizer**: 64-bit biquad ISO filters (`31 Hz – 16 kHz`), `-15 dB` to `+15 dB` preamp, and **AutoEQ** headphone profile database.
- **Master, Reverb & 3D Spatial Decks**:
  - **Tone & Output**: Bass (`100 Hz`), Treble (`8 kHz`), Master Volume synced to hardware volume keys, and anti-clipping Soft Limiter.
  - **Master Deck**: Stereo Balance, **Angelic Virtualizer** (decorrelated early reflections + shimmer), and independent **Tempo** (`0.50x – 2.00x`).
  - **6-Knob Reverb & Echo Tank**: Room Size, Damping, Pre-Delay (`0–150 ms`), Stereo Width, Echo Decay, and Wet Mix.
  - **Advanced 3D Deck**: 3D Azimuth Rotation & Distance orbiting (ITD + panning), Granular Pitch Shift (`-12` to `+12` semitones), and Fletcher-Munson Loudness contour.
- **Sound Enhancement**: Clean **Sound Boost** (`tanh` soft-saturation + brickwall safety limiter) and **Sound Optimize** (`28 Hz` sub-sonic filter, anti-mud dip, and `9 kHz` air shelf).
- **Global System Media FX**: Optional system-wide DSP bridge for external apps without requiring root.

### 2. Fluid Frosted UI & Morphing Player (`lib/widgets/morphing_player.dart`)
- **Split-Morph Player Transitions**: Swiping down divides album art and controls cleanly into the active list tile and mini-player; swiping up reverses the morph smoothly.
- **100+ Reactive Visualizers & Vinyl Disc Mode**: Milkdrop-inspired shaders with `Overshadow`, `With Album Art / Disc`, and `Full Screen` modes, plus swiping the top pill to switch presets.
- **Dynamic Lyrics Sheet**: Auto-hiding lyrics controls, tap-to-reveal, and fluid title/lyrics elevation transition.
- **Customizable Themes & App Icons**: `Pii-Pii`, `Noir`, `Material You`, and `Hollow Light` themes, album-art color extraction, custom seekbar styles, and 8+ switchable app icons (including Auto Monet sync).
- **Live Home Screen Widgets**: Compact `4×1`, Square `2×2`, and Classic `4×2` interactive widgets with a 1:1 live Widget Studio editor.

### 3. Unified Online Streaming, Downloads & Library (`lib/screens/home_tab.dart`, `lib/screens/library_tab.dart`)
- **Separated Home Feeds**: `Pii-Pii Vibes` (blended personalized mix across online & offline listening), `Your Library` (offline tracks), `Global Mainstream Hits`, `Chill Vibes`, and infinite region-aware discovery sections.
- **Multi-Source Streaming & Offline Downloads**: Fast multi-source resolution with artwork caching and direct playlist/track downloads saved to `Music/menopii-pii/`.
- **Full Library Management**: Folders, Folders Hierarchy, Albums, Artists, Genres, Playlists, Saved, Downloads, Top Rated, Multi-Select batch actions, and **Recently Deleted (Trash)** with restore support.

### 4. Melo-Pii Hybrid AI Companion & Inline Sound Search (`lib/engine/melopii_ai.dart`, `lib/screens/ai_tab.dart`)
- **Hybrid Offline + Cloud Reasoning**: Fast on-device intent engine (playback, mood mixes, EQ tuning, sleep timer, local + online song search) paired with Groq (`openai/gpt-oss-20b`, `openai/gpt-oss-120b`, `qwen/qwen3.8-27b`) and optional user Gemini API key support.
- **Inline Morphing Sound Search**: Tap the wave icon in the chat bar to expand a full-width frosted Sound Search card where the icon morphs directly into live mic-reactive soundwaves, with automatic fallback to Google Song Search.
- **Direct Playable Song Cards**: Search results render directly inside chat bubbles—tap any track to launch the full player.

### 5. Multilingual & Region Engine (`lib/data/languages_regions.dart`)
- **100+ Languages & Regional Feeds**: System-wide localization and region-aware trending/discovery feeds.
- **Smart Audio Routing & Auto-Resume**: Accurate Speaker / Wired Headset / Bluetooth detection with auto-play on connect and auto-pause on disconnect.

---

## 🏗️ Architecture

```text
Flutter UI (Dart) ──dart:ffi──▶ Rust DSP & Symphonia/Oboe Engine ──MethodChannel──▶ Android Kotlin Host
  • Direct Slide Pager             • 64-bit Biquad EQ & 3D FX                       • MediaSession & Lockscreen
  • Offstage + TickerMode          • 48-Bin DFT Spectrum Telemetry                  • Live Widgets & Boot Service
  • Cached Blur & Art Cache        • Gapless / Crossfade / Limiter                  • Sound Search Capture & Routing
```

---

## 📦 Installation (Beta)

1. Download **`Melopii-v0.2.10-beta-nholm-arm64.apk`** from the [Releases](https://github.com/noirholm/Melopii/releases) page.
2. Enable **Install from Unknown Sources** on Android and install the APK (`arm64-v8a`, Android 8.0+).
3. Grant storage/media permissions to scan your local music library (and microphone permission if using Sound Search).

---

<div align="center">
  <sub>Crafted by <b>nholm</b> (<a href="https://github.com/noirholm">@noirholm</a>) • Part of <b>Project Xpider</b></sub>
</div>
