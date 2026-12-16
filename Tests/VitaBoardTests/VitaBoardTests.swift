import AppKit
import CoreGraphics
import Foundation
import Metal
import Testing
@testable import VitaBoardCore

@Suite("VitaBoard Core Geometry, Physics & Settings")
struct VitaBoardTests {

    @Test("4-5-4-5-4 staggered honeycomb grid has exact 22 slots and half-pitch stagger")
    func staggeredGridGeometry() {
        let settings = VitaSettingsSnapshot()
        let viewport = CGSize(width: 1920, height: 1080)
        let metrics = VitaGridMetrics(viewportSize: viewport, settings: settings)

        #expect(metrics.pattern.itemsPerPage == 22)
        #expect(metrics.pageCount(for: 22) == 1)
        #expect(metrics.pageCount(for: 23) == 2)
        #expect(metrics.pageCount(for: 100) == 5)

        // Row 0 has 4 items (slots 0..3), Row 1 has 5 items (slots 4..8)
        let r0c0 = metrics.geometry(forGlobalIndex: 0)
        let r0c3 = metrics.geometry(forGlobalIndex: 3)
        let r1c0 = metrics.geometry(forGlobalIndex: 4)
        let r1c1 = metrics.geometry(forGlobalIndex: 5)
        let r1c4 = metrics.geometry(forGlobalIndex: 8)

        #expect(r0c0.row == 0 && r0c0.column == 0)
        #expect(r1c0.row == 1 && r1c0.column == 0)

        // Exact half-pitch horizontal stagger between row 0 col 0 and row 1 col 0
        let staggerDelta = r0c0.position.x - r1c0.position.x
        #expect(abs(staggerDelta - metrics.colPitch * 0.5) < 0.01)

        // Symmetry around horizontal center
        let r0Mid = (r0c0.position.x + r0c3.position.x) * 0.5
        let r1Mid = (r1c0.position.x + r1c4.position.x) * 0.5
        #expect(abs(r0Mid - viewport.width * 0.5) < 0.01)
        #expect(abs(r1Mid - viewport.width * 0.5) < 0.01)

        // Adjacent horizontal pitch check
        #expect(abs((r1c1.position.x - r1c0.position.x) - metrics.colPitch) < 0.01)
    }

    @Test("Motion tab defaults and per-tab reset behave as expected")
    @MainActor
    func motionDefaultsAndReset() {
        let settings = VitaSettings(loadFromDefaults: false)
        let d = settings.data

        #expect(d.enterSpeed == 1.20)
        #expect(d.enterSpringStiffness == 165.0)
        #expect(d.enterOvershootDamping == 0.60)
        #expect(d.openSpins == 2)
        #expect(d.popHeightAndScale == 1.60)
        #expect(d.openSpeed == 1.40)
        #expect(d.flyOutZoom == 12.0)
        #expect(d.windUpBeforeFlyOut == 1.05)
        #expect(d.flyOutFadeStart == 0.60)
        #expect(d.backgroundFadeDuration == 0.45)

        // Reset tab restores only that tab
        settings.data.openSpins = 5
        settings.data.waveTheme = .emeraldGreen
        settings.resetTab(.motion)
        #expect(settings.data.openSpins == 2)
        #expect(settings.data.waveTheme == .emeraldGreen)
    }

    @Test("4-phase app launch state machine progresses through spin, wind-up, fly-out, and dismiss")
    @MainActor
    func launchAnimationLifecycle() {
        let engine = VitaPhysicsEngine()
        let apps = (0..<22).map { i in
            AppEntry(id: "com.test.app\(i)", name: "App \(i)", bundlePath: "/Applications/App\(i).app")
        }
        engine.setApps(apps)

        let viewport = CGSize(width: 1920, height: 1080)
        let settings = VitaSettingsSnapshot()
        engine.snapToSteadyState(page: 0, viewportSize: viewport, settings: settings)

        var launchedID: String?
        var dismissed = false
        engine.onLaunchApp = { launchedID = $0.id }
        engine.onDismissComplete = { dismissed = true }

        let metrics = VitaGridMetrics(viewportSize: viewport, settings: settings)
        let targetPos = metrics.geometry(forGlobalIndex: 5).position
        engine.triggerLaunch(appIndex: 5, startCenter: targetPos, settings: settings)

        #expect(launchedID == "com.test.app5")

        var sawSpin = false
        var sawWindUp = false
        var sawFlyOut = false
        var maxZoomBlur: Float = 0

        for _ in 0..<240 {
            if dismissed { break }
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
            if let phase = engine.launchState?.phase {
                switch phase {
                case .spinning: sawSpin = true
                case .windUp: sawWindUp = true
                case .flyOut: sawFlyOut = true
                default: break
                }
            }
            let states = engine.buildRenderStates(viewportSize: viewport, settings: settings)
            for s in states {
                maxZoomBlur = max(maxZoomBlur, s.zoomBlurAmount)
            }
        }

        #expect(sawSpin)
        #expect(sawWindUp)
        #expect(sawFlyOut)
        #expect(maxZoomBlur > 0.25)
        #expect(dismissed)
        #expect(engine.isHidden)
        #expect(engine.buildRenderStates(viewportSize: viewport, settings: settings).isEmpty)
    }

    @Test("LayoutStore merges saved order with newly installed apps cleanly")
    func layoutStorePersistence() {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("vitaboard-test-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let store = LayoutStore(fileURL: tmp)
        store.saveOrder(["b", "a"])
        let loaded = store.loadOrder()
        #expect(loaded == ["b", "a"])

        let discovered = [
            AppEntry(id: "a", name: "Alpha", bundlePath: "/Applications/Alpha.app"),
            AppEntry(id: "b", name: "Beta", bundlePath: "/Applications/Beta.app"),
            AppEntry(id: "c", name: "Gamma", bundlePath: "/Applications/Gamma.app")
        ]
        let merged = store.mergeOrder(discovered: discovered, savedOrder: loaded)
        #expect(merged.map(\.id) == ["b", "a", "c"])
    }

    @Test("Jelly squash-and-stretch, hover buoyancy, ripple rings, and gyro parallax respond smoothly")
    @MainActor
    func livelyVitaPhysicsResponses() {
        let engine = VitaPhysicsEngine()
        let apps = (0..<22).map { i in
            AppEntry(id: "com.vita.app\(i)", name: "App \(i)", bundlePath: "/Applications/App\(i).app")
        }
        engine.setApps(apps)

        let viewport = CGSize(width: 1920, height: 1080)
        let settings = VitaSettingsSnapshot()
        engine.snapToSteadyState(page: 0, viewportSize: viewport, settings: settings)

        let metrics = VitaGridMetrics(viewportSize: viewport, settings: settings)
        let targetSpot = metrics.geometry(forGlobalIndex: 10).position

        var heardHover = false
        engine.onSoundEvent = { effect in
            if effect == .hoverTick { heardHover = true }
        }

        // Hover triggers bouncy pop + virtual gyro drift + hover aura
        engine.handlePointerMoved(to: targetSpot, viewportSize: viewport, settings: settings)
        #expect(heardHover)

        // Pressing imparts a real jelly squash impulse
        _ = engine.handleMouseDown(at: targetSpot, viewportSize: viewport, settings: settings)
        engine.spawnRipple(at: targetSpot, startRadius: 20, endRadius: 180, duration: 0.5, intensity: 0.9)

        var sawSquashDeformation = false
        var sawHoverAura = false
        for _ in 0..<25 {
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
            let states = engine.buildRenderStates(viewportSize: viewport, settings: settings)
            if let s = states.first(where: { $0.appID == "com.vita.app10" }) {
                if abs(s.squashY - 1.0) > 0.015 { sawSquashDeformation = true }
                if s.hoverGlow > 0.4 { sawHoverAura = true }
            }
        }

        #expect(sawSquashDeformation)
        #expect(sawHoverAura)
        #expect(!engine.activeRipples().isEmpty)
    }

    @Test("3D angular pendulum rocks deeply on scroll, wobbles on hover, and zooms in from foreground on enter")
    @MainActor
    func deep3DPendulumRockAndZoomInEnter() {
        let engine = VitaPhysicsEngine()
        let apps = (0..<44).map { i in
            AppEntry(id: "com.vita.rock\(i)", name: "App \(i)", bundlePath: "/Applications/App\(i).app")
        }
        engine.setApps(apps)

        let viewport = CGSize(width: 1920, height: 1080)
        let settings = VitaSettingsSnapshot()

        // 1. Enter animation zooms IN from foreground camera space (scale > 2.0 -> ~1.0)
        engine.beginPresentation(viewportSize: viewport, settings: settings)
        engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
        let earlyStates = engine.buildRenderStates(viewportSize: viewport, settings: settings)
        let maxEarlyScale = earlyStates.map(\.scale).max() ?? 0
        #expect(maxEarlyScale > 1.8)

        // 2. Vertical page flip produces tasteful 3D X-axis tilt (~18-32°) AND gently oscillates past 0°
        engine.snapToSteadyState(page: 0, viewportSize: viewport, settings: settings)
        engine.stepPage(delta: 1, viewportSize: viewport, settings: settings)

        var maxPosRotX: Float = 0
        var minNegRotX: Float = 0
        for _ in 0..<120 {
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
            let states = engine.buildRenderStates(viewportSize: viewport, settings: settings)
            if let s = states.first(where: { $0.appID == "com.vita.rock25" }) {
                maxPosRotX = max(maxPosRotX, s.rotX)
                minNegRotX = min(minNegRotX, s.rotX)
            }
        }
        let peakScrollTilt = max(maxPosRotX, abs(minNegRotX))
        #expect(peakScrollTilt > 0.24 && peakScrollTilt < 0.72)
        #expect(maxPosRotX > 0.03 && minNegRotX < -0.03)

        // 3. Mouse hover entry produces refined, controlled 3D wobble tilt (~10-28°)
        engine.snapToSteadyState(page: 0, viewportSize: viewport, settings: settings)
        let metrics = VitaGridMetrics(viewportSize: viewport, settings: settings)
        let c = metrics.geometry(forGlobalIndex: 11).position
        let edge = CGPoint(x: c.x + metrics.bubbleRadius * 0.7, y: c.y - metrics.bubbleRadius * 0.4)
        engine.handlePointerMoved(to: CGPoint(x: edge.x - 80, y: edge.y + 30), viewportSize: viewport, settings: settings)
        engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
        engine.handlePointerMoved(to: edge, viewportSize: viewport, settings: settings)

        var peakHoverTilt: Float = 0
        for _ in 0..<45 {
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
            let states = engine.buildRenderStates(viewportSize: viewport, settings: settings)
            if let s = states.first(where: { $0.appID == "com.vita.rock11" }) {
                peakHoverTilt = max(peakHoverTilt, hypot(s.rotX, s.rotY))
            }
        }
        #expect(peakHoverTilt > 0.14 && peakHoverTilt < 0.55)
    }

    @Test("Bilingual localization covers Chinese and English and survives resetAll")
    @MainActor
    func bilingualLocalizationSupport() {
        let zh = L10n(.zhHans)
        let en = L10n(.en)

        #expect(zh.settingsWindowTitle == "VitaBoard 设置")
        #expect(en.settingsWindowTitle == "VitaBoard Settings")
        #expect(zh.spinsFormatted(2) == "2 圈")
        #expect(en.spinsFormatted(2) == "2 turns")
        #expect(en.spinsFormatted(1) == "1 turn")

        for tab in SettingsTab.allCases {
            #expect(!zh.tabTitle(tab).isEmpty)
            #expect(!en.tabTitle(tab).isEmpty)
            #expect(zh.tabTitle(tab) != en.tabTitle(tab))
        }

        for theme in WaveTheme.allCases {
            #expect(!zh.themeName(theme).isEmpty)
            #expect(!en.themeName(theme).isEmpty)
            #expect(zh.themeName(theme) != en.themeName(theme))
        }

        let settings = VitaSettings(loadFromDefaults: false)
        settings.data.language = .zhHans
        settings.data.openSpins = 5
        var languageCallbackValue: AppLanguage?
        settings.onLanguageChanged = { languageCallbackValue = $0 }

        settings.data.language = .en
        #expect(languageCallbackValue == .en)

        // Resetting visual settings should preserve user's chosen UI language
        settings.resetAll()
        #expect(settings.data.language == .en)
        #expect(settings.data.openSpins == 2)
    }

    @Test("Smooth radial zoom-out dismiss is monotonic, flushes cleanly, and is interruptible mid-flight")
    @MainActor
    func smoothDismissAndInterruptibleReversal() {
        let engine = VitaPhysicsEngine()
        let apps = (0..<22).map { i in
            AppEntry(id: "com.vita.dismiss\(i)", name: "App \(i)", bundlePath: "/Applications/App\(i).app")
        }
        engine.setApps(apps)

        let viewport = CGSize(width: 1920, height: 1080)
        let settings = VitaSettingsSnapshot()
        engine.snapToSteadyState(page: 0, viewportSize: viewport, settings: settings)

        let metrics = VitaGridMetrics(viewportSize: viewport, settings: settings)
        let cornerStart = metrics.geometry(forGlobalIndex: 0).position
        let screenCenter = CGPoint(x: viewport.width * 0.5, y: viewport.height * 0.5)
        let initialDist = hypot(cornerStart.x - screenCenter.x, cornerStart.y - screenCenter.y)

        var didComplete = false
        engine.onDismissComplete = { didComplete = true }

        engine.beginDismiss()
        var prevBgAlpha: Float = 1.0
        var sawRadialExpansion = false
        var sawLabelFadeAheadOfBubble = false

        for _ in 0..<60 {
            if didComplete { break }
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
            #expect(engine.backgroundAlpha <= prevBgAlpha + 0.0001)
            prevBgAlpha = engine.backgroundAlpha

            let states = engine.buildRenderStates(viewportSize: viewport, settings: settings)
            if let corner = states.first(where: { $0.appID == "com.vita.dismiss0" }) {
                let d = hypot(corner.screenCenter.x - screenCenter.x, corner.screenCenter.y - screenCenter.y)
                if d > initialDist * 1.18 && corner.scale > 1.15 {
                    sawRadialExpansion = true
                }
                if corner.alpha > 0.4 && corner.labelAlpha < corner.alpha * 0.5 {
                    sawLabelFadeAheadOfBubble = true
                }
            }
        }

        #expect(sawRadialExpansion)
        #expect(sawLabelFadeAheadOfBubble)
        #expect(didComplete)
        #expect(engine.isHidden)
        #expect(engine.backgroundAlpha == 0.0)
        // Crucial regression check: calling buildRenderStates right after the final step must
        // NEVER resurrect zoomed-out bubbles at alpha=1.0 over the transparent background!
        #expect(engine.buildRenderStates(viewportSize: viewport, settings: settings).isEmpty)

        // Verify mid-dismiss interruption reverses smoothly without snapping backgroundAlpha back to 0
        engine.snapToSteadyState(page: 0, viewportSize: viewport, settings: settings)
        engine.beginDismiss()
        for _ in 0..<10 {
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
        }
        let midAlpha = engine.backgroundAlpha
        #expect(midAlpha > 0.15 && midAlpha < 0.98)

        engine.beginPresentation(viewportSize: viewport, settings: settings)
        engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
        #expect(engine.isOpening)
        #expect(!engine.isDismissing)
        #expect(engine.backgroundAlpha >= midAlpha - 0.01)
    }

    @Test("App list cache roundtrips cleanly and entrance responds immediately on Frame 0")
    @MainActor
    func instantStartupCacheAndZeroDeadZoneEntrance() {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("vitaboard-cache-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let layoutURL = tmpDir.appendingPathComponent("layout.json")
        let store = LayoutStore(fileURL: layoutURL)
        #expect(store.loadCachedApps().isEmpty)

        let cached = [
            AppEntry(id: "com.apple.Safari", name: "Safari", bundlePath: "/Applications/Safari.app"),
            AppEntry(id: "com.apple.Finder", name: "Finder", bundlePath: "/System/Library/CoreServices/Finder.app")
        ]
        store.saveCachedApps(cached)
        #expect(store.loadCachedApps() == cached)

        // Frame 0 of beginPresentation must show immediate visual response (zero perceived dead-zone)
        let engine = VitaPhysicsEngine()
        engine.setApps(cached)
        let viewport = CGSize(width: 1920, height: 1080)
        let settings = VitaSettingsSnapshot()
        engine.beginPresentation(viewportSize: viewport, settings: settings)
        #expect(engine.backgroundAlpha >= 0.14)

        // Within ~100ms (6 frames at 60Hz), background should already exceed 65% opacity
        for _ in 0..<6 {
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
        }
        #expect(engine.backgroundAlpha > 0.65)
    }

    @Test("Developer mode hides parametric defaults, supports presets and resets cleanly")
    @MainActor
    func developerMenuAndMotionPresets() {
        let settings = VitaSettings(loadFromDefaults: false)
        // Developer menu is hidden by default for everyday users
        #expect(settings.data.developerModeEnabled == false)
        #expect(settings.activeMotionFeelPreset == .classic)

        // Applying Motion Feel presets updates physics cleanly
        settings.applyMotionFeelPreset(.calm)
        #expect(settings.activeMotionFeelPreset == .calm)
        #expect(settings.data.tiltAngleStrength < 0.5)

        settings.applyMotionFeelPreset(.lively)
        #expect(settings.activeMotionFeelPreset == .lively)
        #expect(settings.data.tiltAngleStrength > 0.9)

        // Tweaking raw parameters in Developer mode marks preset as custom
        settings.data.developerModeEnabled = true
        settings.data.waveTheme = .sakuraPink
        settings.data.language = .zhHans
        settings.data.tiltAngleStrength = 1.75
        settings.data.lensRefraction = 0.88
        #expect(settings.activeMotionFeelPreset == nil)

        // Resetting developer parameters restores factory physics/optics while preserving theme, language & dev mode
        settings.resetDeveloperParameters()
        #expect(settings.data.waveTheme == .sakuraPink)
        #expect(settings.data.language == .zhHans)
        #expect(settings.data.developerModeEnabled == true)
        #expect(settings.activeMotionFeelPreset == .classic)
        #expect(settings.data.lensRefraction == VitaSettingsSnapshot().lensRefraction)
    }

    @Test("Cold app launch spins continuously until app window is ready, then aligns seamlessly to 0 deg and flies out")
    @MainActor
    func continuousWaitSpinUntilAppReady() {
        let engine = VitaPhysicsEngine()
        let apps = (0..<22).map { i in
            AppEntry(id: "com.cold.app\(i)", name: "ColdApp \(i)", bundlePath: "/Applications/ColdApp\(i).app")
        }
        engine.setApps(apps)

        let viewport = CGSize(width: 1920, height: 1080)
        let settings = VitaSettingsSnapshot()
        engine.snapToSteadyState(page: 0, viewportSize: viewport, settings: settings)

        var focusedTarget = false
        var dismissed = false
        engine.onLaunchApp = { app in
            engine.beginWaitingForLaunchedApp(appID: app.id)
        }
        engine.onFocusLaunchedApp = { focusedTarget = true }
        engine.onDismissComplete = { dismissed = true }

        let metrics = VitaGridMetrics(viewportSize: viewport, settings: settings)
        engine.triggerLaunch(appIndex: 3, startCenter: metrics.geometry(forGlobalIndex: 3).position, settings: settings)

        var sawWaitingSpin = false
        var sawSettlingSpin = false
        var prevRotY: Float = -1.0

        // Simulate 1.4 seconds of cold app startup (bubble MUST stay in continuous waitingSpin!)
        for _ in 0..<84 {
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
            if case .waitingSpin = engine.launchState?.phase {
                sawWaitingSpin = true
            }
            if let s = engine.buildRenderStates(viewportSize: viewport, settings: settings).first(where: { $0.isLaunching }) {
                // Continuous monotonic rotation with zero jumps or backward snaps
                #expect(s.rotY >= prevRotY - 0.001)
                if prevRotY >= 0 {
                    #expect((s.rotY - prevRotY) < 0.65)
                }
                prevRotY = s.rotY
            }
        }

        #expect(sawWaitingSpin)
        #expect(!dismissed)
        #expect(engine.backgroundAlpha == 1.0)

        // Now target app window paints behind the wave -> mark ready!
        engine.markLaunchedAppReady(appID: "com.cold.app3")

        var settledAngleMod2Pi: Double?
        for _ in 0..<180 {
            if dismissed { break }
            engine.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: settings)
            if case .settlingSpin(_, _, _, let targetAngle) = engine.launchState?.phase {
                sawSettlingSpin = true
                settledAngleMod2Pi = targetAngle.truncatingRemainder(dividingBy: Double.pi * 2.0)
            }
        }

        #expect(sawSettlingSpin)
        #expect(abs(settledAngleMod2Pi ?? 1.0) < 0.0001)
        #expect(focusedTarget)
        #expect(dismissed)
        #expect(engine.isHidden)
    }

    @Test("SettingsWindow uses native full-size content chrome with integrated traffic lights and closes cleanly")
    @MainActor
    func settingsWindowChromeAndClose() {
        let settings = VitaSettings(loadFromDefaults: false)
        let ctrl = SettingsWindowController(
            settings: settings,
            onRescanApps: {},
            onSortAppsAZ: {},
            onResetAppOrder: {},
            onQuit: {}
        )
        let win = ctrl.underlyingWindow
        win.layoutIfNeeded()

        // Full-size content must match window size 1:1 (zero detached 28pt transparent gap above sidebar!)
        #expect(abs(win.frame.width - 676) < 1.0)
        #expect(abs(win.frame.height - 596) < 1.0)
        if let content = win.contentView {
            #expect(abs(content.frame.width - 676) < 1.0)
            #expect(abs(content.frame.height - 596) < 1.0)
        }
        #expect(win.isOpaque == true)
        #expect(win.styleMask.contains(.closable))
        #expect(win.level == .normal)

        // Verify real close button is enabled, sits inside the top-left of the sidebar, and closes the window!
        let closeBtn = win.standardWindowButton(.closeButton)
        #expect(closeBtn != nil)
        #expect(closeBtn?.isEnabled == true)
        if let closeBtn {
            let btnInWin = closeBtn.convert(closeBtn.bounds, to: nil)
            #expect(btnInWin.maxY <= win.frame.height + 1.0)
            #expect(btnInWin.minY >= win.frame.height - 32.0)
        }

        // Switching Launchpad float state adjusts window level cleanly
        ctrl.setFloatingAboveLaunchpad(true)
        #expect(win.level.rawValue > NSWindow.Level.normal.rawValue)
        ctrl.setFloatingAboveLaunchpad(false)
        #expect(win.level == .normal)

        // Closing via close() cleanly hides without releasing
        win.orderFront(nil)
        #expect(ctrl.isVisible == true)
        closeBtn?.performClick(nil)
        #expect(ctrl.isVisible == false)
    }

    @Test("Cancelling and re-invoking prewarmIcons never orphans Page 0 on white placeholder textures")
    @MainActor
    func cancelledPrewarmNeverSticksOnPlaceholder() async throws {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return }

        let cache = IconTextureCache(device: device, commandQueue: queue)
        let page0 = [
            AppEntry(id: "com.apple.Safari", name: "Safari", bundlePath: "/Applications/Safari.app"),
            AppEntry(id: "com.apple.calculator", name: "Calculator", bundlePath: "/System/Applications/Calculator.app"),
            AppEntry(id: "com.apple.Notes", name: "Notes", bundlePath: "/System/Applications/Notes.app")
        ]

        // Simulate cold-launch cache prewarm immediately cancelled by background rescan prewarm!
        cache.prewarmIcons(apps: page0, priorityCount: 22, autoBackdrop: true)
        cache.prewarmIcons(apps: page0, priorityCount: 22, autoBackdrop: true)

        // Wait up to 2s for async batch decode to complete; every icon must resolve to a real 256x256 texture
        var allResolved = false
        for _ in 0..<40 {
            try await Task.sleep(for: .milliseconds(50))
            let textures = page0.compactMap { cache.iconTexture(for: $0, autoBackdrop: true, synchronous: false) }
            if textures.count == page0.count && textures.allSatisfy({ $0.width == 256 && $0.height == 256 }) {
                allResolved = true
                break
            }
        }
        #expect(allResolved)
    }
}
