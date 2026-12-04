import AppKit
import Foundation

@MainActor
public final class VitaBoardAppDelegate: NSObject, NSApplicationDelegate {
    private let settings = VitaSettings()
    private let scanner = AppScanner()
    private let layoutStore = LayoutStore()
    private let launcher = AppLauncher()
    private let physics = VitaPhysicsEngine()
    private let hotkeys = GlobalHotkeyManager()
    private let soundEngine = VitaSoundEngine()

    private var statusItem: NSStatusItem?
    private var launchpadController: LaunchpadWindowController?
    private var settingsController: SettingsWindowController?
    private var rescanTask: Task<Void, Never>?

    public override init() {
        super.init()
    }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments

        // Check for automated README asset export mode (`--export-readme <dir>`)
        if let readmeIdx = args.firstIndex(of: "--export-readme"), args.indices.contains(readmeIdx + 1) {
            let outDir = URL(fileURLWithPath: args[readmeIdx + 1], isDirectory: true)
            reloadApplicationsSync(preserveOrder: false)
            if let renderer = VitaMetalRenderer(physics: physics, settings: settings) {
                ReadmeAssetExporter.exportAll(
                    to: outDir,
                    apps: physics.apps,
                    renderer: renderer,
                    physics: physics,
                    settings: settings
                )
            }
            NSApp.terminate(nil)
            return
        }

        // Check for automated offscreen GPU snapshot mode (`--snapshot <dir>`)
        if let snapIdx = args.firstIndex(of: "--snapshot"), args.indices.contains(snapIdx + 1) {
            let outDir = URL(fileURLWithPath: args[snapIdx + 1], isDirectory: true)
            runOffscreenSnapshots(to: outDir)
            NSApp.terminate(nil)
            return
        }

        // Run as a sleek accessory/menu-bar Launchpad agent without cluttering the Dock
        NSApp.setActivationPolicy(.accessory)

        // 1. Instant cold-start app load from JSON cache (< 1ms) — full disk rescan runs off main thread!
        let cachedApps = layoutStore.loadCachedApps()
        if !cachedApps.isEmpty {
            let saved = layoutStore.loadOrder()
            let merged = layoutStore.mergeOrder(discovered: cachedApps, savedOrder: saved)
            physics.setApps(merged)
        }

        physics.onOrderChanged = { [weak self] updatedApps in
            self?.layoutStore.saveOrder(updatedApps.map(\.id))
        }
        physics.onLaunchApp = { [weak self] app in
            guard let self else { return }
            self.physics.beginWaitingForLaunchedApp(appID: app.id)
            self.launcher.launch(app) { [weak self] in
                self?.physics.markLaunchedAppReady(appID: app.id)
            }
        }
        physics.onFocusLaunchedApp = { [weak self] in
            self?.launcher.activateLaunchedApp()
        }
        physics.onCancelLaunchWait = { [weak self] in
            self?.launcher.cancelPendingWait()
        }
        physics.onSoundEvent = { [weak self] effect in
            guard let self else { return }
            self.soundEngine.play(
                effect,
                enabled: self.settings.data.soundEffectsEnabled,
                volume: Float(self.settings.data.soundEffectsVolume)
            )
        }

        // 2. Warm up CoreAudio & synthesize PCM chimes asynchronously off main thread (0ms UI block!)
        soundEngine.warmUpAsync(enabled: settings.data.soundEffectsEnabled)

        guard let controller = LaunchpadWindowController(physics: physics, settings: settings) else {
            NSLog("VitaBoard: Failed to initialize Metal Launchpad controller.")
            NSApp.terminate(nil)
            return
        }
        self.launchpadController = controller

        // 3. Kick off parallel multi-core Page-0 icon & label texture pre-warming immediately!
        if !physics.apps.isEmpty {
            prewarmControllerTextures(controller)
        }

        // SettingsWindowController is lazily created only when user opens Settings (zero startup cost).
        controller.shouldRestorePreviousAppFocus = { [weak self] in
            self?.settingsController?.isVisible != true
        }
        controller.onPresentationChanged = { [weak self] presented in
            self?.settingsController?.setFloatingAboveLaunchpad(presented)
        }

        controller.launchpadView.onRequestSettings = { [weak self] in
            self?.ensureSettingsController().show(aboveLaunchpad: true)
        }
        controller.launchpadView.onRequestRescan = { [weak self] in
            self?.reloadApplicationsAsync(preserveOrder: true, priority: .userInitiated)
        }
        controller.launchpadView.onRequestSortAZ = { [weak self] in
            self?.sortApplicationsAZ()
        }

        settings.onLanguageChanged = { [weak self] _ in
            self?.refreshLocalizedChrome()
        }

        setupStatusItem()

        hotkeys.registerDefaultHotkeys { [weak self] in
            self?.launchpadController?.toggle()
        }

        // Present VitaBoard immediately on app launch so clicking VitaBoard.app opens the PS Vita Launchpad!
        if !args.contains("--background") {
            controller.present()
        }

        // 4. Refresh installed apps & update disk cache quietly off the main thread
        reloadApplicationsAsync(preserveOrder: true, priority: cachedApps.isEmpty ? .userInitiated : .utility)
    }

    public func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if launchpadController?.isPresented != true || physics.isDismissing {
            launchpadController?.present()
        }
        return true
    }

    public func applicationWillTerminate(_ notification: Notification) {
        rescanTask?.cancel()
        hotkeys.unregister()
    }

    private func ensureSettingsController() -> SettingsWindowController {
        if let existing = settingsController {
            return existing
        }
        let ctrl = SettingsWindowController(
            settings: settings,
            onRescanApps: { [weak self] in self?.reloadApplicationsAsync(preserveOrder: true, priority: .userInitiated) },
            onSortAppsAZ: { [weak self] in self?.sortApplicationsAZ() },
            onResetAppOrder: { [weak self] in self?.reloadApplicationsAsync(preserveOrder: false, priority: .userInitiated) },
            onQuit: { NSApp.terminate(nil) }
        )
        self.settingsController = ctrl
        return ctrl
    }

    private func prewarmControllerTextures(_ controller: LaunchpadWindowController) {
        let viewport = controller.launchpadView.bounds.size
        let scale = controller.window.backingScaleFactor
        controller.renderer.prewarmVisiblePage(apps: physics.apps, viewportPoints: viewport, backingScale: scale)
    }

    private func reloadApplicationsSync(preserveOrder: Bool) {
        let discovered = scanner.scanApplications()
        layoutStore.saveCachedApps(discovered)
        applyDiscoveredApps(discovered, preserveOrder: preserveOrder)
    }

    private func reloadApplicationsAsync(preserveOrder: Bool, priority: TaskPriority) {
        rescanTask?.cancel()
        let scanner = self.scanner
        let store = self.layoutStore
        rescanTask = Task { [weak self] in
            let discovered = await Task.detached(priority: priority) {
                let apps = scanner.scanApplications()
                store.saveCachedApps(apps)
                return apps
            }.value
            guard !Task.isCancelled, let self else { return }
            self.applyDiscoveredApps(discovered, preserveOrder: preserveOrder)
        }
    }

    private func applyDiscoveredApps(_ discovered: [AppEntry], preserveOrder: Bool) {
        let wasEmpty = physics.apps.isEmpty
        let nextApps: [AppEntry]
        if preserveOrder {
            let saved = layoutStore.loadOrder()
            nextApps = layoutStore.mergeOrder(discovered: discovered, savedOrder: saved)
        } else {
            layoutStore.saveOrder(discovered.map(\.id))
            nextApps = discovered
        }

        if nextApps != physics.apps {
            physics.setApps(nextApps)
            if let controller = launchpadController {
                prewarmControllerTextures(controller)
                if wasEmpty && controller.isPresented && !physics.isDismissing {
                    physics.beginPresentation(viewportSize: controller.launchpadView.bounds.size, settings: settings.data)
                }
            }
        }
    }

    private func sortApplicationsAZ() {
        let sorted = physics.apps.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        physics.setApps(sorted)
        layoutStore.saveOrder(sorted.map(\.id))
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let symbol = NSImage(systemSymbolName: "circle.hexagongrid.fill", accessibilityDescription: "VitaBoard")
            symbol?.isTemplate = true
            button.image = symbol
        }
        self.statusItem = item
        rebuildStatusMenu()
    }

    private func refreshLocalizedChrome() {
        settingsController?.refreshLocalizedTitle()
        rebuildStatusMenu()
    }

    private func rebuildStatusMenu() {
        guard let item = statusItem else { return }
        let t = settings.l10n
        item.button?.toolTip = t.statusTooltip

        let menu = NSMenu(title: "VitaBoard")

        let toggleItem = NSMenuItem(title: t.menuShowVitaBoard, action: #selector(menuToggleLaunchpad), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let shortcutHint = NSMenuItem(title: t.menuShortcutHint, action: nil, keyEquivalent: "")
        shortcutHint.isEnabled = false
        menu.addItem(shortcutHint)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: t.menuSettings, action: #selector(menuOpenSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let langItem = NSMenuItem(title: t.menuLanguage, action: nil, keyEquivalent: "")
        let langSubmenu = NSMenu(title: t.menuLanguage)
        for option in AppLanguage.allCases {
            let optItem = NSMenuItem(
                title: option.displayName(in: t.lang),
                action: #selector(menuSelectLanguage(_:)),
                keyEquivalent: ""
            )
            optItem.target = self
            optItem.representedObject = option.rawValue
            optItem.state = (settings.data.language == option) ? .on : .off
            langSubmenu.addItem(optItem)
        }
        langItem.submenu = langSubmenu
        menu.addItem(langItem)

        let rescanItem = NSMenuItem(title: t.menuRescanApps, action: #selector(menuRescan), keyEquivalent: "")
        rescanItem.target = self
        menu.addItem(rescanItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: t.menuQuit, action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
    }

    @objc private func menuSelectLanguage(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let lang = AppLanguage(rawValue: raw) {
            settings.data.language = lang
        }
    }

    @objc private func menuToggleLaunchpad() {
        launchpadController?.toggle()
    }

    @objc private func menuOpenSettings() {
        let launchpadVisible = (launchpadController?.isPresented == true) && !physics.isDismissing
        ensureSettingsController().show(aboveLaunchpad: launchpadVisible)
    }

    @objc private func menuRescan() {
        reloadApplicationsAsync(preserveOrder: true, priority: .userInitiated)
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    // MARK: - Offscreen Visual QA Snapshot Suite

    private func runOffscreenSnapshots(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        reloadApplicationsSync(preserveOrder: false)

        guard let renderer = VitaMetalRenderer(physics: physics, settings: settings) else {
            fputs("ERROR: Failed to initialize Metal renderer\n", stderr)
            return
        }

        let viewport = CGSize(width: 1920, height: 1080)

        // 1. Classic Vita Blue grid
        var blueSnap = VitaSettingsSnapshot()
        blueSnap.waveTheme = .classicBlue
        physics.snapToSteadyState(page: 0, viewportSize: viewport, settings: blueSnap)
        let ok1 = renderer.renderOffscreenSnapshot(
            to: dir.appendingPathComponent("01_vita_blue_grid.png"),
            viewportPoints: viewport,
            backingScale: 1.0,
            settings: blueSnap
        )

        // 2. Emerald Green grid
        var greenSnap = VitaSettingsSnapshot()
        greenSnap.waveTheme = .emeraldGreen
        physics.snapToSteadyState(page: 1, viewportSize: viewport, settings: greenSnap)
        let ok2 = renderer.renderOffscreenSnapshot(
            to: dir.appendingPathComponent("02_vita_green_grid.png"),
            viewportPoints: viewport,
            backingScale: 1.0,
            settings: greenSnap
        )

        // 3. Mid-3D Coin-Flip Spin (showing front dome + 3D extruded glass rim + frosted back!)
        let sampleIdx = physics.apps.firstIndex(where: { $0.name == "ChatGPT" })
            ?? physics.apps.firstIndex(where: { $0.name == "App Store" })
            ?? min(3, max(0, physics.apps.count - 1))
        physics.forceLaunchPreview(
            appIndex: sampleIdx,
            phase: .spinning(elapsed: 0.42, duration: 1.0),
            bgAlpha: 1.0,
            viewportSize: viewport,
            settings: greenSnap
        )
        let ok3 = renderer.renderOffscreenSnapshot(
            to: dir.appendingPathComponent("03_coin_spin_3d.png"),
            viewportPoints: viewport,
            backingScale: 1.0,
            settings: greenSnap
        )

        // 4. Mid-Fly-Out Zoom Burst with Radial Motion Blur Echoes!
        physics.forceLaunchPreview(
            appIndex: sampleIdx,
            phase: .flyOut(elapsed: 0.24, duration: 0.40),
            bgAlpha: 0.92,
            viewportSize: viewport,
            settings: blueSnap
        )
        let ok4 = renderer.renderOffscreenSnapshot(
            to: dir.appendingPathComponent("04_flyout_motion_blur.png"),
            viewportPoints: viewport,
            backingScale: 1.0,
            settings: blueSnap
        )

        // 5. Mid-scroll 3D ~40° pendulum tilt across all 22 bubbles
        physics.snapToSteadyState(page: 0, viewportSize: viewport, settings: blueSnap)
        physics.stepPage(delta: 1, viewportSize: viewport, settings: blueSnap)
        for _ in 0..<8 {
            physics.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: blueSnap)
        }
        let ok5 = renderer.renderOffscreenSnapshot(
            to: dir.appendingPathComponent("05_scroll_3d_rock_tilt.png"),
            viewportPoints: viewport,
            backingScale: 1.0,
            settings: blueSnap
        )

        // 6. True 3D Zoom-In Entrance from foreground camera space
        physics.beginPresentation(viewportSize: viewport, settings: blueSnap)
        for _ in 0..<11 {
            physics.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: blueSnap)
        }
        let ok6 = renderer.renderOffscreenSnapshot(
            to: dir.appendingPathComponent("06_enter_zoom_in.png"),
            viewportPoints: viewport,
            backingScale: 1.0,
            settings: blueSnap
        )

        // 7. Mouse hover impact wobble & balance-board 3D tilt (noticeable tilt + exposed crystal glass rim!)
        physics.snapToSteadyState(page: 0, viewportSize: viewport, settings: blueSnap)
        let metrics = VitaGridMetrics(viewportSize: viewport, settings: blueSnap)
        let bubbleCenter = metrics.geometry(forGlobalIndex: 11).position
        let edgePt = CGPoint(x: bubbleCenter.x + metrics.bubbleRadius * 0.72, y: bubbleCenter.y - metrics.bubbleRadius * 0.45)
        physics.handlePointerMoved(to: CGPoint(x: edgePt.x - 90, y: edgePt.y + 40), viewportSize: viewport, settings: blueSnap)
        physics.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: blueSnap)
        physics.handlePointerMoved(to: edgePt, viewportSize: viewport, settings: blueSnap)
        for _ in 0..<6 {
            physics.step(dt: 1.0 / 60.0, viewportSize: viewport, settings: blueSnap)
        }
        let ok7 = renderer.renderOffscreenSnapshot(
            to: dir.appendingPathComponent("07_hover_3d_wobble.png"),
            viewportPoints: viewport,
            backingScale: 1.0,
            settings: blueSnap
        )

        print("SNAPSHOT_RESULTS blue=\(ok1) green=\(ok2) spin=\(ok3) flyout=\(ok4) scrollTilt=\(ok5) enterZoom=\(ok6) hoverWobble=\(ok7) apps=\(physics.apps.count)")
    }
}
