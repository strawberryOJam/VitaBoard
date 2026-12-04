<div align="center">
  <img src="docs/images/app-icon.png" alt="VitaBoard Icon" width="96" height="96" />
  <h1>VitaBoard</h1>
  <p>
    <strong>A native macOS Launchpad bringing PlayStation Vita's iconic 3D glass orbs and silk waves back to life.</strong>
  </p>
  <p>
    <a href="README.md">简体中文</a> · <b>English</b>
  </p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
    <img src="https://img.shields.io/badge/Metal-4%C3%97%20MSAA-5E5CE6?style=flat-square" alt="Metal 4x MSAA" />
    <img src="https://img.shields.io/badge/ProMotion-120%20Hz-30D158?style=flat-square" alt="120Hz ProMotion" />
    <img src="https://img.shields.io/badge/i18n-%E4%B8%AD%E6%96%87%20%2F%20English-FF9F0A?style=flat-square" alt="Bilingual UI" />
  </p>
</div>

<p align="center">
  <img src="docs/images/demo.gif" alt="VitaBoard Live Demo: 3D zoom-in entrance, 42-degree pendulum scroll rocking, hover wobble, and 3D coin-flip app launch" width="100%" />
</p>

> **No Electron. No WebView. Zero external assets.** Built 100% natively with **Swift 6 + AppKit + SwiftUI + Metal** for silky 120Hz ProMotion motion, automatic app discovery, and instant live Chinese / English switching.

---

## Visual Showcase

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/hero-blue.jpg" alt="Classic Vita Blue Launchpad" />
      <p align="center"><sub><b>Classic Vita Blue (LiveArea Silk Wave + 4-5-4-5-4 Honeycomb Grid)</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/theme-green.jpg" alt="Emerald Green Theme" />
      <p align="center"><sub><b>Emerald Green Theme (8 Classic Palettes + Drifting Bokeh Motes)</b></sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/scroll-3d-rock.jpg" alt="42-Degree 3D Pendulum Scroll Rocking" />
      <p align="center"><sub><b>Deep 3D Pendulum Tilt on Scroll (Exposing Beveled Crystal Glass Rims)</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/launch-3d-spin.jpg" alt="3D Glass Coin-Flip Launch Animation" />
      <p align="center"><sub><b>3D Lenticular Coin-Flip Launch (Frosted Mirrored Back + Rim Specular)</b></sub></p>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <img src="docs/images/launch-flyout-blur.jpg" alt="15-Shell Radial Zoom Motion Blur Fly-Out" width="76%" />
      <p align="center"><sub><b>Deep Slingshot Wind-Up + 15-Shell Radial Zoom Motion Blur seamlessly revealing the launched app</b></sub></p>
    </td>
  </tr>
</table>

---

## Live Floating Settings & Bilingual UI

Every visual, glass, wave, shadow, and physics parameter previews **live in real time** directly on top of the fullscreen Launchpad, with instant zero-restart **System / 简体中文 / English** switching:

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/settings-en.jpg" alt="VitaBoard English Settings Panel" />
      <p align="center"><sub><b>English UI (over Emerald Green)</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/settings-zh.jpg" alt="VitaBoard Simplified Chinese Settings Panel" />
      <p align="center"><sub><b>Simplified Chinese UI (over Classic Vita Blue)</b></sub></p>
    </td>
  </tr>
</table>

---

## Key Features

### 1. True 3D Lenticular Glass Orbs (Metal 4× MSAA)
- **Procedural 3D Beveled Coin Mesh**: Every macOS application icon is mapped onto a real 3D mesh featuring a convex front dome, extruded silvery crystal side rim, and frosted mirrored back face.
- **Physical Glass Shading**: Barrel lens refraction, cursor-tracked upper-dome specular crescent, lower internal caustic bounce glow, Fresnel perimeter aura, and soft analytical sphere shadows.
- **Smart macOS Icon Handling**: Automatically crops standard macOS squircles cleanly edge-to-edge and places non-squircle/transparent icons onto a luminous pearlescent Vita orb backdrop with crisp CoreText labels.

### 2. Living PS Vita Tactile Physics
- **2-Axis Underdamped 3D Pendulum Springs**: Scrolling, dragging, and neighbor slot reflow tilt orbs up to **±52°**, clearly revealing their 3D beveled glass rim before rocking back-and-forth 2–3 cycles as they settle.
- **Hover Impact Wobble & Balance Tilt**: Sweeping the cursor across any bubble injects an angular impulse for a playful 3D wobble and responsive balance-board tilt with a luminous rim highlight.
- **Jelly Squash & Water Ripples**: Volume-preserving elastic squash-and-stretch, buoyant neighbor water-repulsion push, and expanding dual-ring water-drop click ripples.
- **Authentic Entrance & 4-Phase App Launch**:
  - **Open**: All bubbles rush inward from foreground camera space (`2.55×`) with center-outward stagger and spring overshoot;
  - **Launch**: Target app launches immediately behind the wave while non-selected bubbles sweep off to the left, the clicked orb spins in true 3D at screen center, pulls back in a deep slingshot wind-up, blasts outward with 15-shell radial zoom motion blur, and cross-fades cleanly into the open app.

### 3. Real-Time Silk Wave Background & Procedural Audio
- **Multi-Ribbon XMB / LiveArea Shader**: 4 overlapping translucent silk ribbons with caustic crest highlights, 8 built-in classic Vita themes (*Vita Blue, Emerald Green, Aqua Cyan, Royal Purple, Sakura Pink, Sunset Orange, Crimson Red, Graphite*), custom hue/saturation/brightness, optional per-page hue shift, drifting bokeh motes, and virtual-gyro parallax.
- **Zero-Asset Procedural Sound Synth**: Crystalline PS Vita-inspired water-drop and glass chimes synthesized in-memory via `AVAudioEngine` (board open, hover tick, silk page turn, drag pick/drop, crystal launch chord, fly-out burst) with live toggle & volume slider.

---

## Quick Start

### Requirements
- macOS 14.0 (Sonoma) or later
- Xcode 16+ / Swift 6 toolchain (with `xcrun metal` & `metallib`)

### Build & Run

```bash
# 1. Clone repository
git clone https://github.com/strawberryOJam/VitaBoard.git
cd VitaBoard

# 2. Build native Release .app bundle (compiles default.metallib & generates AppIcon.icns)
./scripts/build_app.sh

# 3. Launch VitaBoard
open build/VitaBoard.app
```

> Drag `build/VitaBoard.app` into `/Applications` to keep it installed permanently.

### Run Tests & Regenerate Screenshots

```bash
# Run Swift Testing suite
swift test

# Re-render high-res README screenshots and GIF frames from the live Metal pipeline
./build/VitaBoard.app/Contents/MacOS/VitaBoard --export-readme docs/images
```

---

## Controls & Shortcuts

| Action | Shortcut / Gesture |
| --- | --- |
| **Toggle VitaBoard** | `Option + Space`, `F4`, `Control + Option + L`, or click the Menu Bar icon |
| **Open Settings** | `Cmd + ,`, right-click empty space, or Menu Bar → **VitaBoard Settings...** |
| **Switch Language** | Menu Bar / Context Menu / Settings → *Layout* tab or *More* menu |
| **Switch Pages** | Two-finger vertical trackpad swipe, scroll wheel, Arrow keys, `PageUp`/`PageDown`, or click left-edge page dots |
| **Reorder Bubbles** | Click and drag any bubble into another slot (drag near top/bottom edge to flip pages; persisted automatically) |
| **Dismiss** | `Esc` or click empty background |
| **Rescan Apps** | `Cmd + R` or Menu Bar → **Rescan Applications** |

---

## Architecture

```text
Sources/
├── VitaBoardApp/
│   └── main.swift                      # NSApplication bootstrap
└── VitaBoardCore/
    ├── AppDelegate.swift               # Status bar item, global hotkeys & window lifecycle
    ├── Models/
    │   ├── VitaSettings.swift          # @Observable 7-tab settings store with persistence
    │   ├── Localization.swift          # Live Simplified Chinese / English string catalog
    │   └── AppEntry.swift              # App metadata & custom layout order persistence
    ├── Services/
    │   ├── AppScanner.swift            # System & user .app discovery with localized names
    │   ├── GlobalHotkey.swift          # Carbon RegisterEventHotKey (no Accessibility prompt)
    │   ├── AppLauncher.swift           # Background NSWorkspace launch synced with animation
    │   └── VitaSoundEngine.swift       # Procedural AVAudioEngine water-drop acoustics
    ├── Engine/
    │   ├── VitaGridLayout.swift        # 4-5-4-5-4 / 3-4-3 / 5-6-5-6-5 honeycomb math
    │   └── VitaPhysicsEngine.swift     # 120Hz springs, 2-axis 3D pendulum, squash & 4-phase launch
    ├── Rendering/
    │   ├── Shaders.metal               # 6-pass Metal pipeline (waves/motes/ripples/shadows/3D glass/labels/dots)
    │   ├── BubbleMesh.swift            # Procedural 3D beveled lenticular glass coin mesh
    │   ├── IconTextureAtlas.swift      # Mipmapped icon textures, orb backdrop & Retina CoreText labels
    │   ├── VitaMetalRenderer.swift     # 120Hz 4× MSAA renderer & offscreen GPU capture
    │   └── ReadmeAssetExporter.swift   # Automated screenshot & animation frame exporter
    └── UI/
        ├── LaunchpadWindow.swift       # Borderless transparent fullscreen overlay window
        ├── LaunchpadView.swift         # Trackpad, scroll, hover, drag, keyboard & context menu
        └── SettingsWindow.swift        # Live floating 7-tab SwiftUI settings panel
```

---

## Credits

- Inspired by the timeless tactile craft of **Sony PlayStation Vita LiveArea**.
