---
name: Dark Neumorphic Audio System
colors:
  surface: '#111318'
  surface-dim: '#111318'
  surface-bright: '#37393f'
  surface-container-lowest: '#0c0e13'
  surface-container-low: '#1a1b21'
  surface-container: '#1e2025'
  surface-container-high: '#282a2f'
  surface-container-highest: '#33353a'
  on-surface: '#e2e2e9'
  on-surface-variant: '#dfbfba'
  inverse-surface: '#e2e2e9'
  inverse-on-surface: '#2e3036'
  outline: '#a78a86'
  outline-variant: '#58413e'
  surface-tint: '#ffb4a8'
  primary: '#ffb4a8'
  on-primary: '#670401'
  primary-container: '#fb725e'
  on-primary-container: '#6d0803'
  inverse-primary: '#a93628'
  secondary: '#cebdff'
  on-secondary: '#381385'
  secondary-container: '#4f319c'
  on-secondary-container: '#bea8ff'
  tertiary: '#4ae176'
  on-tertiary: '#003915'
  tertiary-container: '#00b452'
  on-tertiary-container: '#003d17'
  error: '#ffb4ab'
  on-error: '#690005'
  error-container: '#93000a'
  on-error-container: '#ffdad6'
  primary-fixed: '#ffdad4'
  primary-fixed-dim: '#ffb4a8'
  on-primary-fixed: '#410000'
  on-primary-fixed-variant: '#881e13'
  secondary-fixed: '#e8ddff'
  secondary-fixed-dim: '#cebdff'
  on-secondary-fixed: '#21005e'
  on-secondary-fixed-variant: '#4f319c'
  tertiary-fixed: '#6bff8f'
  tertiary-fixed-dim: '#4ae176'
  on-tertiary-fixed: '#002109'
  on-tertiary-fixed-variant: '#005321'
  background: '#111318'
  on-background: '#e2e2e9'
  surface-variant: '#33353a'
typography:
  display-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 32px
    fontWeight: '700'
    lineHeight: 40px
    letterSpacing: -0.02em
  headline-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 24px
    fontWeight: '700'
    lineHeight: 32px
    letterSpacing: -0.01em
  headline-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 20px
    fontWeight: '600'
    lineHeight: 28px
  headline-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 18px
    fontWeight: '600'
    lineHeight: 24px
  body-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 16px
    fontWeight: '400'
    lineHeight: 24px
  body-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 14px
    fontWeight: '400'
    lineHeight: 20px
  body-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 12px
    fontWeight: '400'
    lineHeight: 16px
  label-lg:
    fontFamily: Plus Jakarta Sans
    fontSize: 14px
    fontWeight: '600'
    lineHeight: 20px
    letterSpacing: 0.01em
  label-md:
    fontFamily: Plus Jakarta Sans
    fontSize: 12px
    fontWeight: '600'
    lineHeight: 16px
    letterSpacing: 0.02em
  label-sm:
    fontFamily: Plus Jakarta Sans
    fontSize: 10px
    fontWeight: '700'
    lineHeight: 14px
    letterSpacing: 0.04em
rounded:
  sm: 0.5rem
  DEFAULT: 1rem
  md: 1.5rem
  lg: 2rem
  xl: 3rem
  full: 9999px
spacing:
  gutter: 1rem
  margin: 1rem
  space-xs: 0.25rem
  space-sm: 0.5rem
  space-md: 1rem
  space-lg: 1.5rem
  space-xl: 2rem
---

## Brand & Style

The design system establishes a high-performance, tactile, and deeply focused experience tailored for continuous real-time multilingual captioning on mobile devices. Designed primarily as an Android utility running over other streaming video and conferencing applications, the brand personality balances technical machine-learning precision with warm, human-centric accessibility.

The core design style is **Soft Dark Neumorphism blended with Material 3 ergonomics**. Rather than flat planar surfaces, the UI simulates physical, sculpted hardware through soft dual-shadow extrusions, recessed input bays, and pill-shaped interactive anchors. The mood is immersive, low-distraction, and futuristic, optimized for ambient readability during low-light streaming sessions. Visual focal points leverage vibrant coral glows, acoustic waveform ripples, and soft translucent overlays to ensure immediate glanceability without obstructing user media.

## Colors

The color palette centers on deep charcoal surfaces paired with a vibrant, energetic coral primary accent and supportive secondary tones.

- **Primary Canvas (`#111318`)**: Grounding baseline for root screens and canvas backdrops.
- **Secondary Surface (`#1A1D25`)**: Mid-tier layout layer used for navigation bars, modular panels, and modal backdrops.
- **Card / Elevated Surface (`#202530`)**: Neumorphic raised card containers, control buttons, and floating system widgets.
- **Primary Coral Accent (`#FB725E`)**: Primary calls to action, recording toggles, active speech indicators, and branding moments.
- **Secondary Accent (`#A78BFA`)**: Neural network status, language translation badges, secondary progress indicators, and AI model highlights.
- **Success / Status Green (`#22C55E`)**: Permissions granted, active live listening state, and completed downloads.
- **Text & Foreground Hierarchy**:
  - High Emphasis: Pure White (`#FFFFFF`) for active captions, headings, and prominent labels.
  - Medium Emphasis: Cool Grey (`#A1A1AA`) for secondary instructions, metadata, timestamps, and inactive iconography.
  - Muted Inset: Dark Graphite (`#0D0F13`) for recessed switch troughs, slider tracks, and deep input fields.

## Typography

The design system utilizes **Plus Jakarta Sans** across all typographic tiers to ensure crisp legibility, modern geometric proportions, and open counters. This is especially vital for multilingual captions, CJK script combinations, and fast glanceability on smaller handheld displays.

- **Display & Headlines**: Bold, tight-tracked letterforms provide an authoritative, tech-forward presence for onboarding and active translation session headers.
- **Captions & Body**: Standard body styles are calibrated with relaxed line-heights (140–150%) to eliminate fatigue when subtitles stream continuously across floating media windows.
- **Labels & Microcopy**: Medium and bold weights support pill tags, language selector states, and technical download metrics.

## Layout & Spacing

The layout model is anchored to a mobile-first fluid grid based on standard 4px / 8px atomic increments.

- **Canvas & Gutters**: Mobile layouts adopt a 4-column structure with 16px (`1rem`) exterior margins and 16px internal card gutters. Tablet and foldables scale to 8 columns with 24px margins.
- **Density & Padding**: Interactive buttons and card cells maintain generous internal breathing space (`space-md` to `space-lg`) to accommodate tactile neumorphic rim bevels without crowding text.
- **Floating Overlays & Compact Mode**: Overlaid floating widgets collapse margins to compact 8px or 12px bounds, maximizing active video viewport canvas on mobile screens.

## Elevation & Depth

Visual hierarchy is communicated through extruded tactile depths, soft shadows, and directional specular highlights rather than stark elevation borders.

- **Convex / Raised Surfaces (Neumorphic Default)**:
  Cards and primary buttons sit lifted above `#111318` using dual-point ambient lighting:
  - Top-left highlight: `-4px -4px 10px rgba(255, 255, 255, 0.04)`
  - Bottom-right shadow: `6px 6px 16px rgba(0, 0, 0, 0.60)`
- **Concave / Inset Surfaces (Recessed Bays)**:
  Toggles, active pressed chips, search inputs, and volume slider tracks are carved into the surface:
  - Inner shadow: `inset 3px 3px 6px rgba(0, 0, 0, 0.70), inset -2px -2px 5px rgba(255, 255, 255, 0.03)`
- **Luminescent Accent Glows**:
  Active elements (such as Live Coral action triggers and live audio waveforms) emit a colored diffusion halo:
  - Glow: `0 8px 24px rgba(251, 114, 94, 0.35)`
- **Ghost Floating Layers**:
  Subtitle overlays use 85% opacity dark slate (`#1A1D25D9`) combined with `backdrop-filter: blur(16px)` to integrate over complex background video content.

## Shapes

The design system enforces a soft, curvilinear shape identity that mirrors tactile consumer electronics.

- **Standard Containers & Sheets (`rounded-3xl` / 1.5rem–2rem)**: Used for master cards, model download panels, permission dialogue sheets, and audio waveform containers.
- **Pill Shapes (Full Radius / `rounded-full`)**: Applied to all primary CTA buttons, segment tabs, status chips (e.g., Live indicators), and handle bars.
- **Toggles & Inner Sliders**: Pure pill-shaped runners with circular knobs that nest inside recessed channels.

## Components

### Buttons & Action Controls
- **Primary CTA**: Full pill shape with coral fill (`#FB725E`), white text, and an ambient coral glow. On press, the surface switches from an extruded drop shadow to a subtle inset shadow.
- **Secondary / Ghost Pill**: Dark surface container (`#202530`) with convex neumorphic bevels and white typography.

### Segmented Controls & Chips
- Embedded inside an inset dark tray (`#111318` or `#1A1D25`).
- Inactive segments blend into the frame; active segment transforms into a tactile coral or elevated slate pill with a smooth spring transition.

### Input Fields & Selectors
- Recessed troughs with subtle interior shadows.
- Active focus displays a faint 1px border highlight in `#FB725E` or `#A78BFA`.
- Trailing icons indicate dropdown states or language swapping actions.

### Toggles & Switches
- Deeply recessed capsule track (`#0D0F13`).
- Knob rests flush on the left when off (`#A1A1AA`), sliding smoothly to the right with a vibrant coral or green fill when activated.

### Floating Subtitle Overlay & Mini Controller
- **Floating Box**: Translucent rounded-2xl glass-dark container (`#1A1D25E6`) equipped with an anchor grip for gesture repositioning.
- **Dual-language Text Hierarchy**: Source text in soft yellow or grey (`#E2E8F0`), translated text below in high-contrast bold white (`#FFFFFF`) with thin black text-shadow outlines for outdoor readability.
- **Mini Controller Bar**: Collapsible pill showing live waveform frequency animations, elapsed recording timer, and compact audio pause/resume triggers.

### Navigation Bar
- Material 3 inspired floating bottom bar styled as an extruded `#1A1D25` island.
- Active items highlighted via pill indicators and tinted coral icons.