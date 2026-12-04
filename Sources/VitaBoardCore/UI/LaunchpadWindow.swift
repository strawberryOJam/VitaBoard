import AppKit
import MetalKit

@MainActor
public final class LaunchpadWindow: NSWindow {
    public override var canBecomeKey: Bool { true }
    public override var canBecomeMain: Bool { true }
}

@MainActor
public final class LaunchpadWindowController {
    public let window: LaunchpadWindow
    public let launchpadView: LaunchpadView
    public let renderer: VitaMetalRenderer
    public let physics: VitaPhysicsEngine
    public let settings: VitaSettings

    public private(set) var isPresented: Bool = false
    public var shouldRestorePreviousAppFocus: (() -> Bool)?

    private var previousFrontmostApp: NSRunningApplication?

    public init?(physics: VitaPhysicsEngine, settings: VitaSettings) {
        guard let renderer = VitaMetalRenderer(physics: physics, settings: settings) else {
            return nil
        }

        self.physics = physics
        self.settings = settings
        self.renderer = renderer

        let initialFrame = NSScreen.main?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        self.launchpadView = LaunchpadView(
            frame: CGRect(origin: .zero, size: initialFrame.size),
            device: renderer.device,
            physics: physics,
            settings: settings
        )
        renderer.configure(view: launchpadView)

        self.window = LaunchpadWindow(
            contentRect: initialFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = launchpadView
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.acceptsMouseMovedEvents = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.screenSaverWindow)) - 2)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.isReleasedWhenClosed = false

        launchpadView.onRequestDismiss = { [weak self] in
            self?.dismiss()
        }

        physics.onDismissComplete = { [weak self] in
            self?.finishHide()
        }
    }

    /// Fully interruptible toggle: pressing shortcut mid-dismiss smoothly reverses back open!
    public func toggle() {
        if isPresented && !physics.isDismissing {
            dismiss()
        } else {
            present()
        }
    }

    public func present() {
        let wasHidden = !isPresented
        if wasHidden {
            if let front = NSWorkspace.shared.frontmostApplication,
               front.bundleIdentifier != Bundle.main.bundleIdentifier {
                previousFrontmostApp = front
            }
            let targetScreen = screenContainingMouse() ?? NSScreen.main ?? NSScreen.screens.first
            if let screen = targetScreen {
                window.setFrame(screen.frame, display: false)
                launchpadView.frame = CGRect(origin: .zero, size: screen.frame.size)
            }
            renderer.resetClock()
        }

        isPresented = true
        launchpadView.isPaused = false
        physics.beginPresentation(viewportSize: launchpadView.bounds.size, settings: settings.data)

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(launchpadView)
    }

    public func dismiss() {
        guard isPresented else { return }
        physics.beginDismiss()
    }

    private func finishHide() {
        isPresented = false
        launchpadView.isPaused = true
        window.orderOut(nil)

        // When dismissing without launching a new app, smoothly hand focus back to the user's previous app
        if !physics.dismissedViaLaunch && (shouldRestorePreviousAppFocus?() ?? true) {
            previousFrontmostApp?.activate()
        }
        previousFrontmostApp = nil
    }

    private func screenContainingMouse() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
    }
}
