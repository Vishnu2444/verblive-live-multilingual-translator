# VerbLive

> **Real-time multilingual live captions, neural translation, and synchronized floating subtitles powered by on-device AI.**

VerbLive captures live device playback audio (YouTube, streams, video players, calls) or microphone input, filters noise and detects speech in real time, generates timestamped captions via on-device neural ASR, translates across supported languages (`English`, `Tamil`, `Hindi`, `Telugu`, `Kannada`, `Japanese`, `Korean`), and renders synchronized subtitles over any app.

---

## Android Deployment Deliverables

All release binaries are **R8-minified, resource-shrunk, and signed** with the VerbLive 2048-bit RSA release certificate (`APK Signature Scheme v2` verified).

| Artifact | Path | Target | Size |
|---|---|---|---|
| **Primary Android APK (`arm64-v8a`)** | [`verblive-release.apk`](verblive-release.apk) / `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` | Modern 64-bit Android 10+ devices | **65.6 MB** (`68,821,485` bytes) |
| **32-bit ARM APK (`armeabi-v7a`)** | `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` | Legacy 32-bit Android 10+ devices | **64.2 MB** (`67,310,281` bytes) |
| **Emulator / x86_64 APK** | `build/app/outputs/flutter-apk/app-x86_64-release.apk` | Android x86_64 emulators & tablets | **67.2 MB** (`70,512,749` bytes) |
| **Google Play App Bundle** | `build/app/outputs/bundle/release/app-release.aab` | Google Play Console deployment | **139.0 MB** (`145,768,734` bytes) |

- **Package ID:** `com.livelingo.livelingo`
- **Minimum / Target Android SDK:** Android 10 (`minSdk 29`) — Android 16 (`targetSdk 36`)
- **Offline English Ready:** Bundled `Moonshine Tiny EN` + `Silero VAD` + `GTCRN` neural denoiser work immediately without internet setup.

---

## 8-Stage Processing Pipeline

1. **Continuous Audio Capture:** Android `AudioPlaybackCaptureConfiguration` (`USAGE_MEDIA`, `USAGE_GAME`, `USAGE_UNKNOWN`, `USAGE_ASSISTANT`, self-UID excluded) on mobile; WASAPI loopback (`pyaudiowpatch`) on Windows desktop.
2. **16 kHz Mono PCM Conversion:** Anti-aliased Blackman windowed-sinc resampling & DC-blocking gain leveling on Android; FFmpeg (`PyAV` high-pass + `arnndn`/`afftdn`) on desktop.
3. **Neural Voice Activity Detection:** Continuous **Silero VAD** gating with pre-roll and silence hangover preservation.
4. **Small Overlapping Segments:** Slices active speech into small `2.5s–3.0s` windows with `0.5s` overlap so rapid dialogue avoids boundary word drops.
5. **Timestamped Speech Recognition:** Extracts Sherpa-ONNX / Faster-Whisper segment timestamps (`startMs`, `endMs`) across `Moonshine Tiny EN` (built-in) and optional high-accuracy models (`Parakeet TDT 0.6B v3`, `Parakeet TDT 0.6B v2 EN`, `Parakeet 110M EN`, `SenseVoice Small`, `Whisper Small/Base/Tiny`, `Moonshine Base EN/JA`, `Dolphin`, `Omnilingual 300M`).
6. **Translation Engine:** Hybrid (local-first + cloud neural fallback) or 100% offline Local mode (`NLLB-200`, `Argos Translate`, local neural dictionary), plus optional Text-to-Speech audio output.
7. **Subtitle Synchronization:** Deduplicates overlap-tail words across consecutive windows, enforces monotonic sequence ordering, and calculates reading-paced display hold times.
8. **Floating Window Delivery:** Always-on-top, draggable overlay on Android (`WindowManager` with top `☀`/`🌙` toggle, sync timestamp badge, font/width resize, mode switch) and Windows (`backend/desktop_overlay.py` via WebSocket `/ws/live`).

---

## Visual Design & Controls

- **Top-Bar Dark/Light Toggle:** Instant `LiquidMorphThemeToggle` on the home header and top controls on both floating windows.
- **Palettes:** OLED Dark, Midnight Navy, Charcoal Slate, and Light Neumorphic (`Plus Jakarta Sans`).
- **Liquid Morph Controls:** Smooth organic pill transitions across audio source, caption display mode (`Both`, `Translation`, `Original`), and TTS toggles.

---

## Installing & Deploying

### 1. Install Release APK via ADB

```powershell
# Connect device with USB Debugging enabled:
.\install_apk.bat

# Or install the verified arm64-v8a release binary directly:
adb install -r verblive-release.apk
```

### 2. Google Play Store Upload

Upload `build/app/outputs/bundle/release/app-release.aab` directly to **Google Play Console**. Keep your release keystore (`android/verblive-release.jks`) and `android/key.properties` backed up securely outside version control.

### 3. Rebuilding Signed Release Artifacts

```powershell
# Run static analysis and tests
flutter analyze
flutter test

# Build release-signed per-ABI APKs (< 68 MB each) and Play Store App Bundle
flutter build apk --release --split-per-abi
flutter build appbundle --release

# Verify v2 signature certificate
apksigner verify --print-certs build\app\outputs\flutter-apk\app-arm64-v8a-release.apk
```

> **Note on Signing Config:** [`android/app/build.gradle.kts`](android/app/build.gradle.kts) reads credentials from `android/key.properties` (excluded in `.gitignore`). To rotate or supply your own Play Upload Key, update `android/key.properties` with `storeFile`, `storePassword`, `keyAlias`, and `keyPassword`.

### 4. Windows Desktop Backend & Floating HUD (Optional)

```powershell
# Terminal 1: Start the FastAPI + WebSocket captioning pipeline
python -m uvicorn backend.server:app --host 127.0.0.1 --port 8000

# Terminal 2: Launch the draggable Dark/Light floating subtitle window
python backend/desktop_overlay.py
```

---

## Verification

- **Flutter Static Analysis:** `flutter analyze` — `No issues found!`
- **Flutter Unit & Widget Tests:** `flutter test` — **57 of 57 tests passed** (covering audio config, caption models, language isolation, translation strictness, hybrid/local routing, themes, liquid morph toggles, and 8-stage subtitle synchronization with mocked platform channels).
- **Python Backend Pipeline Tests:** `python -m unittest backend/test_pipeline.py` — **9 of 9 tests passed** (covering WASAPI loopback detection, FFmpeg preprocessor, Silero VAD, `OverlappingVadSegmenter`, Faster-Whisper timestamp extraction, NLLB/Argos/offline translation, `SubtitleSynchronizer`, overlay theme helpers, and TTS lifecycle).

---

## Permissions & Privacy Notice

- Uses `RECORD_AUDIO`, `FOREGROUND_SERVICE_MEDIA_PROJECTION`, `FOREGROUND_SERVICE_MICROPHONE`, `POST_NOTIFICATIONS`, and `SYSTEM_ALERT_WINDOW` exclusively for live user-initiated captioning and floating display.
- Audio streams are processed in memory and discarded after inference. Selecting **Local Processing Mode** disables all cloud fallback calls.

---

## License & Third-Party Notices

This project is licensed under the **MIT License** — see [`LICENSE`](LICENSE) for details.

VerbLive integrates open-source runtime components and downloadable speech/translation models under their respective licenses, including **Sherpa-ONNX** ([Apache-2.0](third_party_licenses/SHERPA-ONNX-APACHE-2.0.txt)), **ONNX Runtime** (MIT), **Moonshine** ([MIT](third_party_licenses/MOONSHINE-MIT.txt)), **Silero VAD** ([MIT](third_party_licenses/SILERO-VAD-MIT.txt)), **GTCRN** ([MIT](third_party_licenses/GTCRN-MIT.txt)), **Faster-Whisper** (MIT), **Argos Translate** (MIT), **NLLB-200** (CC-BY-NC), and **Flutter** (BSD-3-Clause).
