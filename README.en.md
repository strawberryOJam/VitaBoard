<div align="center">
  <img src="docs/images/app-icon.png" alt="VitaBoard Icon" width="96" height="96" />
  <h1>VitaBoard</h1>
  <p>
    <strong>A native open-source macOS Launchpad alternative — 3D glass bubble icons, real-time silk waves, seamless app-launch transitions, and silky 120Hz motion.</strong>
  </p>
  <p>
    <a href="README.md">简体中文</a> · <b>English</b>
  </p>
  <p>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-0A84FF?style=flat-square&logo=apple&logoColor=white" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6" />
    <img src="https://img.shields.io/badge/Metal-4%C3%97%20MSAA-5E5CE6?style=flat-square&logo=apple&logoColor=white" alt="Metal 4x MSAA" />
    <img src="https://img.shields.io/badge/ProMotion-120%20Hz-30D158?style=flat-square" alt="120Hz ProMotion" />
    <img src="https://img.shields.io/badge/i18n-%E4%B8%AD%E6%96%87%20%2F%20English-FF9F0A?style=flat-square" alt="Bilingual UI" />
    <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-34C759?style=flat-square" alt="MIT License" /></a>
  </p>
</div>

<p align="center">
  <img src="docs/images/demo.gif" alt="VitaBoard live demo: instant 3D zoom-in entrance, refined pendulum scroll, hover wobble, and seamless 3D coin-flip app launch" width="100%" />
</p>

> **No Electron. No WebView. Zero external assets.** Built 100% natively with **Swift 6 + AppKit + SwiftUI + Metal**, featuring an LZ4 disk icon cache, multi-core parallel pre-warming, instant Frame-0 rendering, live Chinese / English UI switching, and **MIT License** open-source licensing. Inspired by PlayStation Vita LiveArea.

---

## Animated Visual Showcase

<table>
  <tr>
    <td width="50%">
      <img src="docs/images/themes.gif" alt="8 real-time silk wave themes showcase" width="100%" />
      <p align="center"><sub><b>8 Real-Time Silk Wave Themes (Vita Blue, Emerald Green, Aqua Cyan, Royal Purple, Sakura Pink, Sunset Orange, Crimson Red, Graphite + Drifting Bokeh Motes)</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/scroll-wobble.gif" alt="Refined 3D pendulum scroll tilt and tactile hover wobble" width="100%" />
      <p align="center"><sub><b>Refined 3D Pendulum Scroll & Tactile Hover Wobble (Beveled Crystal Glass Rim + Calm / Classic / Lively Motion Feel Presets)</b></sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/images/launch-seamless.gif" alt="Seamless cold-app launch spinning continuously until real app window paints" width="100%" />
      <p align="center"><sub><b>Seamless Cold-Launch Continuity: Keeps Spinning Smoothly with Ripple Pulses Until the Target App Window Paints, Then C1-Aligns to 0° → Wind-Up → 15-Shell Blur Fly-Out</b></sub></p>
    </td>
    <td width="50%">
      <img src="docs/images/dismiss-smooth.gif" alt="Silky mirror radial zoom-out exit and instant Frame-0 reopen" width="100%" />
      <p align="center"><sub><b>Silky Mirror Zoom-Out Exit (Zero Final-Frame Flash) & Instant Frame-0 Re-Open with Mid-Flight Interruptible Reversal</b></sub></p>
    </td>
  </tr>
</table>

---

## Redesigned Native Settings & Opt-In Developer Menu

A clean native macOS split-sidebar Settings window with live zero-restart **System / 简体中文 / English** switching. Everyday users see only three calm, uncluttered panes (**Appearance / Feel & Sound / General**), while all 40+ fine-grained shader, glass-optics, spring, and animation sliders live neatly inside an opt-in **Developer** menu (toggled via *General → Show Developer Menu*) with dedicated **Reset Section** and **Reset Parameters** controls:

<p align="center">
  <img src="docs/images/settings-showcase.gif" alt="VitaBoard redesigned macOS sidebar Settings window and Developer menu tour" width="88%" />
</p>

- **Direct Menu-Bar Settings**: Opening *VitaBoard Settings…* from the menu bar launches a standard native window directly without popping open the fullscreen Launchpad; opening via `Cmd + ,` or right-click inside Launchpad floats above the grid for live previews.
- **Presets + Deep Tuning**: Pick **Calm**, **Classic**, or **Lively** feel in one click, or enable the **Developer** sidebar section to tweak every visual and physics parameter live — with instant per-section and full-parameter reset buttons.

---

## Key Features

### 1. True 3D Lenticular Glass Orbs (Metal 4× MSAA)
- **Procedural 3D Beveled Coin Mesh**: Every app icon maps onto a real 3D mesh with a convex glass dome, extruded silvery crystal side rim, and frosted mirrored back face — shaded with barrel refraction, cursor-tracked specular crescent, lower caustic bounce glow, Fresnel rim aura, and soft analytical drop shadows.
- **Smart macOS Icon Adaptation**: Standard macOS squircles fill the glass orb cleanly edge-to-edge, while irregular/transparent icons automatically sit over a luminous pearlescent orb backdrop with dual-shadow Retina CoreText labels.

### 2. Refined Tactile 3D Physics & Seamless Launch Continuity
- **Proportional 2-Axis 3D Pendulum Springs**: Non-saturating velocity-driven tilt (`~22°–28°` default scroll tilt, `~12°–19°` tactile hover wobble, `0.40` crisp settle damping) with subtle jelly squash-and-stretch and buoyant neighbor water-ripple push.
- **Zero-Gap Cold App Launching**: When launching cold-booting apps like ChatGPT or Xcode, `AppLauncher` monitors `isFinishedLaunching` plus permission-free `CGWindowList` layer-0 window visibility behind the silk wave. While the app initializes, the centered orb keeps spinning smoothly with gentle ripple pulses; the moment the app paints its window, the orb executes a velocity-matched C¹ revolution to `0°` front face → slingshot wind-up → 15-shell radial zoom motion blur straight into the ready app (with `Esc` cancel support at any time).
- **Zero-Flash Mirror Dismiss**: Pressing `Esc` or clicking empty space smoothly dissolves labels → shadows → orbs → silk waves radially outward with an explicit transparent GPU flush and post-hide render guard.

### 3. Instant Cold-Start & Zero-Stutter Re-Open Architecture
- **Sub-Millisecond Caching**: Cached app list (`apps_cache.json`) displays in `< 1ms` while background disk rescan reconciles changes quietly; pre-rasterized icons persist in an mtime-validated **LZ4 disk cache** (`~/Library/Caches/VitaBoard/icons_v1/`), restoring Page 0 to GPU in milliseconds.
- **Non-Blocking Main Thread**: Parallel multi-core CoreGraphics icon decoding & CoreText label rasterization with batched single-command-buffer mipmap generation, dedicated background-queue `AVAudioEngine` procedural water-drop chimes, same-screen Metal swapchain reuse, synchronous Frame-0 submit, and `0.0%` idle CPU usage when hidden.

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

> Drag `build/VitaBoard.app` into `/Applications` for permanent everyday use.

### Run Tests & Export Animation Frames

```bash
# Run full Swift Testing suite (12 geometry, physics, cache, window & launch-continuity tests)
swift test

# Export all 6 live Metal + SwiftUI README animation frame sequences
./build/VitaBoard.app/Contents/MacOS/VitaBoard --export-readme /tmp/vitaboard_frames
```

---

## Controls & Shortcuts

| Action | Shortcut / Gesture |
| --- | --- |
| **Toggle VitaBoard** | `Option + Space`, `F4`, `Control + Option + L`, or click the Menu Bar icon |
| **Open Settings** | Menu Bar → **VitaBoard Settings…** (opens standalone window), or `Cmd + ,` / right-click inside Launchpad |
| **Enable Developer Menu** | Settings → **General** → toggle **Show Developer Menu** to reveal the Developer sidebar pane |
| **Switch Language** | Settings → **General**, Menu Bar, or Context Menu (live zero-restart switch) |
| **Switch Pages** | Two-finger vertical trackpad swipe, scroll wheel, Arrow keys, `PageUp`/`PageDown`, `Space`, or left-edge dots |
| **Reorder Bubbles** | Click and drag any bubble into another slot (drag near top/bottom edge to flip pages; saved automatically) |
| **Dismiss / Cancel Wait** | `Esc` or click empty background |
| **Close Settings Window** | Red close button, `Cmd + W`, or `Esc` |
| **Rescan Apps** | `Cmd + R` or Menu Bar → **Rescan Applications** |

---

## Architecture

```text
Sources/
├── VitaBoardApp/
│   └── main.swift                      # NSApplication bootstrap
└── VitaBoardCore/
    ├── AppDelegate.swift               # Menu bar agent, cached async startup, hotkeys & window sync
    ├── Models/
    │   ├── VitaSettings.swift          # @Observable settings, 3 feel presets, v5 migration & reset
    │   ├── Localization.swift          # Live Simplified Chinese / English string catalog
    │   └── AppEntry.swift              # App metadata, custom order & <1ms startup app cache
    ├── Services/
    │   ├── AppScanner.swift            # Off-main .app discovery with localized display names
    │   ├── GlobalHotkey.swift          # Carbon RegisterEventHotKey (no Accessibility prompt)
    │   ├── AppLauncher.swift           # Background launch + permission-free layer-0 window readiness monitor
    │   └── VitaSoundEngine.swift       # Off-main serial-queue AVAudioEngine water-drop synth
    ├── Engine/
    │   ├── VitaGridLayout.swift        # 4-5-4-5-4 / 3-4-3 / 5-6-5-6-5 honeycomb layout math
    │   └── VitaPhysicsEngine.swift     # 120Hz springs, 2-axis 3D pendulum, mirror dismiss & wait-spin launch
    ├── Rendering/
    │   ├── Shaders.metal               # 6-pass Metal shaders (waves/motes/ripples/shadows/3D glass/labels/dots)
    │   ├── BubbleMesh.swift            # Procedural 3D beveled lenticular glass coin mesh
    │   ├── IconTextureAtlas.swift      # LZ4 disk icon cache, parallel pre-warming, batched mipmaps & CoreText
    │   ├── VitaMetalRenderer.swift     # 120Hz 4× MSAA pipeline & offscreen GPU capture
    │   └── ReadmeAssetExporter.swift   # Automated 6-suite animated GIF frame exporter
    └── UI/
        ├── LaunchpadWindow.swift       # Swapchain-reusing, instant Frame-0 fullscreen borderless window
        ├── LaunchpadView.swift         # Trackpad, scroll, hover, drag, keyboard & context menu input
        └── SettingsWindow.swift        # Native macOS split-sidebar Settings window & Developer menu
```

---

## License & Credits

- Released under the **[MIT License](LICENSE)**.
- Inspired by the timeless tactile craft of **Sony PlayStation Vita LiveArea**.
