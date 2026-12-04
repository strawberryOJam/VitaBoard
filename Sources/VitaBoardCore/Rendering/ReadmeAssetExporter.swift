import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Renders authentic GPU screenshots and animation frames directly from the live Metal + SwiftUI
/// pipeline for documentation and visual QA.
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

        let hiRes = CGSize(width: 1600, height: 900)
        var blueSnap = VitaSettingsSnapshot()
        blueSnap.waveTheme = .classicBlue

        var greenSnap = VitaSettingsSnapshot()
        greenSnap.waveTheme = .emeraldGreen

        // 1. Hero Classic Vita Blue grid (1600x900)
        physics.snapToSteadyState(page: 0, viewportSize: hiRes, settings: blueSnap)
        for _ in 0..<4 { physics.step(dt: 1.0 / 60.0, viewportSize: hiRes, settings: blueSnap) }
        _ = renderer.renderOffscreenSnapshot(
            to: outDir.appendingPathComponent("hero-blue.png"),
            viewportPoints: hiRes,
            backingScale: 1.0,
            settings: blueSnap
        )

        // 2. Emerald Green LiveArea theme (1600x900)
        physics.snapToSteadyState(page: 1, viewportSize: hiRes, settings: greenSnap)
        for _ in 0..<4 { physics.step(dt: 1.0 / 60.0, viewportSize: hiRes, settings: greenSnap) }
        _ = renderer.renderOffscreenSnapshot(
            to: outDir.appendingPathComponent("theme-green.png"),
            viewportPoints: hiRes,
            backingScale: 1.0,
            settings: greenSnap
        )

        // 3. Dramatic 42° 3D Pendulum Rocking during vertical scroll
        physics.snapToSteadyState(page: 0, viewportSize: hiRes, settings: blueSnap)
        physics.stepPage(delta: 1, viewportSize: hiRes, settings: blueSnap)
        for _ in 0..<8 { physics.step(dt: 1.0 / 60.0, viewportSize: hiRes, settings: blueSnap) }
        _ = renderer.renderOffscreenSnapshot(
            to: outDir.appendingPathComponent("scroll-3d-rock.png"),
            viewportPoints: hiRes,
            backingScale: 1.0,
            settings: blueSnap
        )

        // 4. 3D Glass Coin-Flip Spin (exposing beveled glass rim & frosted mirrored back face)
        let featuredIdx = apps.firstIndex(where: { $0.name == "ChatGPT" })
            ?? apps.firstIndex(where: { $0.name == "App Store" })
            ?? min(11, max(0, apps.count - 1))
        physics.forceLaunchPreview(
            appIndex: featuredIdx,
            phase: .spinning(elapsed: 0.42, duration: 1.0),
            bgAlpha: 1.0,
            viewportSize: hiRes,
            settings: greenSnap
        )
        _ = renderer.renderOffscreenSnapshot(
            to: outDir.appendingPathComponent("launch-3d-spin.png"),
            viewportPoints: hiRes,
            backingScale: 1.0,
            settings: greenSnap
        )

        // 5. 15-Shell Radial Zoom Motion Blur Fly-Out
        physics.forceLaunchPreview(
            appIndex: featuredIdx,
            phase: .flyOut(elapsed: 0.24, duration: 0.40),
            bgAlpha: 0.94,
            viewportSize: hiRes,
            settings: blueSnap
        )
        _ = renderer.renderOffscreenSnapshot(
            to: outDir.appendingPathComponent("launch-flyout-blur.png"),
            viewportPoints: hiRes,
            backingScale: 1.0,
            settings: blueSnap
        )

        // 6. Real SwiftUI Settings panel screenshots (简体中文 & English) composited over live VitaBoard!
        exportSettingsComposite(
            language: .zhHans,
            backgroundURL: outDir.appendingPathComponent("hero-blue.png"),
            outputURL: outDir.appendingPathComponent("settings-zh.png")
        )
        exportSettingsComposite(
            language: .en,
            backgroundURL: outDir.appendingPathComponent("theme-green.png"),
            outputURL: outDir.appendingPathComponent("settings-en.png")
        )

        // 7. Smooth 24fps animated showcase frames (960x540) for README demo.gif
        let gifDir = outDir.appendingPathComponent("_gif_frames", isDirectory: true)
        try? fm.removeItem(at: gifDir)
        try? fm.createDirectory(at: gifDir, withIntermediateDirectories: true)

        let gifSize = CGSize(width: 960, height: 540)
        var gifSnap = VitaSettingsSnapshot()
        gifSnap.waveTheme = .classicBlue
        gifSnap.openSpeed = 1.45

        var frameNum = 0
        func captureFrame() {
            let name = String(format: "f_%03d.png", frameNum)
            _ = renderer.renderOffscreenSnapshot(
                to: gifDir.appendingPathComponent(name),
                viewportPoints: gifSize,
                backingScale: 1.0,
                settings: gifSnap
            )
            frameNum += 1
        }

        // Phase A (0.0s - 1.1s, 26 frames): Foreground 3D Zoom-In Entrance -> settle
        physics.beginPresentation(viewportSize: gifSize, settings: gifSnap)
        for _ in 0..<26 {
            physics.step(dt: 1.0 / 24.0, viewportSize: gifSize, settings: gifSnap)
            captureFrame()
        }

        // Phase B (1.1s - 2.3s, 28 frames): Vertical scroll to page 1 with dramatic 3D pendulum rocking!
        physics.stepPage(delta: 1, viewportSize: gifSize, settings: gifSnap)
        for _ in 0..<28 {
            physics.step(dt: 1.0 / 24.0, viewportSize: gifSize, settings: gifSnap)
            captureFrame()
        }

        // Phase C (2.3s - 3.2s, 22 frames): Cursor sweeps onto featured bubble on page 1 -> vivid 3D hover wobble!
        let metrics = VitaGridMetrics(viewportSize: gifSize, settings: gifSnap)
        let page1TargetIdx = min(22 + 10, max(0, apps.count - 1))
        let targetCenter = metrics.geometry(forGlobalIndex: page1TargetIdx).position
        let sweepStart = CGPoint(x: targetCenter.x - 130, y: targetCenter.y + 60)
        let sweepEnd = CGPoint(x: targetCenter.x + metrics.bubbleRadius * 0.55, y: targetCenter.y - metrics.bubbleRadius * 0.35)
        for i in 0..<22 {
            let t = min(1.0, Double(i) / 7.0)
            let pt = CGPoint(
                x: sweepStart.x + (sweepEnd.x - sweepStart.x) * t,
                y: sweepStart.y + (sweepEnd.y - sweepStart.y) * t
            )
            physics.handlePointerMoved(to: pt, viewportSize: gifSize, settings: gifSnap)
            physics.step(dt: 1.0 / 24.0, viewportSize: gifSize, settings: gifSnap)
            captureFrame()
        }

        // Phase D (3.2s - 4.7s, 36 frames): Click bubble -> left sweep + ripple + 3D coin flip + slingshot windup + motion-blur flyout!
        physics.triggerLaunch(
            appIndex: page1TargetIdx,
            startCenter: targetCenter,
            bubbleRadius: metrics.bubbleRadius,
            settings: gifSnap
        )
        for _ in 0..<36 {
            physics.step(dt: 1.0 / 24.0, viewportSize: gifSize, settings: gifSnap)
            if physics.backgroundAlpha < 0.08 { break }
            captureFrame()
        }

        print("README_ASSETS_EXPORTED frames=\(frameNum) dir=\(outDir.path)")
    }

    private static func exportSettingsComposite(
        language: AppLanguage,
        backgroundURL: URL,
        outputURL: URL
    ) {
        guard let bgImage = NSImage(contentsOf: backgroundURL) else { return }
        let tempSettings = VitaSettings(loadFromDefaults: false)
        tempSettings.data.language = language
        tempSettings.data.waveTheme = (language == .zhHans) ? .classicBlue : .emeraldGreen

        let panelW: CGFloat = 472
        let contentH: CGFloat = 628
        let titlebarH: CGFloat = 28
        let totalH = contentH + titlebarH

        let rootView = VitaBoardSettingsView(
            settings: tempSettings,
            onRescanApps: {},
            onSortAppsAZ: {},
            onResetAppOrder: {},
            onQuit: {}
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = CGRect(x: 0, y: 0, width: panelW, height: contentH)
        hosting.appearance = NSAppearance(named: .aqua)

        // Host temporarily in an offscreen borderless window so AppKit lays out real native controls crisply
        let offWindow = NSWindow(
            contentRect: CGRect(x: -4000, y: -4000, width: panelW, height: contentH),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        offWindow.appearance = NSAppearance(named: .aqua)
        offWindow.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        offWindow.displayIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        let panelContentImg = NSImage(size: hosting.bounds.size)
        panelContentImg.addRepresentation(rep)
        offWindow.orderOut(nil)

        // Composite background + floating macOS Settings window with rounded corners, traffic lights & soft shadow
        let outW = 1600
        let outH = 900
        guard let canvasRep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: outW,
            pixelsHigh: outH,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }

        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep: canvasRep)!
        NSGraphicsContext.current = ctx
        let cg = ctx.cgContext

        bgImage.draw(in: CGRect(x: 0, y: 0, width: outW, height: outH))

        // Place floating window gracefully slightly right-of-center over the live grid
        let winX: CGFloat = CGFloat(outW) * 0.50 - panelW * 0.16
        let winY: CGFloat = (CGFloat(outH) - totalH) * 0.5
        let winRect = CGRect(x: winX, y: winY, width: panelW, height: totalH)
        let cornerR: CGFloat = 12

        // Crisp macOS floating panel shadow
        cg.saveGState()
        cg.setShadow(offset: CGSize(width: 0, height: -18), blur: 48, color: NSColor.black.withAlphaComponent(0.45).cgColor)
        let windowPath = CGPath(roundedRect: winRect, cornerWidth: cornerR, cornerHeight: cornerR, transform: nil)
        cg.addPath(windowPath)
        cg.setFillColor(NSColor(calibratedWhite: 0.96, alpha: 1.0).cgColor)
        cg.fillPath()
        cg.restoreGState()

        // Clip inside rounded window frame
        cg.saveGState()
        cg.addPath(windowPath)
        cg.clip()

        // Draw SwiftUI settings body
        panelContentImg.draw(in: CGRect(x: winX, y: winY, width: panelW, height: contentH))

        // Draw native macOS titlebar strip + traffic lights + localized title
        let tbRect = CGRect(x: winX, y: winY + contentH, width: panelW, height: titlebarH)
        cg.setFillColor(NSColor(calibratedWhite: 0.965, alpha: 1.0).cgColor)
        cg.fill(tbRect)
        cg.setFillColor(NSColor(calibratedWhite: 0.86, alpha: 1.0).cgColor)
        cg.fill(CGRect(x: winX, y: winY + contentH, width: panelW, height: 1))

        let lights: [(CGFloat, NSColor)] = [
            (18, NSColor(calibratedRed: 1.0, green: 0.37, blue: 0.34, alpha: 1)),
            (38, NSColor(calibratedRed: 1.0, green: 0.74, blue: 0.18, alpha: 1)),
            (58, NSColor(calibratedRed: 0.16, green: 0.79, blue: 0.25, alpha: 1))
        ]
        for (lx, col) in lights {
            cg.setFillColor(col.cgColor)
            cg.fillEllipse(in: CGRect(x: winX + lx - 6, y: winY + contentH + 8, width: 12, height: 12))
        }

        let titlePara = NSMutableParagraphStyle()
        titlePara.alignment = .center
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: 0.15, alpha: 1.0),
            .paragraphStyle: titlePara
        ]
        let titleStr = tempSettings.l10n.settingsWindowTitle
        NSAttributedString(string: titleStr, attributes: titleAttrs).draw(
            in: CGRect(x: winX, y: winY + contentH + 5, width: panelW, height: 18)
        )

        cg.restoreGState()

        // Subtle 1px outer hairline border
        cg.addPath(windowPath)
        cg.setStrokeColor(NSColor.black.withAlphaComponent(0.18).cgColor)
        cg.setLineWidth(1.0)
        cg.strokePath()

        NSGraphicsContext.restoreGraphicsState()

        if let pngData = canvasRep.representation(using: .png, properties: [:]) {
            try? pngData.write(to: outputURL)
        }
    }
}
