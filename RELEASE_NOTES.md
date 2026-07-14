# ShaderTV v1.1.0

**Release Date**: July 14, 2026

## Changes

### MIDI Output (NEW)
- Random Gen (RND GEN) now sends Note On/Off to external MIDI OUT devices (USB MIDI output port).
- `MIDI OUT` enabled by default; channel configurable via `MIDI CH OUT` (`ANY` = channel 1).
- MIDI IN device and RND GEN can run simultaneously (RND GEN no longer forced OFF on device connect).

### Status Overlay / Menu
- Restructured collapsed menu (8 items): RND GEN, MIDI status, MIDI CH IN, MIDI CH OUT, INSTR, BPM, NOTE, Close Menu.
- Expanded view shows **only** the MIDI DEVICE list (no RND GEN / channel sections).
- RND GEN is a separate top-level row, no longer conflated with the MIDI status label.
- Compacted slider bars and status rows.

### Visual Effects
- Replaced RGB-shift + old glitch with a single block-glitch ISF effect driven by `cc6` (FX2 GLITCH).
- Added `rgb2hsv` / `hsv2rgb` / `brightness` helpers in `effects.glsl`.

### System
- Wake lock always ON; removed `SCREEN ON` toggle and `wakeLockEnabledProvider`.
- Removed `Reset Audio` button (UI + F12).

---

# ShaderTV v1.0.0

**Release Date**: July 14, 2026

## Minimal Shader Player for Android TV

ShaderTV is a real-time shader player designed for Android TV, featuring MIDI input, audio synthesis, and visual effects.

---

## Features

### Core
- **Real-time Shader Rendering** - GLSL fragment shaders with live parameter control
- **4-voice Polyphonic Synth** - Built-in audio engine with multiple waveforms
- **MIDI Input** - USB MIDI device support with plug-and-play
- **OSC Input** - Open Sound Control for external control

### Audio
- **Random Note Generator (RND GEN)** - Automatic note sequencing
  - Scale: C, Db, Eb, G, Ab (C minor pentatonic variant)
  - Configurable BPM and note divider
- **11 Instrument Presets** - Saw Lead, Square, Triangle, Sine Pad, Bass, Brass, Keys, Organ, Bell, Pulse, Gamelan
- **4-voice Polyphony** - Handle rapid MIDI notes without dropping

### Visual Effects (FX Sliders)
- **FX1 (cc5)**: Invert + Flicker Speed
  - 0-0.5: Invert strength
  - 0.5-1.0: Flicker speed (0-30fps)
- **FX2 (cc6)**: RGB Shift + Glitch + Speed
  - 0-0.33: Chromatic aberration
  - 0.33-0.66: Glitch intensity
  - 0.66-1.0: Animation speed
- **FX3 (cc7)**: Mirror Variable
  - 0-0.25: Horizontal mirror
  - 0.25-0.5: Vertical mirror
  - 0.5-0.75: Diagonal mirror
  - 0.75-1.0: Kaleidoscope
- **FX4 (cc8)**: Combined Color Effects
  - 0-0.25: Hue shift
  - 0.25-0.5: Temperature (warm/cool)
  - 0.5-0.75: Saturation
  - 0.75-1.0: Contrast

### Control
- **4 CC Sliders** - Control shader parameters (cc1-cc4)
- **4 FX Sliders** - Post-processing effects (cc5-cc8)
- **MIDI CC** - Map any MIDI controller to sliders
- **OSC Commands** - `/cc1`-`/cc8` or `/slider1`-`/slider8`

---

## Installation

1. Download `app-release.apk` from this release
2. Transfer to your Android TV (via USB, network, or ADB)
3. Install the APK (enable "Unknown Sources" if needed)
4. Launch ShaderTV from your app drawer

---

## Requirements

- Android TV 5.0+ (API 21+)
- OpenGL ES 3.0+ support

---

## Changelog

### v1.0.0 (Initial Release)
- Real-time shader rendering engine
- MIDI USB input with 4-voice polyphonic synth
- OSC input for external control
- Random note generator with C, Db, Eb, G, Ab scale
- 11 instrument presets
- 4 CC sliders for shader parameters
- 4 FX sliders for post-processing effects
- Audio focus management for Android TV
- Compact overlay UI optimized for TV remotes

---

## Links

- **Repository**: https://github.com/danartriyudistira/ShaderTV
- **Issues**: https://github.com/danartriyudistira/ShaderTV/issues

---

## License

MIT License
