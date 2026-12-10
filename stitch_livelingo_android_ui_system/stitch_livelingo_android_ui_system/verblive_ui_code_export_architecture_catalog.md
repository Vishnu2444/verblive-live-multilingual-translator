# VerbLive — UI Architecture & Code Export Catalog

Welcome to the **VerbLive** UI code and component export package. VerbLive is a real-time, on-device audio captioning and translation Android application styled with the **Dark Neumorphic Audio System** (OLED Dark `#111318`, `#161821`, tactile recessed shadows, and `#FB725E` coral accents).

Below is the complete architectural code export guide, design token manifest, core reusable component primitives (HTML/Tailwind), and instructions for deploying and accessing every screen in the 25-screen system.

---

## 1. Design System Tokens (CSS & Tailwind Configuration)

Add these custom utilities or Tailwind configuration settings to your web/hybrid Android container (Capacitor / WebView / Web app):

```css
:root {
  /* Surface & Background Colors */
  --color-surface: #111318;
  --color-surface-dim: #0c0e13;
  --color-surface-container: #161821;
  --color-surface-container-high: #1e202b;
  --color-surface-container-highest: #282a36;
  
  /* Primary & Accent Accents */
  --color-primary: #fb725e;
  --color-primary-container: #fb725e;
  --color-on-primary: #ffffff;
  --color-primary-glow: rgba(251, 114, 94, 0.28);
  
  /* Status Colors */
  --color-success: #34d399;
  --color-warning: #fbbf24;
  --color-error: #f87171;
  
  /* Text & Typography Colors */
  --color-on-surface: #e2e4ec;
  --color-on-surface-variant: #9499ab;
  --color-outline: #474a58;
  
  /* Neumorphic Shadows & Bezels */
  --shadow-neumorphic-outset: 
    -4px -4px 10px rgba(255, 255, 255, 0.04),
     5px  5px 14px rgba(0, 0, 0, 0.65);
  --shadow-neumorphic-inset: 
    inset 3px 3px 6px rgba(0, 0, 0, 0.75),
    inset -2px -2px 5px rgba(255, 255, 255, 0.04);
  --shadow-glow: 0 0 20px rgba(251, 114, 94, 0.35);
  
  /* Typography */
  --font-family: 'Plus Jakarta Sans', system-ui, -apple-system, sans-serif;
}
```

---

## 2. Core Reusable Component Templates

### A. Bottom Navigation Bar Component
Persistent across Home, Captions, History, Models, and Settings:

```html
<nav class="fixed bottom-0 left-0 right-0 w-full z-50 bg-[#161821] border-t border-white/5 px-2 py-2 flex justify-around items-center shadow-[0_-8px_25px_rgba(0,0,0,0.6)] backdrop-blur-lg">
  <!-- Home Tab -->
  <button class="flex flex-col items-center justify-center py-1 px-3 rounded-xl transition-all duration-200 text-[#FB725E]">
    <div class="p-1 rounded-lg bg-[#FB725E]/10 shadow-[0_0_12px_rgba(251,114,94,0.3)]">
      <span class="material-symbols-outlined text-[22px]">home</span>
    </div>
    <span class="text-[11px] font-semibold tracking-wide mt-1">Home</span>
  </button>

  <!-- Captions Tab (with live pulse) -->
  <button class="flex flex-col items-center justify-center py-1 px-3 rounded-xl text-[#9499AB] hover:text-white transition-all duration-200 relative">
    <div class="relative p-1">
      <span class="material-symbols-outlined text-[22px]">subtitles</span>
      <span class="absolute top-1 right-1 w-2 h-2 rounded-full bg-[#FB725E] animate-ping"></span>
    </div>
    <span class="text-[11px] font-medium tracking-wide mt-1">Captions</span>
  </button>

  <!-- History Tab -->
  <button class="flex flex-col items-center justify-center py-1 px-3 rounded-xl text-[#9499AB] hover:text-white transition-all duration-200">
    <div class="p-1">
      <span class="material-symbols-outlined text-[22px]">history</span>
    </div>
    <span class="text-[11px] font-medium tracking-wide mt-1">History</span>
  </button>

  <!-- Models Tab -->
  <button class="flex flex-col items-center justify-center py-1 px-3 rounded-xl text-[#9499AB] hover:text-white transition-all duration-200">
    <div class="p-1">
      <span class="material-symbols-outlined text-[22px]">memory</span>
    </div>
    <span class="text-[11px] font-medium tracking-wide mt-1">Models</span>
  </button>

  <!-- Settings Tab -->
  <button class="flex flex-col items-center justify-center py-1 px-3 rounded-xl text-[#9499AB] hover:text-white transition-all duration-200">
    <div class="p-1">
      <span class="material-symbols-outlined text-[22px]">settings</span>
    </div>
    <span class="text-[11px] font-medium tracking-wide mt-1">Settings</span>
  </button>
</nav>
```

### B. Tactile Neumorphic Button
```html
<button class="w-full py-3.5 px-6 rounded-2xl bg-gradient-to-r from-[#FB725E] to-[#FF8978] text-white font-semibold text-sm tracking-wide shadow-[0_4px_16px_rgba(251,114,94,0.4)] active:scale-[0.98] transition-all duration-150 flex items-center justify-center gap-2">
  <span class="material-symbols-outlined text-[20px]">graphic_eq</span>
  <span>Start Live Captions</span>
</button>
```

### C. Floating Subtitle HUD Pod (Dual-Language Overlay)
```html
<div class="rounded-2xl p-4 bg-[#111318]/90 backdrop-blur-md border border-white/10 shadow-[0_8px_32px_rgba(0,0,0,0.8)] max-w-md">
  <!-- Original transcription line -->
  <p class="text-xs text-[#9499AB] font-medium tracking-wide mb-1 flex items-center justify-between">
    <span>これは本当にすごい力だ！</span>
    <span class="text-[10px] text-emerald-400 font-mono">Whisper Base (48ms)</span>
  </p>
  <!-- Real-time translated subtitle line -->
  <p class="text-base text-[#FB725E] font-bold leading-relaxed tracking-wide">
    இது உண்மையிலேயே அற்புதமான சக்தி!
  </p>
  <!-- Metadata chips -->
  <div class="mt-3 pt-2 border-t border-white/5 flex items-center justify-between text-[10px] text-[#9499AB]">
    <span class="px-2 py-0.5 rounded-full bg-white/5 border border-white/5">JA → TA</span>
    <span class="flex items-center gap-1 text-emerald-400 font-medium">
      <span class="w-1.5 h-1.5 rounded-full bg-emerald-400"></span> 99.4% confidence
    </span>
  </div>
</div>
```

---

## 3. All Generated Screen Artifact Inventory

Every screen below is fully implemented and accessible within your canvas project:

| Screen # | Screen Title | Device | Flow Role |
|:---:|:---|:---:|:---|
| **01** | `VerbLive - 01 Splash Screen` | Mobile | App initialization & branding |
| **02** | `VerbLive - 02 Welcome Screen` | Mobile | Get started entry point |
| **03** | `VerbLive - 03 Onboarding: Real-time Captions` | Mobile | Feature carousel 1 |
| **04** | `VerbLive - 04 Onboarding: Instant Translation` | Mobile | Feature carousel 2 |
| **05** | `VerbLive - 05 Onboarding: Works Offline` | Mobile | Feature carousel 3 |
| **06** | `VerbLive - 06 Language Setup` | Mobile | Initial language configuration |
| **07** | `VerbLive - Permissions & Setup` | Mobile | Permission overview intro |
| **08** | `VerbLive - 08 Audio Capture Permission` | Mobile | Android internal audio loopback |
| **09** | `VerbLive - 09 Overlay Permission` | Mobile | SYSTEM_ALERT_WINDOW floating HUD |
| **10** | `VerbLive - 10 Setup Complete` | Mobile | Success checklist & entry to Home |
| **11** | `LiveLingo - Home Dashboard` | Mobile | Home audio streaming hub |
| **12** | `VerbLive - 12 App Selection` | Mobile | Target app bottom sheet picker |
| **13** | `VerbLive - 13 Spoken Language` | Mobile | Input speech language sheet |
| **14** | `VerbLive - 14 Caption Language` | Mobile | Translation output language sheet |
| **15** | `VerbLive - 15 Caption Mode` | Mobile | Dual / Translation / Original modal |
| **16** | `VerbLive - Subtitle Customization` | Mobile | Typography, size, & color studio |
| **17** | `LiveLingo - AI Models & Download Manager` | Mobile | On-device model catalog |
| **18** | `VerbLive - 18 Downloading Model` | Mobile | Progress modal (standard) |
| **18+**| `VerbLive - 18 Model Download Animation Prototype` | Mobile | **Interactive Motion Prototype** |
| **19** | `LiveLingo - Live Caption Workspace` | Mobile | Fullscreen active session |
| **20** | `LiveLingo - Floating Subtitle Overlay & Controls` | Mobile | Video player overlay view |
| **20+**| `VerbLive - Floating Subtitle Overlay Drag & Resize` | Desktop | **Interactive Gestures Prototype** |
| **21** | `VerbLive - Overlay Quick Controls` | Mobile | HUD control sheet drawer |
| **22** | `VerbLive - 22 Session Running (Collapsed)` | Mobile | Android notification & floating pill |
| **23** | `VerbLive - Caption History` | Mobile | Transcripts, search, `.SRT` export |
| **24** | `VerbLive - Settings & About` | Mobile | Settings, diagnostics & privacy |

---

## 4. How to Extract Individual Screen Code

To inspect or copy the full HTML/CSS for any specific screen on your canvas:
1. Select any screen directly on the canvas to open the code view or DOM inspector.
2. The HTML incorporates standard **Tailwind CSS classes** and inline custom variables matching the design tokens specified above.
3. Google Material Symbols (`material-symbols-outlined`) and Plus Jakarta Sans are linked in the `<head>` of each screen.
