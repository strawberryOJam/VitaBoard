import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Renders authentic GPU animation frame sequences directly from the live Metal + SwiftUI
/// pipeline to assemble crisp animated GIF showcases for README documentation.
@MainActor
public enum ReadmeAssetExporter {
    public static func exportAll(
        to outDir: URL,
        apps: [AppEntry],
        renderer: VitaMetalRenderer,
        physics: VitaPhysicsEngine,
        settings: VitaSettings
    ) {
        let fm = FileManager.default
        try? fm.createDirectory(at: outDir, withIntermediateDirectories: true)

        // 1. Hero demo.gif frames (960x540 @ 24fps): Enter -> Scroll -> Hover -> Seamless Wait-Spin Launch!
        let demoCount = exportHeroDemoFrames(
            to: outDir.appendingPathComponent("_demo_frames", isDirectory: true),
            apps: apps,
            renderer: renderer,
            physics: physics
        )

        // 2. themes.gif frames (760x428 @ 20fps): Cycling all 8 live silk-wave themes
        let themesCount = exportThemesFrames(
            to: outDir.appendingPathComponent("_themes_frames", isDirectory: true),
            renderer: renderer,
            physics: physics
        )

        // 3. scroll-wobble.gif frames (760x428 @ 24fps): Refined 3D pendulum page scroll + cursor hover wobble
        let scrollCount = exportScrollWobbleFrames(
            to: outDir.appendingPathComponent("_scroll_wobble_frames", isDirectory: true),
            apps: apps,
            renderer: renderer,
            physics: physics
        )

        // 4. launch-seamless.gif frames (760x428 @ 24fps): Continuous wait-spin + ripple pulse + C1 settle + 15-shell blur flyout
        let launchCount = exportSeamlessLaunchFrames(
            to: outDir.appendingPathComponent("_launch_frames", isDirectory: true),
            apps: apps,
            renderer: renderer,
            physics: physics
        )

        // 5. dismiss-smooth.gif frames (760x428 @ 24fps): Silky mirror zoom-out exit over macOS desktop + instant reopen
        let dismissCount = exportSmoothDismissFrames(
            to: outDir.appendingPathComponent("_dismiss_frames", isDirectory: true),
            renderer: renderer,
            physics: physics
        )

        // 6. settings-showcase.gif frames (800x450 @ 12fps): Redesigned native sidebar Settings + Developer menu + EN/ZH switch
        let settingsCount = exportSettingsTourFrames(
            to: outDir.appendingPathComponent("_settings_frames", isDirectory: true),
            renderer: renderer,
            physics: physics
        )

        print(
            "README_GIF_FRAMES_EXPORTED demo=\(demoCount) themes=\(themesCount) scroll=\(scrollCount) " +
            "launch=\(launchCount) dismiss=\(dismissCount) settings=\(settingsCount) dir=\(outDir.path)"
        )
    }

    // MARK: - 1. Hero Demo Sequence

    private static func exportHeroDemoFrames(
        to dir: URL,
        apps: [AppEntry],
        renderer: VitaMetalRenderer,
        physics: VitaPhysicsEngine
    ) -> Int {
        prepareCleanDir(dir)
        let size = CGSize(width: 960, height: 540)
        var snap = VitaSettingsSnapshot()
        snap.waveTheme = .classicBlue
        snap.openSpeed = 1.40

        var idx = 0
        func cap(overDesktop: Bool = false) {
            let url = dir.appendingPathComponent(String(format: "f_%03d.png", idx))
            _ = renderer.renderOffscreenSnapshot(to: url, viewportPoints: size, backingScale: 1.0, settings: snap)
            if overDesktop {
                compositeOverDesktopWallpaper(imageURL: url, width: Int(size.width), height: Int(size.height))
            }
            idx += 1
        }

        // Phase A: Instant Frame-0 foreground 3D zoom-in entrance (24 frames)
        physics.beginPresentation(viewportSize: size, settings: snap)
        for _ in 0..<24 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap(overDesktop: physics.backgroundAlpha < 0.99)
        }

        // Phase B: Vertical page scroll with refined 3D pendulum tilt (26 frames)
        physics.stepPage(delta: 1, viewportSize: size, settings: snap)
        for _ in 0..<26 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap()
        }

        // Phase C: Cursor glides across bubbles -> crisp 3D hover wobble (20 frames)
        let metrics = VitaGridMetrics(viewportSize: size, settings: snap)
        let targetIdx = min(22 + 10, max(0, apps.count - 1))
        let targetCenter = metrics.geometry(forGlobalIndex: targetIdx).position
        let sweepStart = CGPoint(x: targetCenter.x - 135, y: targetCenter.y + 55)
        let sweepEnd = CGPoint(x: targetCenter.x + metrics.bubbleRadius * 0.55, y: targetCenter.y - metrics.bubbleRadius * 0.35)
        for i in 0..<20 {
            let t = min(1.0, Double(i) / 7.0)
            let pt = CGPoint(
                x: sweepStart.x + (sweepEnd.x - sweepStart.x) * t,
                y: sweepStart.y + (sweepEnd.y - sweepStart.y) * t
            )
            physics.handlePointerMoved(to: pt, viewportSize: size, settings: snap)
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap()
        }

        // Phase D: Click bubble -> continuous spin -> ready -> align 0° -> slingshot wind-up -> 15-shell blur flyout!
        let appID = apps[targetIdx].id
        physics.triggerLaunch(appIndex: targetIdx, startCenter: targetCenter, bubbleRadius: metrics.bubbleRadius, settings: snap)
        physics.beginWaitingForLaunchedApp(appID: appID)
        for f in 0..<52 {
            if f == 20 {
                physics.markLaunchedAppReady(appID: appID)
            }
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            if physics.isHidden { break }
            cap(overDesktop: physics.backgroundAlpha < 0.99)
        }
        return idx
    }

    // MARK: - 2. Eight Silk Wave Themes Showcase

    private static func exportThemesFrames(
        to dir: URL,
        renderer: VitaMetalRenderer,
        physics: VitaPhysicsEngine
    ) -> Int {
        prepareCleanDir(dir)
        let size = CGSize(width: 760, height: 428)
        let themes: [WaveTheme] = [
            .classicBlue, .emeraldGreen, .aquaCyan, .royalPurple,
            .sakuraPink, .sunsetOrange, .crimsonRed, .graphite
        ]

        var idx = 0
        var snap = VitaSettingsSnapshot()
        physics.snapToSteadyState(page: 0, viewportSize: size, settings: snap)

        for (tIdx, theme) in themes.enumerated() {
            snap.waveTheme = theme
            // 12 frames per theme @ 20fps (0.6s each = 4.8s smooth tour across all 8 palettes!)
            for f in 0..<12 {
                // Subtle cursor virtual-gyro sweep so specular highlights shimmer organically
                let phase = Double(tIdx * 12 + f) / 96.0 * Double.pi * 2.0
                let gyroPt = CGPoint(
                    x: size.width * (0.5 + 0.28 * cos(phase)),
                    y: size.height * (0.5 + 0.22 * sin(phase))
                )
                physics.handlePointerMoved(to: gyroPt, viewportSize: size, settings: snap)
                physics.step(dt: 1.0 / 20.0, viewportSize: size, settings: snap)
                let url = dir.appendingPathComponent(String(format: "f_%03d.png", idx))
                _ = renderer.renderOffscreenSnapshot(to: url, viewportPoints: size, backingScale: 1.0, settings: snap)
                idx += 1
            }
        }
        return idx
    }

    // MARK: - 3. Refined 3D Pendulum Scroll & Hover Wobble

    private static func exportScrollWobbleFrames(
        to dir: URL,
        apps: [AppEntry],
        renderer: VitaMetalRenderer,
        physics: VitaPhysicsEngine
    ) -> Int {
        prepareCleanDir(dir)
        let size = CGSize(width: 760, height: 428)
        var snap = VitaSettingsSnapshot()
        snap.waveTheme = .classicBlue
        physics.snapToSteadyState(page: 0, viewportSize: size, settings: snap)

        var idx = 0
        func cap() {
            let url = dir.appendingPathComponent(String(format: "f_%03d.png", idx))
            _ = renderer.renderOffscreenSnapshot(to: url, viewportPoints: size, backingScale: 1.0, settings: snap)
            idx += 1
        }

        // Scroll Page 0 -> Page 1 -> settle -> Page 1 -> Page 0
        for _ in 0..<6 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap()
        }
        physics.stepPage(delta: 1, viewportSize: size, settings: snap)
        for _ in 0..<26 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap()
        }
        physics.stepPage(delta: -1, viewportSize: size, settings: snap)
        for _ in 0..<26 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap()
        }

        // Sweep cursor smoothly across 3 adjacent bubbles in Row 2 to showcase tactile hover wobble & neighbor push
        let metrics = VitaGridMetrics(viewportSize: size, settings: snap)
        let spots = [9, 10, 11].compactMap { i -> CGPoint? in
            apps.indices.contains(i) ? metrics.geometry(forGlobalIndex: i).position : nil
        }
        if spots.count == 3 {
            let pathPts = [
                CGPoint(x: spots[0].x - 80, y: spots[0].y + 20),
                CGPoint(x: spots[0].x + 12, y: spots[0].y - 10),
                CGPoint(x: spots[1].x + 14, y: spots[1].y - 8),
                CGPoint(x: spots[2].x + 12, y: spots[2].y - 10)
            ]
            for seg in 0..<3 {
                for step in 0..<12 {
                    let t = Double(step) / 11.0
                    let a = pathPts[seg]
                    let b = pathPts[seg + 1]
                    let pt = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                    physics.handlePointerMoved(to: pt, viewportSize: size, settings: snap)
                    physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
                    cap()
                }
            }
        }
        return idx
    }

    // MARK: - 4. Seamless Cold-App Launch Continuity

    private static func exportSeamlessLaunchFrames(
        to dir: URL,
        apps: [AppEntry],
        renderer: VitaMetalRenderer,
        physics: VitaPhysicsEngine
    ) -> Int {
        prepareCleanDir(dir)
        let size = CGSize(width: 760, height: 428)
        var snap = VitaSettingsSnapshot()
        snap.waveTheme = .emeraldGreen
        snap.openSpeed = 1.35

        physics.snapToSteadyState(page: 0, viewportSize: size, settings: snap)
        let metrics = VitaGridMetrics(viewportSize: size, settings: snap)
        let featuredIdx = apps.firstIndex(where: { $0.name == "ChatGPT" || $0.name == "哔哩哔哩" || $0.name == "飞书" })
            ?? min(10, max(0, apps.count - 1))
        let page = metrics.geometry(forGlobalIndex: featuredIdx).page
        physics.snapToSteadyState(page: page, viewportSize: size, settings: snap)
        let center = metrics.geometry(forGlobalIndex: featuredIdx).position

        var idx = 0
        func cap(overDesktop: Bool = false) {
            let url = dir.appendingPathComponent(String(format: "f_%03d.png", idx))
            _ = renderer.renderOffscreenSnapshot(to: url, viewportPoints: size, backingScale: 1.0, settings: snap)
            if overDesktop {
                compositeOverDesktopWallpaper(imageURL: url, width: Int(size.width), height: Int(size.height))
            }
            idx += 1
        }

        // Brief steady beat before click
        for _ in 0..<8 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap()
        }

        // Launch + simulate cold app loading for 1.35s (32 frames of continuous center spin + water-ripple pulse!)
        let appID = apps[featuredIdx].id
        physics.triggerLaunch(appIndex: featuredIdx, startCenter: center, bubbleRadius: metrics.bubbleRadius, settings: snap)
        physics.beginWaitingForLaunchedApp(appID: appID)

        for f in 0..<80 {
            if f == 34 {
                physics.markLaunchedAppReady(appID: appID)
            }
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            if physics.isHidden { break }
            cap(overDesktop: physics.backgroundAlpha < 0.99)
        }

        // Hold 8 clean frames of the revealed desktop/app backdrop so loop feels super polished
        for _ in 0..<8 {
            let url = dir.appendingPathComponent(String(format: "f_%03d.png", idx))
            writeDesktopWallpaperPNG(to: url, width: Int(size.width), height: Int(size.height))
            idx += 1
        }
        return idx
    }

    // MARK: - 5. Silky Mirror Zoom-Out Dismiss & Instant Frame-0 Re-Open

    private static func exportSmoothDismissFrames(
        to dir: URL,
        renderer: VitaMetalRenderer,
        physics: VitaPhysicsEngine
    ) -> Int {
        prepareCleanDir(dir)
        let size = CGSize(width: 760, height: 428)
        var snap = VitaSettingsSnapshot()
        snap.waveTheme = .royalPurple
        physics.snapToSteadyState(page: 0, viewportSize: size, settings: snap)

        var idx = 0
        func cap() {
            let url = dir.appendingPathComponent(String(format: "f_%03d.png", idx))
            _ = renderer.renderOffscreenSnapshot(to: url, viewportPoints: size, backingScale: 1.0, settings: snap)
            compositeOverDesktopWallpaper(imageURL: url, width: Int(size.width), height: Int(size.height))
            idx += 1
        }

        // Steady open state (12 frames)
        for _ in 0..<12 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap()
        }

        // Smooth radial zoom-out exit -> exact zero-flash clean transparent flush!
        physics.beginDismiss()
        for _ in 0..<24 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            if physics.isHidden { break }
            cap()
        }

        // Clean desktop rest (10 frames)
        for _ in 0..<10 {
            let url = dir.appendingPathComponent(String(format: "f_%03d.png", idx))
            writeDesktopWallpaperPNG(to: url, width: Int(size.width), height: Int(size.height))
            idx += 1
        }

        // Instant Frame-0 zoom-in reopen (24 frames)
        physics.beginPresentation(viewportSize: size, settings: snap)
        for _ in 0..<24 {
            physics.step(dt: 1.0 / 24.0, viewportSize: size, settings: snap)
            cap()
        }
        return idx
    }

    // MARK: - 6. Animated Redesigned Settings + Developer Menu Tour

    private static func exportSettingsTourFrames(
        to dir: URL,
        renderer: VitaMetalRenderer,
        physics: VitaPhysicsEngine
    ) -> Int {
        prepareCleanDir(dir)
        let outW = 800
        let outH = 450
        let bgSize = CGSize(width: 1600, height: 900)

        struct TourStep {
            let lang: AppLanguage
            let theme: WaveTheme
            let section: SettingsSection
            let devCategory: DeveloperCategory
            let devMode: Bool
            let darkAppearance: Bool
            let frames: Int
        }

        let steps: [TourStep] = [
            TourStep(lang: .zhHans, theme: .classicBlue, section: .appearance, devCategory: .physics, devMode: false, darkAppearance: true, frames: 12),
            TourStep(lang: .zhHans, theme: .emeraldGreen, section: .appearance, devCategory: .physics, devMode: false, darkAppearance: true, frames: 10),
            TourStep(lang: .zhHans, theme: .sakuraPink, section: .appearance, devCategory: .physics, devMode: false, darkAppearance: true, frames: 10),
            TourStep(lang: .zhHans, theme: .classicBlue, section: .experience, devCategory: .physics, devMode: false, darkAppearance: true, frames: 12),
            TourStep(lang: .zhHans, theme: .classicBlue, section: .general, devCategory: .physics, devMode: true, darkAppearance: true, frames: 12),
            TourStep(lang: .zhHans, theme: .classicBlue, section: .developer, devCategory: .physics, devMode: true, darkAppearance: true, frames: 14),
            TourStep(lang: .en, theme: .aquaCyan, section: .appearance, devCategory: .physics, devMode: true, darkAppearance: true, frames: 14)
        ]

        let tmpBgURL = dir.appendingPathComponent("_tmp_bg.png")
        var idx = 0

        for step in steps {
            var snap = VitaSettingsSnapshot()
            snap.waveTheme = step.theme
            snap.language = step.lang
            snap.developerModeEnabled = step.devMode
            physics.snapToSteadyState(page: 0, viewportSize: bgSize, settings: snap)

            // Render crisp SwiftUI Settings panel once for this step
            guard let panelImg = renderSettingsPanelImage(
                snap: snap,
                section: step.section,
                devCategory: step.devCategory,
                darkMode: step.darkAppearance
            ) else { continue }

            // Composite over live drifting silk waves for `step.frames` frames @ 12fps!
            for _ in 0..<step.frames {
                physics.step(dt: 1.0 / 12.0, viewportSize: bgSize, settings: snap)
                _ = renderer.renderOffscreenSnapshot(to: tmpBgURL, viewportPoints: bgSize, backingScale: 1.0, settings: snap)
                let frameURL = dir.appendingPathComponent(String(format: "f_%03d.png", idx))
                compositeSettingsOverBackground(
                    panelImage: panelImg,
                    backgroundURL: tmpBgURL,
                    outputURL: frameURL,
                    outW: outW,
                    outH: outH
                )
                idx += 1
            }
        }

        try? FileManager.default.removeItem(at: tmpBgURL)
        return idx
    }

    // MARK: - Helpers

    private static func prepareCleanDir(_ dir: URL) {
        let fm = FileManager.default
        try? fm.removeItem(at: dir)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private static func renderSettingsPanelImage(
        snap: VitaSettingsSnapshot,
        section: SettingsSection,
        devCategory: DeveloperCategory,
        darkMode: Bool
    ) -> NSImage? {
        let tempSettings = VitaSettings(loadFromDefaults: false)
        tempSettings.data = snap

        let panelW: CGFloat = 676
        let panelH: CGFloat = 596

        let rootView = VitaBoardSettingsView(
            settings: tempSettings,
            initialSection: section,
            initialDevCategory: devCategory,
            onRescanApps: {},
            onSortAppsAZ: {},
            onResetAppOrder: {},
            onQuit: {}
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.safeAreaRegions = []
        hosting.frame = CGRect(x: 0, y: 0, width: panelW, height: panelH)
        let appearance = NSAppearance(named: darkMode ? .darkAqua : .aqua)
        hosting.appearance = appearance

        let offWindow = NSWindow(
            contentRect: CGRect(x: -4000, y: -4000, width: panelW, height: panelH),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        offWindow.appearance = appearance
        offWindow.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        offWindow.displayIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else {
            offWindow.orderOut(nil)
            return nil
        }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let img = NSImage(size: hosting.bounds.size)
        img.addRepresentation(rep)
        offWindow.orderOut(nil)
        return img
    }

    private static func compositeSettingsOverBackground(
        panelImage: NSImage,
        backgroundURL: URL,
        outputURL: URL,
        outW: Int,
        outH: Int
    ) {
        guard let bgImage = NSImage(contentsOf: backgroundURL) else { return }
        guard let canvasRep = makeRGBABitmap(width: outW, height: outH) else { return }

        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: canvasRep)!
        NSGraphicsContext.current = ctx
        let cg = ctx.cgContext

        bgImage.draw(in: CGRect(x: 0, y: 0, width: outW, height: outH))

        // Scale the 676x596 Settings window proportionally onto the 800x450 canvas (~382x337)
        let scale: CGFloat = CGFloat(outH) / 900.0 * 1.15
        let winW: CGFloat = 676 * scale
        let winH: CGFloat = 596 * scale
        let winX: CGFloat = (CGFloat(outW) - winW) * 0.5
        let winY: CGFloat = (CGFloat(outH) - winH) * 0.5
        let winRect = CGRect(x: winX, y: winY, width: winW, height: winH)
        let cornerR: CGFloat = 14 * scale

        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 34 * scale, color: NSColor.black.withAlphaComponent(0.55).cgColor)
        let windowPath = CGPath(roundedRect: winRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
        cg.addPath(windowPath)
        cg.setFillColor(NSColor(calibratedWhite: 0.13, alpha: 0.96).cgColor)
        cg.fillPath()
        cg.restoreGState()

        cg.saveGState()
        cg.addPath(windowPath)
        cg.clip()
        panelImage.draw(in: winRect)

        // Native traffic light dots integrated neatly inside sidebar top-left
        let dotD: CGFloat = 12 * scale
        let lights: [(CGFloat, NSColor)] = [
            (20, NSColor(calibratedRed: 1.0, green: 0.37, blue: 0.34, alpha: 1)),
            (40, NSColor(calibratedRed: 1.0, green: 0.74, blue: 0.18, alpha: 1)),
            (60, NSColor(calibratedRed: 0.16, green: 0.79, blue: 0.25, alpha: 1))
        ]
        for (lx, col) in lights {
            cg.setFillColor(col.cgColor)
            cg.fillEllipse(in: CGRect(
                x: winX + lx * scale - dotD * 0.5,
                y: winY + winH - 22 * scale,
                width: dotD,
                height: dotD
            ))
        }
        cg.restoreGState()

        cg.addPath(windowPath)
        cg.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
        cg.setLineWidth(1.0)
        cg.strokePath()

        NSGraphicsContext.restoreGraphicsState()
        if let png = canvasRep.representation(using: .png, properties: [:]) {
            try? png.write(to: outputURL)
        }
    }

    private static func drawDesktopWallpaper(in cg: CGContext, width: Int, height: Int) {
        let w = CGFloat(width)
        let h = CGFloat(height)
        let cs = CGColorSpaceCreateDeviceRGB()

        // Calm Sonoma-style dusk desktop gradient with subtle warm horizon glow
        let grad = CGGradient(
            colorsSpace: cs,
            colors: [
                CGColor(colorSpace: cs, components: [0.08, 0.10, 0.17, 1.0])!,
                CGColor(colorSpace: cs, components: [0.14, 0.17, 0.28, 1.0])!,
                CGColor(colorSpace: cs, components: [0.24, 0.22, 0.33, 1.0])!,
                CGColor(colorSpace: cs, components: [0.12, 0.14, 0.22, 1.0])!
            ] as CFArray,
            locations: [0.0, 0.45, 0.78, 1.0]
        )!
        cg.drawLinearGradient(grad, start: CGPoint(x: 0, y: h), end: CGPoint(x: w, y: 0), options: [])

        // Subtle macOS menu bar & translucent Dock hint so transparent fade-to-desktop reads instantly!
        cg.setFillColor(CGColor(colorSpace: cs, components: [0, 0, 0, 0.28])!)
        cg.fill(CGRect(x: 0, y: h - 18, width: w, height: 18))

        let dockW = w * 0.38
        let dockH: CGFloat = 28
        let dockRect = CGRect(x: (w - dockW) * 0.5, y: 10, width: dockW, height: dockH)
        let dockPath = CGPath(roundedRect: dockRect, cornerWidth: 10, cornerHeight: 10, transform: nil)
        cg.addPath(dockPath)
        cg.setFillColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.14])!)
        cg.fillPath()
        cg.addPath(dockPath)
        cg.setStrokeColor(CGColor(colorSpace: cs, components: [1, 1, 1, 0.24])!)
        cg.setLineWidth(1.0)
        cg.strokePath()
    }

    private static func writeDesktopWallpaperPNG(to url: URL, width: Int, height: Int) {
        guard let rep = makeRGBABitmap(width: width, height: height) else { return }
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = ctx
        drawDesktopWallpaper(in: ctx.cgContext, width: width, height: height)
        NSGraphicsContext.restoreGraphicsState()
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }

    private static func compositeOverDesktopWallpaper(imageURL: URL, width: Int, height: Int) {
        guard let fg = NSImage(contentsOf: imageURL),
              let rep = makeRGBABitmap(width: width, height: height) else { return }
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: rep)!
        NSGraphicsContext.current = ctx
        drawDesktopWallpaper(in: ctx.cgContext, width: width, height: height)
        fg.draw(in: CGRect(x: 0, y: 0, width: width, height: height), from: .zero, operation: .sourceOver, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: imageURL)
        }
    }

    private static func makeRGBABitmap(width: Int, height: Int) -> NSBitmapImageRep? {
        NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
    }
}
