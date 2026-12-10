# VerbLive — Feature Status Document

## Project Summary
- **Project Name**: VerbLive
- **Target Platforms**: Android 10+ (Primary — Signed Split APKs & Play Store AAB), Windows (Secondary — WASAPI & Local Backend)
- **Visual Design Identity**: Neumorphic Audio System (OLED Dark `#111318`, Midnight Navy, Charcoal Slate, Light Neumorphic, Top-Bar Dark/Light Toggle, Liquid Morph Controls, Coral Accent `#FB725E`, Status Green `#4AE176`)
- **Signed Release APKs** (`android/app/build.gradle.kts`, R8 + resource shrinking enabled):
  - `verblive-release.apk` / `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (**65.6 MB**, `68,821,485` bytes)
  - `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` (**64.2 MB**, `67,310,281` bytes)
  - `build/app/outputs/flutter-apk/app-x86_64-release.apk` (**67.2 MB**, `70,512,749` bytes)
- **Signed Play Store App Bundle**: `build/app/outputs/bundle/release/app-release.aab` (**139.0 MB**, `145,768,734` bytes)

---

## Detailed Feature Matrix

| Feature | Status | Verification & Notes |
| :--- | :--- | :--- |
| **Material 3 Neumorphic UI & Liquid Morph** | **Verified** | OLED Dark, Midnight Navy, Charcoal Slate, and Light Neumorphic palettes; `LiquidMorphThemeToggle` on top header; `LiquidMorphSwitch` and `LiquidMorphSegmentedControl`. |
| **Brand Logo & Adaptive Icons** | **Verified** | Adaptive & legacy mipmap icons (`mdpi`–`xxxhdpi`), branded dark launch splash screen, Web/Windows icons, and in-app brand badge (`assets/images/logo.png`). |
| **Onboarding & Permissions Wizard** | **Verified** | Dedicated 4-step `OnboardingScreen` requesting Overlay (`SYSTEM_ALERT_WINDOW`), Microphone (`RECORD_AUDIO`), Notifications (`POST_NOTIFICATIONS`), and battery optimization settings. |
| **Android AudioPlaybackCapture API** | **Verified** | `AudioCaptureHandler.kt` with `AudioPlaybackCaptureConfiguration` (`USAGE_MEDIA`, `USAGE_GAME`, `USAGE_UNKNOWN`, `USAGE_ASSISTANT`, self-UID excluded) & noise-gated 16 kHz mono PCM conversion. |
| **8-Stage Synchronized ASR Pipeline** | **Verified** | Continuous capture -> 16 kHz mono PCM -> Silero VAD -> small overlapping `2.5s–3.0s` (`0.5s` overlap) segments -> timestamped ASR/Whisper -> Hybrid/Local translation -> `SubtitleSynchronizer` overlap deduplication -> synchronized floating overlay. |
| **On-Device Speech & Trending Models** | **Verified** | Bundled offline `Moonshine Tiny EN` + `Silero VAD` + `GTCRN` denoiser, plus downloadable `Parakeet TDT 0.6B v3`, `Parakeet TDT 0.6B v2 EN`, `Parakeet 110M EN`, `SenseVoice Small`, `Whisper Small/Base/Tiny`, `Moonshine Base EN/JA`, `Dolphin`, and `Omnilingual 300M`. |
| **Hybrid & Local Translation + TTS** | **Verified** | Supports English, Tamil, Hindi, Telugu, Kannada, Japanese, and Korean; local dictionary/NLLB/Argos + optional cloud neural fallback in Hybrid mode, plus spoken TTS output. |
| **Floating Subtitle Overlays** | **Verified** | Always-on-top draggable overlay on Android (`OverlayHandler.kt`) and Windows (`backend/desktop_overlay.py`) with top-bar dark/light toggles, synced timestamps, and resize controls. |
| **SQLite Session & Caption History** | **Verified** | `DatabaseService` persists sessions, languages, timestamps, and final caption entries. |
| **Automated Test Suites** | **Passing** | 57 Flutter unit/widget tests (`flutter test`, `flutter analyze`: 0 issues) and 9 Python backend tests (`python -m unittest backend/test_pipeline.py`). |
| **Release Signing & Verification** | **Verified** | Signed with 2048-bit RSA release keystore (`APK Signature Scheme v2` verified via `apksigner`); credentials excluded from Git via `.gitignore` / `android/.gitignore`. |
