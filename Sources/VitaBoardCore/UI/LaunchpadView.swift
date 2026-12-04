import AppKit
import MetalKit

@MainActor
public final class LaunchpadView: MTKView {
    public let physics: VitaPhysicsEngine
    public let settings: VitaSettings
    public var onRequestDismiss: (() -> Void)?
    public var onRequestSettings: (() -> Void)?
    public var onRequestRescan: (() -> Void)?
    public var onRequestSortAZ: (() -> Void)?

    private var trackingAreaRef: NSTrackingArea?
    private var mouseDownPoint: CGPoint?
    private var lastBackgroundDragY: CGFloat?
    private var isBackgroundScrolling: Bool = false
    private var mouseDownHitInteractive: Bool = false

    public init(frame: CGRect, device: MTLDevice?, physics: VitaPhysicsEngine, settings: VitaSettings) {
        self.physics = physics
        self.settings = settings
        super.init(frame: frame, device: device)
        self.wantsLayer = true
        self.layer?.isOpaque = false
        self.layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override var acceptsFirstResponder: Bool { true }
    public override var isOpaque: Bool { false }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.activeAlways, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    private func topLeftPoint(from event: NSEvent) -> CGPoint {
        let pt = convert(event.locationInWindow, from: nil)
        return CGPoint(x: pt.x, y: bounds.height - pt.y)
    }

    // MARK: - Pointer & Drag Input

    public override func mouseMoved(with event: NSEvent) {
        let pt = topLeftPoint(from: event)
        physics.handlePointerMoved(to: pt, viewportSize: bounds.size, settings: settings.data)
    }

    public override func mouseDown(with event: NSEvent) {
        guard !physics.isDismissing && physics.launchState == nil else { return }
        let pt = topLeftPoint(from: event)
        mouseDownPoint = pt
        lastBackgroundDragY = pt.y
        isBackgroundScrolling = false
        mouseDownHitInteractive = physics.handleMouseDown(at: pt, viewportSize: bounds.size, settings: settings.data)
    }

    public override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownPoint else { return }
        let pt = topLeftPoint(from: event)
        if mouseDownHitInteractive {
            physics.handleMouseDragged(to: pt, startPoint: start, viewportSize: bounds.size, settings: settings.data)
        } else {
            // Touch-like PS Vita background drag-to-scroll!
            if !isBackgroundScrolling && abs(pt.y - start.y) > 7.0 {
                isBackgroundScrolling = true
            }
            if isBackgroundScrolling, let prevY = lastBackgroundDragY {
                let dy = Double(pt.y - prevY)
                physics.handleScroll(
                    deltaY: dy,
                    isTrackpadGesture: true,
                    gestureEnded: false,
                    viewportSize: bounds.size,
                    settings: settings.data
                )
            }
            lastBackgroundDragY = pt.y
        }
    }

    public override func mouseUp(with event: NSEvent) {
        let pt = topLeftPoint(from: event)
        let wasBgScrolling = isBackgroundScrolling
        defer {
            mouseDownPoint = nil
            lastBackgroundDragY = nil
            isBackgroundScrolling = false
            mouseDownHitInteractive = false
        }

        if mouseDownHitInteractive {
            physics.handleMouseUp(at: pt, viewportSize: bounds.size, settings: settings.data)
        } else if wasBgScrolling {
            physics.handleScroll(
                deltaY: 0,
                isTrackpadGesture: true,
                gestureEnded: true,
                viewportSize: bounds.size,
                settings: settings.data
            )
        } else if let start = mouseDownPoint, hypot(pt.x - start.x, pt.y - start.y) < 6.0 {
            physics.spawnRipple(at: pt, startRadius: 8, endRadius: 120, duration: 0.42, intensity: 0.62)
            onRequestDismiss?()
        }
    }

    public override func rightMouseDown(with event: NSEvent) {
        let t = settings.l10n
        let menu = NSMenu(title: "VitaBoard")

        let settingsItem = NSMenuItem(title: t.menuSettings, action: #selector(openSettingsMenuAction), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let langItem = NSMenuItem(title: t.menuLanguage, action: nil, keyEquivalent: "")
        let langSubmenu = NSMenu(title: t.menuLanguage)
        for option in AppLanguage.allCases {
            let item = NSMenuItem(
                title: option.displayName(in: t.lang),
                action: #selector(selectLanguageAction(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = option.rawValue
            item.state = (settings.data.language == option) ? .on : .off
            langSubmenu.addItem(item)
        }
        langItem.submenu = langSubmenu
        menu.addItem(langItem)

        menu.addItem(.separator())

        let rescanItem = NSMenuItem(title: t.menuRescanApps, action: #selector(rescanMenuAction), keyEquivalent: "r")
        rescanItem.target = self
        menu.addItem(rescanItem)

        let sortItem = NSMenuItem(title: t.menuSortAZ, action: #selector(sortAZMenuAction), keyEquivalent: "")
        sortItem.target = self
        menu.addItem(sortItem)

        menu.addItem(.separator())

        let dismissItem = NSMenuItem(title: t.menuCloseLaunchpad, action: #selector(dismissMenuAction), keyEquivalent: "")
        dismissItem.target = self
        menu.addItem(dismissItem)

        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func selectLanguageAction(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let lang = AppLanguage(rawValue: raw) {
            settings.data.language = lang
        }
    }

    @objc private func openSettingsMenuAction() { onRequestSettings?() }
    @objc private func rescanMenuAction() { onRequestRescan?() }
    @objc private func sortAZMenuAction() { onRequestSortAZ?() }
    @objc private func dismissMenuAction() { onRequestDismiss?() }

    // MARK: - Vertical Trackpad & Mouse Wheel Paging

    public override func scrollWheel(with event: NSEvent) {
        let isTrackpad = event.hasPreciseScrollingDeltas

        if isTrackpad {
            // Ignore OS momentum tail — our Vita spring physics handles authentic page snapping & inertia!
            if event.momentumPhase != [] {
                return
            }
            let ended = event.phase == .ended || event.phase == .cancelled
            physics.handleScroll(
                deltaY: Double(event.scrollingDeltaY),
                isTrackpadGesture: true,
                gestureEnded: ended,
                viewportSize: bounds.size,
                settings: settings.data
            )
        } else {
            physics.handleScroll(
                deltaY: Double(event.scrollingDeltaY),
                isTrackpadGesture: false,
                gestureEnded: true,
                viewportSize: bounds.size,
                settings: settings.data
            )
        }
    }

    // MARK: - Keyboard Navigation

    public override func keyDown(with event: NSEvent) {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        if mods == .command {
            if event.charactersIgnoringModifiers == "," {
                onRequestSettings?()
                return
            }
            if event.charactersIgnoringModifiers?.lowercased() == "r" {
                onRequestRescan?()
                return
            }
            if event.charactersIgnoringModifiers?.lowercased() == "q" {
                NSApp.terminate(nil)
                return
            }
        }

        switch event.keyCode {
        case 53: // Escape
            onRequestDismiss?()
        case 126, 116, 123: // Up, PageUp, Left
            physics.stepPage(delta: -1, viewportSize: bounds.size, settings: settings.data)
        case 125, 121, 124, 49: // Down, PageDown, Right, Space
            physics.stepPage(delta: 1, viewportSize: bounds.size, settings: settings.data)
        case 115: // Home
            physics.jumpToPage(0, viewportSize: bounds.size, settings: settings.data)
        default:
            super.keyDown(with: event)
        }
    }
}
