import CoreGraphics
import Foundation
import simd

public struct RipplePulse: Sendable {
    public let center: CGPoint
    public let startRadius: CGFloat
    public let endRadius: CGFloat
    public let progress: Float     // 0...1
    public let intensity: Float
}

public struct BubbleRenderState: Sendable {
    public let appID: String
    public let globalIndex: Int
    public let page: Int
    public let screenCenter: CGPoint
    public let radius: CGFloat
    public let scale: Float
    public let squashX: Float
    public let squashY: Float
    public let hoverGlow: Float
    public let alpha: Float
    public let labelAlpha: Float
    public let rotX: Float
    public let rotY: Float
    public let rotZ: Float
    public let shadowBoost: Float
    public let zoomBlurAmount: Float
    public let isDragging: Bool
    public let isLaunching: Bool
}

public enum LaunchAnimationPhase: Equatable, Sendable {
    case idle
    case spinning(elapsed: Double, duration: Double)
    case waitingSpin(elapsed: Double, angle: Double, angularVelocity: Double, nextPulseAt: Double)
    case settlingSpin(elapsed: Double, duration: Double, startAngle: Double, targetAngle: Double)
    case windUp(elapsed: Double, duration: Double)
    case flyOut(elapsed: Double, duration: Double)
    case fadingOutBackground(elapsed: Double, duration: Double)
    case finished
}

public struct LaunchAnimationState: Sendable {
    public let appIndex: Int
    public let appID: String
    public let startCenter: CGPoint
    public var phase: LaunchAnimationPhase
    public var isTargetAppReady: Bool
    public var usesReadinessSync: Bool
    public var spinAngle: Double
    public var spinAngularVel: Double
    public var bgFadeElapsed: Double
    public var bgFadeStarted: Bool
    public var playedFlyOutSound: Bool
}

@MainActor
public final class VitaPhysicsEngine {
    public struct BubbleBody {
        public let appID: String
        public var pos: SIMD2<Double>
        public var vel: SIMD2<Double>
        public var prevVel: SIMD2<Double>
        public var scale: Double
        public var scaleVel: Double
        public var squash: Double        // >0 = vertical stretch, <0 = horizontal squish
        public var squashVel: Double
        public var hoverGlow: Double     // Smooth 0...1 luminous highlight aura

        // True 3D underdamped pendulum angular springs (enables deep 40°+ tilt & multi-cycle rocking!)
        public var rotX: Double
        public var rotXVel: Double
        public var rotY: Double
        public var rotYVel: Double
        public var rotZ: Double
        public var rotZVel: Double

        public var enterAlpha: Double    // Staggered fade-in during 3D zoom-in from behind camera
        public var dismissStartPos: SIMD2<Double>
        public var dismissStartScale: Double
        public var dismissStartRotX: Double
        public var dismissStartRotY: Double
        public var dismissAlpha: Double
        public var dismissShadowAlpha: Double
        public var dismissLabelAlpha: Double
        public var phaseOffset: Double
        public var inertiaWeight: Double
        public var initialized: Bool
    }

    private struct ActiveRipple {
        var center: CGPoint
        var startRadius: CGFloat
        var endRadius: CGFloat
        var elapsed: Double
        var duration: Double
        var intensity: Float
    }

    public private(set) var apps: [AppEntry] = []
    public private(set) var currentPage: Int = 0
    public private(set) var scrollOffset: Double = 0.0       // In continuous page units (0 ... pageCount-1)
    public private(set) var scrollVelocity: Double = 0.0     // Pages per second
    public private(set) var isActivelyScrolling: Bool = false

    public private(set) var elapsedTime: Double = 0.0
    public private(set) var backgroundAlpha: Float = 0.0
    public private(set) var uiChromeAlpha: Float = 1.0       // Page dots alpha

    /// Smoothly filtered pointer coordinates in [-1, 1] acting as virtual PS Vita gyroscope
    public private(set) var gyroOffset: SIMD2<Float> = .zero
    private var gyroSmooth: SIMD2<Double> = .zero

    // Entrance & dismissal state
    public private(set) var isHidden: Bool = true
    public private(set) var isOpening: Bool = false
    public private(set) var isDismissing: Bool = false
    private var openElapsed: Double = 0.0
    private var openStartBgAlpha: Double = 0.0
    private var dismissElapsed: Double = 0.0
    private var dismissStartBgAlpha: Double = 1.0
    private var pendingDismissFinishFrames: Int = 0
    public private(set) var dismissedViaLaunch: Bool = false

    // Hover, Pointer Velocity & Drag state
    public private(set) var pointerLocation: CGPoint? = nil
    private var lastPointerLocation: CGPoint? = nil
    private var lastPointerTime: Double = 0.0
    private var pointerVelocity: SIMD2<Double> = .zero
    public private(set) var hoveredAppID: String? = nil
    public private(set) var pressedAppID: String? = nil
    public private(set) var draggingAppID: String? = nil
    private var dragGrabOffset: CGPoint = .zero
    private var dragCurrentPointer: CGPoint = .zero
    private var edgeFlipCooldown: Double = 0.0

    // Launch animation state
    public private(set) var launchState: LaunchAnimationState? = nil

    // Per-bubble spring states & active luminous tap ripples
    private var bodies: [String: BubbleBody] = [:]
    private var ripples: [ActiveRipple] = []

    // Callbacks
    public var onOrderChanged: (([AppEntry]) -> Void)?
    public var onLaunchApp: ((AppEntry) -> Void)?
    public var onFocusLaunchedApp: (() -> Void)?
    public var onCancelLaunchWait: (() -> Void)?
    public var onDismissComplete: (() -> Void)?
    public var onSoundEvent: ((VitaSoundEngine.Effect) -> Void)?

    public init() {}

    public func setApps(_ newApps: [AppEntry]) {
        self.apps = newApps
        var nextBodies: [String: BubbleBody] = [:]
        for (idx, app) in newApps.enumerated() {
            if let existing = bodies[app.id] {
                nextBodies[app.id] = existing
            } else {
                let golden = (Double(idx) * 0.61803398875).truncatingRemainder(dividingBy: 1.0)
                let hash = Double((idx * 2654435761) & 0xFFFF) / 65535.0
                nextBodies[app.id] = BubbleBody(
                    appID: app.id,
                    pos: .zero,
                    vel: .zero,
                    prevVel: .zero,
                    scale: 1.0,
                    scaleVel: 0.0,
                    squash: 0.0,
                    squashVel: 0.0,
                    hoverGlow: 0.0,
                    rotX: 0.0,
                    rotXVel: 0.0,
                    rotY: 0.0,
                    rotYVel: 0.0,
                    rotZ: 0.0,
                    rotZVel: 0.0,
                    enterAlpha: 1.0,
                    dismissStartPos: .zero,
                    dismissStartScale: 1.0,
                    dismissStartRotX: 0.0,
                    dismissStartRotY: 0.0,
                    dismissAlpha: 1.0,
                    dismissShadowAlpha: 1.0,
                    dismissLabelAlpha: 1.0,
                    phaseOffset: golden * Double.pi * 2.0,
                    inertiaWeight: 0.72 + hash * 0.56,
                    initialized: false
                )
            }
        }
        bodies = nextBodies
    }

    /// PS Vita LiveArea 3D Zoom-In Entrance (interruptible if called mid-dismiss!):
    /// Bubbles start huge in foreground camera space (`~2.55x`, expanded radially outward) and rush
    /// inward into the 4-5-4-5-4 grid with spring overshoot + lively 3D landing rock!
    public func beginPresentation(viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        let wasInterruptingDismiss = isDismissing
        let preserveBg = wasInterruptingDismiss || isOpening
        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let pages = metrics.pageCount(for: apps.count)
        currentPage = min(max(0, currentPage), max(0, pages - 1))
        if !wasInterruptingDismiss {
            scrollOffset = Double(currentPage)
            scrollVelocity = 0.0
        }
        isActivelyScrolling = false
        launchState = nil
        draggingAppID = nil
        pressedAppID = nil
        hoveredAppID = nil
        isHidden = false
        isDismissing = false
        dismissedViaLaunch = false
        pendingDismissFinishFrames = 0
        dismissElapsed = 0.0
        isOpening = true
        openElapsed = 0.0
        openStartBgAlpha = preserveBg ? max(0.14, Double(backgroundAlpha)) : 0.14
        if !preserveBg {
            backgroundAlpha = 0.14
            uiChromeAlpha = 0.14
            ripples.removeAll()
        }

        let center = SIMD2<Double>(Double(metrics.centerX), Double(metrics.centerY))
        for (idx, app) in apps.enumerated() {
            let geom = metrics.geometry(forGlobalIndex: idx)
            let pageDelta = Double(geom.page) - scrollOffset
            let target = SIMD2<Double>(
                Double(geom.position.x),
                Double(geom.position.y) + pageDelta * Double(metrics.pageHeight)
            )
            let fromCenter = target - center
            let radialDir = simd_length(fromCenter) > 1.0 ? simd_normalize(fromCenter) : SIMD2<Double>(0, 1)

            if var body = bodies[app.id] {
                if wasInterruptingDismiss && body.initialized {
                    // Seamlessly reverse back into grid from live positions & alphas!
                    body.enterAlpha = max(0.18, body.dismissAlpha)
                    body.dismissAlpha = 1.0
                    body.dismissShadowAlpha = 1.0
                    body.dismissLabelAlpha = 1.0
                } else {
                    let startPos = center + fromCenter * 2.05
                    body.pos = startPos
                    body.vel = .zero
                    body.prevVel = .zero
                    body.scale = 2.25
                    body.scaleVel = -2.8
                    body.squash = 0.0
                    body.squashVel = 0.0
                    body.hoverGlow = 0.0
                    body.rotX = -radialDir.y * 0.16
                    body.rotXVel = radialDir.y * 0.9
                    body.rotY = radialDir.x * 0.16
                    body.rotYVel = -radialDir.x * 0.9
                    body.rotZ = 0.0
                    body.rotZVel = 0.0
                    body.enterAlpha = 0.12
                    body.dismissAlpha = 1.0
                    body.dismissShadowAlpha = 1.0
                    body.dismissLabelAlpha = 1.0
                    body.initialized = true
                }
                bodies[app.id] = body
            }
        }

        onSoundEvent?(.openBoard)
    }

    /// Snap directly into steady-state (used for deterministic offscreen verification renders).
    public func snapToSteadyState(page: Int, viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let pages = metrics.pageCount(for: apps.count)
        currentPage = min(max(0, page), max(0, pages - 1))
        scrollOffset = Double(currentPage)
        scrollVelocity = 0.0
        isHidden = false
        isOpening = false
        isDismissing = false
        pendingDismissFinishFrames = 0
        launchState = nil
        backgroundAlpha = 1.0
        uiChromeAlpha = 1.0
        ripples.removeAll()
        gyroSmooth = .zero
        gyroOffset = .zero

        for (idx, app) in apps.enumerated() {
            let geom = metrics.geometry(forGlobalIndex: idx)
            let pageDelta = Double(geom.page) - scrollOffset
            let target = SIMD2<Double>(
                Double(geom.position.x),
                Double(geom.position.y) + pageDelta * Double(metrics.pageHeight)
            )
            if var body = bodies[app.id] {
                body.pos = target
                body.vel = .zero
                body.prevVel = .zero
                body.scale = 1.0
                body.scaleVel = 0.0
                body.squash = 0.0
                body.squashVel = 0.0
                body.hoverGlow = 0.0
                body.rotX = 0.0
                body.rotXVel = 0.0
                body.rotY = 0.0
                body.rotYVel = 0.0
                body.rotZ = 0.0
                body.rotZVel = 0.0
                body.enterAlpha = 1.0
                body.dismissAlpha = 1.0
                body.dismissShadowAlpha = 1.0
                body.dismissLabelAlpha = 1.0
                body.initialized = true
                bodies[app.id] = body
            }
        }
    }

    /// Silky mirror-choreography exit: snapshots live bubble transforms so dismissing from steady-state,
    /// mid-scroll, or mid-open glides radially outward toward the foreground camera with zero jump!
    /// Also allows cancelling via Esc if a cold-booting app is still in `.waitingSpin`.
    public func beginDismiss() {
        guard !isDismissing else { return }
        if let launch = launchState {
            if case .waitingSpin = launch.phase {
                launchState = nil
                onCancelLaunchWait?()
            } else {
                return
            }
        }
        isOpening = false
        isDismissing = true
        dismissedViaLaunch = false
        pendingDismissFinishFrames = 0
        dismissElapsed = 0.0
        dismissStartBgAlpha = Double(max(0.05, backgroundAlpha))
        draggingAppID = nil
        pressedAppID = nil
        hoveredAppID = nil

        for app in apps {
            if var body = bodies[app.id] {
                body.dismissStartPos = body.pos
                body.dismissStartScale = max(0.35, body.scale)
                body.dismissStartRotX = body.rotX
                body.dismissStartRotY = body.rotY
                body.dismissAlpha = max(0.01, body.enterAlpha)
                body.dismissShadowAlpha = 1.0
                body.dismissLabelAlpha = 1.0
                bodies[app.id] = body
            }
        }

        onSoundEvent?(.dismissBoard)
    }

    public func spawnRipple(at center: CGPoint, startRadius: CGFloat, endRadius: CGFloat, duration: Double = 0.62, intensity: Float = 0.85) {
        ripples.append(ActiveRipple(
            center: center,
            startRadius: startRadius,
            endRadius: endRadius,
            elapsed: 0.0,
            duration: duration,
            intensity: intensity
        ))
        if ripples.count > 6 {
            ripples.removeFirst()
        }
    }

    public func activeRipples() -> [RipplePulse] {
        ripples.map { r in
            let p = Float(clamp(r.elapsed / max(0.001, r.duration), 0.0, 1.0))
            return RipplePulse(
                center: r.center,
                startRadius: r.startRadius,
                endRadius: r.endRadius,
                progress: p,
                intensity: r.intensity
            )
        }
    }

    // MARK: - Scrolling & Paging Input

    public func jumpToPage(_ page: Int, viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        guard launchState == nil else { return }
        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let maxPage = max(0, metrics.pageCount(for: apps.count) - 1)
        let clamped = min(max(0, page), maxPage)
        let delta = clamped - currentPage
        if delta != 0 {
            currentPage = clamped
            let dir = Double(delta > 0 ? 1 : -1)
            scrollVelocity += dir * 1.95
            // Crisp PS Vita 3D X-axis rocking kick across bubbles on page flip (refined ~22-28° peak)
            injectScrollTiltKick(direction: dir, magnitude: 1.5 * settings.tiltAngleStrength)
            onSoundEvent?(.pageTurn)
        }
        isActivelyScrolling = false
    }

    public func stepPage(delta: Int, viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        jumpToPage(currentPage + delta, viewportSize: viewportSize, settings: settings)
    }

    public func handleScroll(
        deltaY: Double,
        isTrackpadGesture: Bool,
        gestureEnded: Bool,
        viewportSize: CGSize,
        settings: VitaSettingsSnapshot
    ) {
        guard launchState == nil && !isDismissing else { return }
        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let maxPage = Double(max(0, metrics.pageCount(for: apps.count) - 1))

        if isTrackpadGesture {
            if gestureEnded {
                isActivelyScrolling = false
                let projected = scrollOffset + scrollVelocity * 0.17
                let clamped = Int(min(max(0.0, projected.rounded()), maxPage))
                if clamped != currentPage {
                    currentPage = clamped
                    onSoundEvent?(.pageTurn)
                }
            } else {
                isActivelyScrolling = true
                var pageDelta = -deltaY / max(Double(viewportSize.height) * 0.68, 240.0)
                if (scrollOffset < 0 && pageDelta < 0) || (scrollOffset > maxPage && pageDelta > 0) {
                    pageDelta *= 0.25
                }
                scrollOffset += pageDelta
                scrollVelocity = scrollVelocity * 0.50 + (pageDelta * 60.0) * 0.50
            }
        } else {
            if abs(deltaY) > 0.2 {
                let dir = deltaY > 0 ? -1 : 1
                let next = min(max(0, currentPage + dir), Int(maxPage))
                if next != currentPage {
                    currentPage = next
                    scrollVelocity = Double(dir) * 2.4
                    injectScrollTiltKick(direction: Double(dir), magnitude: 2.5 * settings.tiltAngleStrength)
                    onSoundEvent?(.pageTurn)
                } else {
                    // Gentle rubber-band bounce nudge + rocking wobble at boundary
                    scrollVelocity = Double(dir) * 1.1
                    injectScrollTiltKick(direction: Double(dir), magnitude: 1.5 * settings.tiltAngleStrength)
                }
                isActivelyScrolling = false
            }
        }
    }

    private func injectScrollTiltKick(direction: Double, magnitude: Double) {
        // Sign matches motionTiltX / scrollDirectTiltX:
        // direction > 0 (scrolling down -> bubbles move upward, vel.y < 0) kicks negative rotX!
        for app in apps {
            if var body = bodies[app.id] {
                body.rotXVel += -direction * magnitude * (0.92 + 0.16 * body.inertiaWeight)
                body.squashVel += 1.4
                bodies[app.id] = body
            }
        }
    }

    // MARK: - Pointer, Hover 3D Wobble, Drag & Click Input

    public func handlePointerMoved(to point: CGPoint, viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        // Measure instantaneous cursor velocity for realistic finger-flick 3D hover rocking!
        let now = elapsedTime
        if let prev = lastPointerLocation {
            let dt = max(1.0 / 120.0, min(0.08, now - lastPointerTime))
            let vx = Double(point.x - prev.x) / dt
            let vy = Double(point.y - prev.y) / dt
            pointerVelocity = pointerVelocity * 0.45 + SIMD2<Double>(vx, vy) * 0.55
        }
        lastPointerLocation = point
        lastPointerTime = now
        pointerLocation = point

        guard launchState == nil && draggingAppID == nil else { return }

        let hit = hitTestBubble(at: point, viewportSize: viewportSize, settings: settings)
        let newHover = hit?.appID
        let hoverWobble = settings.hoverWobbleStrength

        if newHover != hoveredAppID {
            // Gentle tail rock when cursor leaves previous bubble
            if let oldID = hoveredAppID, hoverWobble > 0.01, var oldBody = bodies[oldID] {
                oldBody.rotYVel += clamp(pointerVelocity.x * 0.0016, -2.4, 2.4) * hoverWobble
                oldBody.rotXVel += clamp(-pointerVelocity.y * 0.0016, -2.4, 2.4) * hoverWobble
                bodies[oldID] = oldBody
            }

            hoveredAppID = newHover

            if let id = newHover, let hitCenter = hit?.center, var body = bodies[id] {
                // Refined PS Vita hover impact wobble: crisp, tactile 3D rock without wild thrashing
                let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
                let relX = clamp(Double(point.x - hitCenter.x) / max(1.0, Double(metrics.bubbleRadius)), -1.0, 1.0)
                let relY = clamp(Double(point.y - hitCenter.y) / max(1.0, Double(metrics.bubbleRadius)), -1.0, 1.0)

                let swipeTorqueY = clamp(pointerVelocity.x * 0.0024, -3.6, 3.6)
                let swipeTorqueX = clamp(-pointerVelocity.y * 0.0024, -3.6, 3.6)
                let edgeTorqueY = relX * 3.4
                let edgeTorqueX = -relY * 3.4

                let baseRock = (abs(swipeTorqueX) + abs(swipeTorqueY) < 1.4) ? 1.8 : 0.0
                body.rotYVel += (edgeTorqueY + swipeTorqueY + (relX >= 0 ? baseRock : -baseRock)) * hoverWobble
                body.rotXVel += (edgeTorqueX + swipeTorqueX + (relY >= 0 ? -baseRock * 0.72 : baseRock * 0.72)) * hoverWobble
                body.rotZVel += clamp((relX * -relY) * 0.85, -0.85, 0.85) * hoverWobble

                body.scaleVel += 1.15 * settings.hoverMagneticStrength
                body.squashVel += 1.25 * settings.jellySquashStrength
                bodies[id] = body
                onSoundEvent?(.hoverTick)
            }
        } else if let id = newHover, hoverWobble > 0.01, var body = bodies[id] {
            // Subtle micro-rock while gliding cursor across a hovered bubble
            let speed = simd_length(pointerVelocity)
            if speed > 36.0 {
                body.rotYVel += clamp(pointerVelocity.x * 0.00065, -1.6, 1.6) * hoverWobble
                body.rotXVel += clamp(-pointerVelocity.y * 0.00065, -1.6, 1.6) * hoverWobble
                bodies[id] = body
            }
        }
    }

    public func handleMouseDown(at point: CGPoint, viewportSize: CGSize, settings: VitaSettingsSnapshot) -> Bool {
        guard launchState == nil && !isDismissing else { return false }
        pointerLocation = point

        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let totalPages = metrics.pageCount(for: apps.count)

        if let dotPage = metrics.hitTestDot(at: point, totalPages: totalPages) {
            let dotPos = metrics.dotCenter(pageIndex: dotPage, totalPages: totalPages)
            spawnRipple(at: dotPos, startRadius: 4, endRadius: 46, duration: 0.45, intensity: 0.72)
            jumpToPage(dotPage, viewportSize: viewportSize, settings: settings)
            return true
        }

        if let hit = hitTestBubble(at: point, viewportSize: viewportSize, settings: settings) {
            pressedAppID = hit.appID
            dragGrabOffset = CGPoint(x: hit.center.x - point.x, y: hit.center.y - point.y)
            dragCurrentPointer = point

            // Pressing down on an edge tilts & squishes the glass coin under your finger!
            if var body = bodies[hit.appID] {
                let relX = clamp(Double(point.x - hit.center.x) / max(1.0, Double(metrics.bubbleRadius)), -1.0, 1.0)
                let relY = clamp(Double(point.y - hit.center.y) / max(1.0, Double(metrics.bubbleRadius)), -1.0, 1.0)
                body.rotYVel += relX * 6.0 * settings.hoverWobbleStrength
                body.rotXVel -= relY * 6.0 * settings.hoverWobbleStrength
                body.squashVel -= 4.2 * settings.jellySquashStrength
                body.scaleVel -= 1.8
                bodies[hit.appID] = body
            }
            return true
        }

        return false
    }

    public func handleMouseDragged(to point: CGPoint, startPoint: CGPoint, viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        guard launchState == nil && !isDismissing else { return }
        pointerLocation = point
        dragCurrentPointer = point

        if draggingAppID == nil, let pressed = pressedAppID {
            let dist = hypot(point.x - startPoint.x, point.y - startPoint.y)
            if dist > 6.5 {
                draggingAppID = pressed
                edgeFlipCooldown = 0.0
                if var body = bodies[pressed] {
                    body.squashVel += 3.6 * settings.jellySquashStrength
                    body.scaleVel += 2.6
                    bodies[pressed] = body
                }
                onSoundEvent?(.bubblePick)
            }
        }

        guard let dragID = draggingAppID else { return }
        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let totalPages = metrics.pageCount(for: apps.count)

        if edgeFlipCooldown <= 0 {
            if point.y < viewportSize.height * 0.075 && currentPage > 0 {
                currentPage -= 1
                edgeFlipCooldown = 0.62
                injectScrollTiltKick(direction: -1.0, magnitude: 5.0 * settings.tiltAngleStrength)
                onSoundEvent?(.pageTurn)
            } else if point.y > viewportSize.height * 0.925 && currentPage < totalPages - 1 {
                currentPage += 1
                edgeFlipCooldown = 0.62
                injectScrollTiltKick(direction: 1.0, magnitude: 5.0 * settings.tiltAngleStrength)
                onSoundEvent?(.pageTurn)
            }
        }

        let draggedCenter = CGPoint(x: point.x + dragGrabOffset.x, y: point.y + dragGrabOffset.y)
        guard let targetIdx = metrics.nearestIndex(to: draggedCenter, onPage: currentPage, totalItems: apps.count),
              let currentIdx = apps.firstIndex(where: { $0.id == dragID }),
              targetIdx != currentIdx else {
            return
        }

        let moved = apps.remove(at: currentIdx)
        apps.insert(moved, at: targetIdx)
        onOrderChanged?(apps)
    }

    public func handleMouseUp(at point: CGPoint, viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        pointerLocation = point
        let wasDraggingID = draggingAppID
        defer {
            pressedAppID = nil
            draggingAppID = nil
        }

        guard launchState == nil && !isDismissing else { return }

        if let droppedID = wasDraggingID {
            if var body = bodies[droppedID] {
                body.squashVel -= 4.8 * settings.jellySquashStrength
                body.scaleVel -= 1.4
                // Release imparts a crisp 3D wobble settle into the slot!
                body.rotYVel += clamp(body.vel.x * 0.004, -5.5, 5.5) * settings.tiltAngleStrength
                body.rotXVel += clamp(-body.vel.y * 0.004, -5.5, 5.5) * settings.tiltAngleStrength
                bodies[droppedID] = body
                let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
                spawnRipple(
                    at: CGPoint(x: body.pos.x, y: body.pos.y),
                    startRadius: metrics.bubbleRadius * 0.8,
                    endRadius: metrics.bubbleRadius * 2.1,
                    duration: 0.48,
                    intensity: 0.52
                )
            }
            onSoundEvent?(.bubbleDrop)
            return
        }

        if let pressed = pressedAppID,
           let hit = hitTestBubble(at: point, viewportSize: viewportSize, settings: settings),
           hit.appID == pressed,
           let appIdx = apps.firstIndex(where: { $0.id == pressed }) {
            let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
            triggerLaunch(appIndex: appIdx, startCenter: hit.center, bubbleRadius: metrics.bubbleRadius, settings: settings)
        }
    }

    public func triggerLaunch(
        appIndex: Int,
        startCenter: CGPoint,
        bubbleRadius: CGFloat = 60,
        settings: VitaSettingsSnapshot
    ) {
        guard apps.indices.contains(appIndex) else { return }
        let app = apps[appIndex]
        let speed = max(0.20, settings.openSpeed)
        let spins = max(0, settings.openSpins)
        let spinDuration = (0.36 + 0.25 * Double(max(1, spins))) / speed
        let initialSpinVel = (Double(max(1, spins)) * Double.pi * 2.0 / max(0.12, spinDuration)) * 1.45

        launchState = LaunchAnimationState(
            appIndex: appIndex,
            appID: app.id,
            startCenter: startCenter,
            phase: .spinning(elapsed: 0.0, duration: spinDuration),
            isTargetAppReady: true,
            usesReadinessSync: false,
            spinAngle: 0.0,
            spinAngularVel: initialSpinVel,
            bgFadeElapsed: 0.0,
            bgFadeStarted: false,
            playedFlyOutSound: false
        )

        spawnRipple(
            at: startCenter,
            startRadius: bubbleRadius * 0.72,
            endRadius: bubbleRadius * 4.4,
            duration: 0.65 / min(1.5, speed),
            intensity: 0.92
        )

        onSoundEvent?(.bubbleLaunch)
        onLaunchApp?(app)
    }

    /// Tells the launch state machine to keep spinning seamlessly at screen center until
    /// `markLaunchedAppReady(appID:)` is called (used for real macOS cold-launching apps).
    public func beginWaitingForLaunchedApp(appID: String) {
        guard var launch = launchState, launch.appID == appID else { return }
        launch.isTargetAppReady = false
        launch.usesReadinessSync = true
        // Use a brisk arc-to-center duration (~0.45s at default speed) so already-running apps
        // transition smoothly into the velocity-matched final turn with zero total latency penalty.
        if case .spinning(let elapsed, let duration) = launch.phase {
            launch.phase = .spinning(elapsed: elapsed, duration: min(duration, max(0.34, duration * 0.72)))
        }
        launchState = launch
    }

    /// Signals that the launched application's window is now painted behind the silk wave,
    /// triggering a C1-smooth revolution alignment into wind-up and fly-out.
    public func markLaunchedAppReady(appID: String) {
        guard var launch = launchState, launch.appID == appID else { return }
        launch.isTargetAppReady = true
        launchState = launch
    }

    public func forceLaunchPreview(
        appIndex: Int,
        phase: LaunchAnimationPhase,
        bgAlpha: Float,
        viewportSize: CGSize,
        settings: VitaSettingsSnapshot
    ) {
        snapToSteadyState(page: 0, viewportSize: viewportSize, settings: settings)
        guard apps.indices.contains(appIndex) else { return }
        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let geom = metrics.geometry(forGlobalIndex: appIndex)
        launchState = LaunchAnimationState(
            appIndex: appIndex,
            appID: apps[appIndex].id,
            startCenter: geom.position,
            phase: phase,
            isTargetAppReady: true,
            usesReadinessSync: false,
            spinAngle: 0.0,
            spinAngularVel: 0.0,
            bgFadeElapsed: 0,
            bgFadeStarted: bgAlpha < 1.0,
            playedFlyOutSound: true
        )
        backgroundAlpha = bgAlpha
        uiChromeAlpha = 0.0
    }

    public func hitTestBubble(at point: CGPoint, viewportSize: CGSize, settings: VitaSettingsSnapshot) -> (appID: String, center: CGPoint)? {
        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let hitRadius = metrics.bubbleRadius * 1.14

        for (idx, app) in apps.enumerated() {
            let geom = metrics.geometry(forGlobalIndex: idx)
            guard abs(Double(geom.page) - scrollOffset) <= 1.2 else { continue }
            let center: CGPoint
            if let body = bodies[app.id], body.initialized {
                center = CGPoint(x: body.pos.x, y: body.pos.y)
            } else {
                let pageDelta = Double(geom.page) - scrollOffset
                center = CGPoint(x: geom.position.x, y: geom.position.y + CGFloat(pageDelta) * metrics.pageHeight)
            }
            let dx = point.x - center.x
            let dy = point.y - center.y
            if dx * dx + dy * dy <= hitRadius * hitRadius {
                return (app.id, center)
            }
        }
        return nil
    }

    // MARK: - Frame Simulation Step (120Hz Linear + 3D Angular Pendulum Springs)

    public func step(dt rawDT: Double, viewportSize: CGSize, settings: VitaSettingsSnapshot) {
        let dt = min(max(rawDT, 1.0 / 240.0), 1.0 / 24.0)
        elapsedTime += dt
        if edgeFlipCooldown > 0 { edgeFlipCooldown -= dt }

        // Decay instantaneous pointer velocity cleanly when mouse pauses
        pointerVelocity *= pow(0.001, dt)

        // Advance luminous ripple rings
        for i in ripples.indices.reversed() {
            ripples[i].elapsed += dt
            if ripples[i].elapsed >= ripples[i].duration {
                ripples.remove(at: i)
            }
        }

        // Smooth virtual gyroscope from cursor position
        let targetGyro: SIMD2<Double>
        if let ptr = pointerLocation, viewportSize.width > 1, viewportSize.height > 1 {
            let nx = clamp((Double(ptr.x) / Double(viewportSize.width)) * 2.0 - 1.0, -1.0, 1.0)
            let ny = clamp((Double(ptr.y) / Double(viewportSize.height)) * 2.0 - 1.0, -1.0, 1.0)
            targetGyro = SIMD2<Double>(nx, ny)
        } else {
            targetGyro = .zero
        }
        gyroSmooth += (targetGyro - gyroSmooth) * min(1.0, dt * 6.5)
        gyroOffset = SIMD2<Float>(Float(gyroSmooth.x), Float(gyroSmooth.y))

        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let maxPage = Double(max(0, metrics.pageCount(for: apps.count) - 1))

        // 0. If waiting for the single final pure-transparent GPU frame to present before hiding window
        if pendingDismissFinishFrames > 0 {
            pendingDismissFinishFrames -= 1
            backgroundAlpha = 0.0
            uiChromeAlpha = 0.0
            if pendingDismissFinishFrames == 0 {
                isHidden = true
                isDismissing = false
                isOpening = false
                launchState = nil
                onDismissComplete?()
            }
            return
        }

        if isHidden {
            backgroundAlpha = 0.0
            uiChromeAlpha = 0.0
            return
        }

        // 1. Page scroll spring
        if !isActivelyScrolling && launchState == nil && !isDismissing {
            let targetPage = min(max(0.0, Double(currentPage)), maxPage)
            let k = settings.pageSnapStiffness
            let c = 2.0 * sqrt(k) * 0.80
            let disp = scrollOffset - targetPage
            let acc = -k * disp - c * scrollVelocity
            scrollVelocity += acc * dt
            scrollOffset += scrollVelocity * dt

            if abs(disp) < 0.0004 && abs(scrollVelocity) < 0.0018 {
                scrollOffset = targetPage
                scrollVelocity = 0.0
            }
        }

        // 2. Entrance (instant-response ease-out) / dismissal (C² smootherstep for zero visual fade corners)
        let dismissDuration = max(0.32, settings.backgroundFadeDuration * 0.86)
        if isOpening {
            openElapsed += dt * settings.enterSpeed
            let fadeInDur = max(0.14, settings.backgroundFadeDuration * 0.45)
            let t = min(1.0, openElapsed / fadeInDur)
            let easeOut = 1.0 - pow(1.0 - t, 2.35)
            let blended = openStartBgAlpha + (1.0 - openStartBgAlpha) * easeOut
            backgroundAlpha = Float(blended)
            uiChromeAlpha = backgroundAlpha
            if openElapsed >= 0.95 {
                isOpening = false
                backgroundAlpha = 1.0
                uiChromeAlpha = 1.0
            }
        } else if isDismissing {
            dismissElapsed += dt
            let t = clamp(dismissElapsed / dismissDuration, 0.0, 1.0)
            // Background starts fading gently after brief 4% beat and reaches exact 0.0 smoothly at 1.0
            let bgProgress = clamp((t - 0.04) / 0.96, 0.0, 1.0)
            backgroundAlpha = Float(dismissStartBgAlpha * (1.0 - smootherstep(0.0, 1.0, bgProgress)))
            // Left-edge page dots fade gracefully ahead of background
            uiChromeAlpha = Float(dismissStartBgAlpha * (1.0 - smootherstep(0.0, 0.55, t)))
            if t >= 1.0 {
                backgroundAlpha = 0.0
                uiChromeAlpha = 0.0
                // Present 1 clean transparent frame to flush CAMetalLayer before ordering window out!
                pendingDismissFinishFrames = 1
                return
            }
        }

        // 3. Advance 4-phase (+ seamless wait-until-app-ready) app launch state machine
        if var launch = launchState {
            let speed = max(0.20, settings.openSpeed)
            let bgFadeDur = max(0.14, settings.backgroundFadeDuration)
            let twoPi = Double.pi * 2.0
            let cruiseAngularVel = twoPi * (1.45 * min(1.35, max(0.75, speed * 0.85)))

            switch launch.phase {
            case .idle:
                break
            case .spinning(let elapsed, let duration):
                let next = elapsed + dt
                let safeDur = max(0.001, duration)
                let spins = Double(max(0, settings.openSpins))

                if launch.usesReadinessSync {
                    // Always integrate angular velocity continuously (zero angle jump regardless of
                    // exact millisecond when target app reports ready!).
                    launch.spinAngularVel += (cruiseAngularVel - launch.spinAngularVel) * min(1.0, dt * 4.2)
                    launch.spinAngle += launch.spinAngularVel * dt
                } else {
                    let p = clamp(next / safeDur, 0.0, 1.0)
                    let prevP = clamp(elapsed / safeDur, 0.0, 1.0)
                    let prevAngle = spins * twoPi * (1.0 - pow(1.0 - prevP, 2.15))
                    let nextAngle = spins * twoPi * (1.0 - pow(1.0 - p, 2.15))
                    launch.spinAngle = nextAngle
                    launch.spinAngularVel = (nextAngle - prevAngle) / max(1.0 / 240.0, dt)
                }

                if next >= duration {
                    if !launch.usesReadinessSync {
                        if settings.windUpBeforeFlyOut > 0.01 {
                            launch.phase = .windUp(elapsed: 0.0, duration: 0.25 / speed)
                        } else {
                            launch.phase = .flyOut(elapsed: 0.0, duration: 0.40 / speed)
                            onFocusLaunchedApp?()
                            if !launch.playedFlyOutSound {
                                launch.playedFlyOutSound = true
                                onSoundEvent?(.flyOutWhoosh)
                            }
                        }
                    } else if launch.isTargetAppReady {
                        // Already-ready app: smoothly decelerate through final revolution to exact 0° front face
                        let minTotalAngle = max(spins * twoPi, launch.spinAngle + twoPi * 0.36)
                        let targetAngle = ceil(minTotalAngle / twoPi) * twoPi
                        let deltaAngle = max(twoPi * 0.28, targetAngle - launch.spinAngle)
                        let settleDur = clamp((2.0 * deltaAngle) / max(3.5, launch.spinAngularVel), 0.22, 0.44)
                        launch.phase = .settlingSpin(
                            elapsed: 0.0,
                            duration: settleDur,
                            startAngle: launch.spinAngle,
                            targetAngle: targetAngle
                        )
                    } else {
                        // Target app still booting: seamlessly hold continuous spin at screen center!
                        launch.phase = .waitingSpin(
                            elapsed: 0.0,
                            angle: launch.spinAngle,
                            angularVelocity: max(cruiseAngularVel * 0.75, launch.spinAngularVel),
                            nextPulseAt: 0.95
                        )
                    }
                } else {
                    launch.phase = .spinning(elapsed: next, duration: duration)
                }

            case .waitingSpin(let elapsed, let angle, let angularVelocity, let nextPulseAt):
                let nextElapsed = elapsed + dt
                let smoothVel = angularVelocity + (cruiseAngularVel - angularVelocity) * min(1.0, dt * 3.5)
                let nextAngle = angle + smoothVel * dt
                launch.spinAngle = nextAngle
                launch.spinAngularVel = smoothVel

                var updatedPulseAt = nextPulseAt
                if nextElapsed >= nextPulseAt {
                    updatedPulseAt = nextElapsed + 1.05
                    spawnRipple(
                        at: CGPoint(x: viewportSize.width * 0.5, y: viewportSize.height * 0.5),
                        startRadius: metrics.bubbleRadius * 0.95,
                        endRadius: metrics.bubbleRadius * 3.1,
                        duration: 0.85,
                        intensity: 0.48
                    )
                }

                // Finish spinning as soon as target app window is ready (or safety cap 6.5s reached)
                if launch.isTargetAppReady || nextElapsed >= 6.5 {
                    let targetAngle = ceil((nextAngle + twoPi * 0.36) / twoPi) * twoPi
                    let deltaAngle = max(twoPi * 0.25, targetAngle - nextAngle)
                    // Velocity-matched quadratic ease-out duration: v0 = 2 * deltaAngle / dur
                    let settleDur = clamp((2.0 * deltaAngle) / max(3.5, smoothVel), 0.22, 0.44)
                    launch.phase = .settlingSpin(
                        elapsed: 0.0,
                        duration: settleDur,
                        startAngle: nextAngle,
                        targetAngle: targetAngle
                    )
                } else {
                    launch.phase = .waitingSpin(
                        elapsed: nextElapsed,
                        angle: nextAngle,
                        angularVelocity: smoothVel,
                        nextPulseAt: updatedPulseAt
                    )
                }

            case .settlingSpin(let elapsed, let duration, let startAngle, let targetAngle):
                let next = elapsed + dt
                let p = clamp(next / max(0.001, duration), 0.0, 1.0)
                let ease = 1.0 - (1.0 - p) * (1.0 - p)
                launch.spinAngle = startAngle + (targetAngle - startAngle) * ease
                if next >= duration {
                    launch.spinAngle = targetAngle
                    if settings.windUpBeforeFlyOut > 0.01 {
                        launch.phase = .windUp(elapsed: 0.0, duration: 0.25 / speed)
                    } else {
                        launch.phase = .flyOut(elapsed: 0.0, duration: 0.40 / speed)
                        onFocusLaunchedApp?()
                        if !launch.playedFlyOutSound {
                            launch.playedFlyOutSound = true
                            onSoundEvent?(.flyOutWhoosh)
                        }
                    }
                } else {
                    launch.phase = .settlingSpin(
                        elapsed: next,
                        duration: duration,
                        startAngle: startAngle,
                        targetAngle: targetAngle
                    )
                }

            case .windUp(let elapsed, let duration):
                let next = elapsed + dt
                if next >= duration {
                    launch.phase = .flyOut(elapsed: 0.0, duration: 0.40 / speed)
                    onFocusLaunchedApp?()
                    if !launch.playedFlyOutSound {
                        launch.playedFlyOutSound = true
                        onSoundEvent?(.flyOutWhoosh)
                    }
                } else {
                    launch.phase = .windUp(elapsed: next, duration: duration)
                }
            case .flyOut(let elapsed, let duration):
                let next = elapsed + dt
                let progress = min(1.0, next / max(0.001, duration))
                if progress >= settings.flyOutFadeStart * 0.52 {
                    launch.bgFadeStarted = true
                }
                if next >= duration {
                    launch.bgFadeStarted = true
                    launch.phase = .fadingOutBackground(elapsed: 0.0, duration: bgFadeDur)
                } else {
                    launch.phase = .flyOut(elapsed: next, duration: duration)
                }
            case .fadingOutBackground:
                launch.bgFadeStarted = true
            case .finished:
                break
            }

            if launch.bgFadeStarted {
                launch.bgFadeElapsed += dt
                let bgT = min(1.0, launch.bgFadeElapsed / bgFadeDur)
                backgroundAlpha = Float(1.0 - smootherstep(0.0, 1.0, bgT))
            }
            uiChromeAlpha = max(0.0, uiChromeAlpha - Float(dt * 6.5 * speed))

            let isBubbleDone: Bool
            switch launch.phase {
            case .fadingOutBackground, .finished:
                isBubbleDone = true
            default:
                isBubbleDone = false
            }

            if isBubbleDone && backgroundAlpha <= 0.001 {
                backgroundAlpha = 0.0
                uiChromeAlpha = 0.0
                dismissedViaLaunch = true
                launch.phase = .finished
                launchState = launch
                // Present 1 clean transparent frame before hiding window!
                pendingDismissFinishFrames = 1
                return
            } else {
                launchState = launch
            }
        }

        // 4. Per-bubble Linear + TRUE 3D Angular Pendulum Spring Integration!
        let enterK = settings.enterSpringStiffness
        let enterDamp = settings.enterOvershootDamping
        let followK = settings.bubbleFollowStiffness
        let followDamp = settings.bubbleFollowDamping

        let inertiaStrength = settings.scrollInertiaStrength
        let tiltStrength = settings.tiltAngleStrength
        let wobbleDampRatio = clamp(settings.wobbleDamping, 0.10, 0.90)
        let hoverWobble = settings.hoverWobbleStrength
        let ambientAmp = settings.ambientFloatAmount * 3.8
        let hoverStrength = settings.hoverMagneticStrength
        let jellyStrength = settings.jellySquashStrength
        let ripplePushStrength = settings.neighborRipplePush
        let cascadeStrength = settings.rowCascadeLag
        let gyroStrength = settings.gyroParallaxStrength

        // Angular pendulum spring constants:
        // Low damping (default 0.24) lets every glass disc visibly rock 2-3 cycles after every scroll, drag, or hover!
        let angK: Double = 148.0
        let angC: Double = 2.0 * sqrt(angK) * wobbleDampRatio

        let activeSourcePos: SIMD2<Double>?
        let activeSourceID: String?
        if let dragID = draggingAppID, let dragBody = bodies[dragID] {
            activeSourcePos = dragBody.pos
            activeSourceID = dragID
        } else if let hovID = hoveredAppID, let hovBody = bodies[hovID] {
            activeSourcePos = hovBody.pos
            activeSourceID = hovID
        } else {
            activeSourcePos = nil
            activeSourceID = nil
        }

        let numRows = max(1, metrics.pattern.rowCounts.count)
        let centerPt = SIMD2<Double>(Double(metrics.centerX), Double(metrics.centerY))

        for (idx, app) in apps.enumerated() {
            let geom = metrics.geometry(forGlobalIndex: idx)
            let pageDelta = Double(geom.page) - scrollOffset
            let pagePitch = Double(metrics.pageHeight) * 1.02

            let gyroShift = SIMD2<Double>(
                -gyroSmooth.x * 10.0 * gyroStrength,
                -gyroSmooth.y * 7.5 * gyroStrength
            )
            let baseTarget = SIMD2<Double>(
                Double(geom.position.x),
                Double(geom.position.y) + pageDelta * pagePitch
            ) + gyroShift

            guard var body = bodies[app.id] else { continue }

            if !body.initialized {
                body.pos = baseTarget
                body.vel = .zero
                body.prevVel = .zero
                body.scale = 1.0
                body.scaleVel = 0.0
                body.squash = 0.0
                body.squashVel = 0.0
                body.hoverGlow = 0.0
                body.enterAlpha = 1.0
                body.initialized = true
            }

            if isDismissing {
                // Silky mirror of PS Vita 3D Zoom-In Entrance:
                // Outer ring leads slightly, bubbles glide radially outward toward the foreground camera
                // with gentle outward 3D tilt, while labels & shadows dissolve cleanly ahead of the orbs!
                let fromCenter = body.dismissStartPos - centerPt
                let maxDist = max(1.0, hypot(Double(viewportSize.width) * 0.48, Double(viewportSize.height) * 0.48))
                let radialNorm = clamp(simd_length(fromCenter) / maxDist, 0.0, 1.0)
                let radialDir = simd_length(fromCenter) > 1.0 ? simd_normalize(fromCenter) : SIMD2<Double>(0, -1)

                // Outer ring starts moving 0.00s, center follows within 0.055s
                let stagger = (1.0 - radialNorm) * 0.055
                let localDur = max(0.16, dismissDuration - stagger)
                let p = clamp((dismissElapsed - stagger) / localDur, 0.0, 1.0)

                // Smooth accelerating zoom-out curve (zero sudden pop at start, silky glide out)
                let zoomEase = pow(p, 1.95)
                body.pos = centerPt + fromCenter * (1.0 + 1.18 * zoomEase)
                body.scale = body.dismissStartScale * (1.0 + 1.08 * zoomEase)
                body.vel = .zero
                body.scaleVel = 0.0

                // Subtle outward 3D perspective sweep matching entrance geometry
                let tiltEase = smootherstep(0.0, 0.85, p)
                body.rotX = body.dismissStartRotX + (-radialDir.y * 0.22 - body.dismissStartRotX) * tiltEase
                body.rotY = body.dismissStartRotY + (radialDir.x * 0.22 - body.dismissStartRotY) * tiltEase
                body.rotZ *= max(0.0, 1.0 - dt * 10.0)
                body.rotXVel = 0
                body.rotYVel = 0
                body.rotZVel = 0
                body.squash *= max(0.0, 1.0 - dt * 12.0)
                body.squashVel = 0
                body.hoverGlow *= max(0.0, 1.0 - dt * 14.0)

                // Staggered C² opacity envelopes: labels -> shadows -> bubbles
                body.dismissLabelAlpha = 1.0 - smootherstep(0.0, 0.34, p)
                body.dismissShadowAlpha = 1.0 - smootherstep(0.0, 0.44, p)
                body.dismissAlpha = (1.0 - smootherstep(0.06, 0.88, p)) * body.enterAlpha
                bodies[app.id] = body
                continue
            }

            if app.id == draggingAppID {
                let dragTarget = SIMD2<Double>(
                    Double(dragCurrentPointer.x + dragGrabOffset.x),
                    Double(dragCurrentPointer.y + dragGrabOffset.y)
                )
                let k = 620.0
                let c = 2.0 * sqrt(k) * 0.76
                let acc = (dragTarget - body.pos) * k - body.vel * c
                body.vel += acc * dt
                body.pos += body.vel * dt

                // Held/dragged bubble lifts prominently (`1.18x`)
                let sAcc = (1.18 - body.scale) * 340.0 - body.scaleVel * 23.0
                body.scaleVel += sAcc * dt
                body.scale += body.scaleVel * dt

                // Refined 3D glass coin pendulum swing up to ~38° while dragging
                let linAcc = (body.vel - body.prevVel) / dt
                body.prevVel = body.vel
                let dragTargetRotY = clamp((body.vel.x * 0.00052 + linAcc.x * 0.000024) * tiltStrength, -0.66, 0.66)
                let dragTargetRotX = clamp((-body.vel.y * 0.00052 - linAcc.y * 0.000024) * tiltStrength, -0.66, 0.66)
                let dragTargetRotZ = clamp(body.vel.x * 0.00010 * tiltStrength, -0.14, 0.14)

                let dragAngK = 175.0
                let dragAngC = 2.0 * sqrt(dragAngK) * max(0.32, wobbleDampRatio * 1.1)
                body.rotXVel += ((dragTargetRotX - body.rotX) * dragAngK - body.rotXVel * dragAngC) * dt
                body.rotX = clamp(body.rotX + body.rotXVel * dt, -0.74, 0.74)
                body.rotYVel += ((dragTargetRotY - body.rotY) * dragAngK - body.rotYVel * dragAngC) * dt
                body.rotY = clamp(body.rotY + body.rotYVel * dt, -0.74, 0.74)
                body.rotZVel += ((dragTargetRotZ - body.rotZ) * 160.0 - body.rotZVel * 12.0) * dt
                body.rotZ = clamp(body.rotZ + body.rotZVel * dt, -0.18, 0.18)

                let dragStretchTarget = clamp((abs(body.vel.y) - abs(body.vel.x)) * 0.00014 * jellyStrength, -0.14, 0.14)
                let qAcc = (dragStretchTarget - body.squash) * 340.0 - body.squashVel * 13.5
                body.squashVel += qAcc * dt
                body.squash += body.squashVel * dt
                body.hoverGlow += (1.0 - body.hoverGlow) * min(1.0, dt * 14.0)
                body.enterAlpha = 1.0
            } else {
                // 1. Multi-harmonic organic Lissajous buoyancy + subtle alive breathing
                let tPhase = elapsedTime + body.phaseOffset
                let floatX = (sin(tPhase * 1.18) * 0.68 + sin(tPhase * 0.63 + 1.4) * 0.32) * ambientAmp
                let floatY = (cos(tPhase * 0.96 + 0.5) * 0.70 + sin(tPhase * 1.52) * 0.30) * ambientAmp * 1.18
                let breathScale = 1.0 + sin(tPhase * 1.35) * 0.015 * settings.ambientFloatAmount
                let idleRockX = sin(tPhase * 0.92 + 0.4) * 0.036 * settings.ambientFloatAmount
                let idleRockY = cos(tPhase * 0.78 + 1.1) * 0.036 * settings.ambientFloatAmount
                let idleRollZ = sin(tPhase * 0.85) * 0.015 * settings.ambientFloatAmount

                // 2. Hover magnetic lift + refined 3D balance-board tilt under cursor
                var hoverOffset = SIMD2<Double>.zero
                var targetScale = breathScale
                var targetRotX = idleRockX - gyroSmooth.y * 0.08 * gyroStrength
                var targetRotY = idleRockY + gyroSmooth.x * 0.10 * gyroStrength
                var targetHoverGlow = 0.0

                if let ptr = pointerLocation, abs(pageDelta) < 0.65, launchState == nil, !isOpening, !isDismissing {
                    let dx = Double(ptr.x) - baseTarget.x
                    let dy = Double(ptr.y) - baseTarget.y
                    let dist = hypot(dx, dy)
                    let influenceR = Double(metrics.bubbleRadius) * 2.45
                    if dist < influenceR && dist > 0.001 {
                        let w = pow(1.0 - dist / influenceR, 1.85) * hoverStrength
                        hoverOffset = SIMD2<Double>(dx, dy) * (0.075 * w)
                        let isDirectHover = (app.id == hoveredAppID || dist < Double(metrics.bubbleRadius) * 1.14)

                        if app.id == pressedAppID {
                            targetScale = 1.10 // Hold swell right before drag
                            targetHoverGlow = 0.95
                        } else if isDirectHover {
                            targetScale = breathScale * (1.0 + 0.085 * hoverStrength)
                            targetHoverGlow = 1.0
                            // Refined 3D balance-board tilt + subtle living shimmer while hovered
                            let relX = clamp(dx / max(1.0, Double(metrics.bubbleRadius)), -1.0, 1.0)
                            let relY = clamp(dy / max(1.0, Double(metrics.bubbleRadius)), -1.0, 1.0)
                            let aliveWobbleX = sin(elapsedTime * 3.4 + body.phaseOffset) * 0.026 * hoverWobble
                            let aliveWobbleY = cos(elapsedTime * 2.9 + body.phaseOffset) * 0.026 * hoverWobble
                            targetRotY += (relX * 0.28 * hoverWobble) + aliveWobbleY
                            targetRotX += (-relY * 0.28 * hoverWobble) + aliveWobbleX
                        } else {
                            targetHoverGlow = w * 0.24
                            targetRotY += clamp((dx / Double(metrics.bubbleRadius)) * 0.12 * w * hoverWobble, -0.18, 0.18)
                            targetRotX += clamp((-dy / Double(metrics.bubbleRadius)) * 0.12 * w * hoverWobble, -0.18, 0.18)
                        }
                    }
                }

                // 3. Buoyant neighbor water-repulsion ripple when another bubble is hovered or dragged
                var neighborPush = SIMD2<Double>.zero
                if let srcPos = activeSourcePos,
                   let srcID = activeSourceID,
                   srcID != app.id,
                   ripplePushStrength > 0.01,
                   abs(pageDelta) < 0.7 {
                    let away = baseTarget - srcPos
                    let dist = simd_length(away)
                    let pushRadius = Double(metrics.colPitch) * (draggingAppID != nil ? 1.85 : 1.45)
                    if dist > 1.0 && dist < pushRadius {
                        let falloff = pow(1.0 - dist / pushRadius, 2.0)
                        let mag = (draggingAppID != nil ? 22.0 : 10.0) * falloff * ripplePushStrength
                        let dir = away / dist
                        neighborPush = dir * mag
                        targetRotY += dir.x * 0.22 * falloff * ripplePushStrength
                        targetRotX -= dir.y * 0.22 * falloff * ripplePushStrength
                    }
                }

                // 4. Harmonious row-staggered Vita wave cascade (keeps honeycomb rows crisp & clean)
                let rowNorm = Double(geom.row) / Double(max(1, numRows - 1))
                let directionalRowOrder = scrollVelocity >= 0 ? rowNorm : (1.0 - rowNorm)
                // Tight per-bubble variance (0.94..1.06) preserves crisp staggered rows while trailing rows gently cascade!
                let tightBubbleWeight = 0.94 + (body.inertiaWeight - 0.72) * 0.22
                let cascadeFactor = 0.80 + directionalRowOrder * 0.36 * cascadeStrength
                let lagY = -scrollVelocity * pagePitch * 0.024 * inertiaStrength * tightBubbleWeight * cascadeFactor

                let target: SIMD2<Double>
                let desiredScale: Double

                if isOpening {
                    let distFromCenter = simd_length(SIMD2<Double>(Double(geom.position.x), Double(geom.position.y)) - centerPt)
                    let maxDist = max(1.0, hypot(Double(viewportSize.width) * 0.45, Double(viewportSize.height) * 0.45))
                    let staggerDelay = (distFromCenter / maxDist) * 0.05 / max(0.25, settings.enterSpeed)

                    if openElapsed >= staggerDelay {
                        target = baseTarget + SIMD2<Double>(floatX, floatY)
                        desiredScale = targetScale
                        body.enterAlpha = min(1.0, body.enterAlpha + dt * 15.0 * settings.enterSpeed)
                    } else {
                        target = body.pos
                        desiredScale = 2.25
                        body.enterAlpha = 0.0
                    }
                } else {
                    target = baseTarget + SIMD2<Double>(floatX, floatY + lagY) + hoverOffset + neighborPush
                    desiredScale = isDismissing ? 1.35 : targetScale
                    body.enterAlpha = 1.0
                }

                // Crisp uniform spring stiffness keeps rows aligned cleanly during vertical paging!
                let k = isOpening ? enterK : (followK * (1.04 - 0.08 * (body.inertiaWeight - 0.72)))
                let dRatio = isOpening ? enterDamp : followDamp
                let c = 2.0 * sqrt(max(10.0, k)) * dRatio

                let acc = (target - body.pos) * k - body.vel * c
                body.vel += acc * dt
                body.pos += body.vel * dt

                // 5. TRUE 3D PENDULUM ANGULAR SPRING DRIVEN BY REAL VELOCITY + ACCELERATION
                // Produces ~40-45° 3D tilt showing the beveled glass rim during scroll,
                // while keeping Enter zoom-in graceful (~15-22°).
                let linAcc = (body.vel - body.prevVel) / dt
                body.prevVel = body.vel

                let openTiltAtten = isOpening ? 0.20 : 1.0
                let motionTiltX = clamp((body.vel.y * 0.000085 + linAcc.y * 0.0000018) * tiltStrength * openTiltAtten, -0.45, 0.45)
                let motionTiltY = clamp((body.vel.x * 0.000110 + linAcc.x * 0.0000022) * tiltStrength * openTiltAtten, -0.45, 0.45)
                let scrollDirectTiltX = clamp(-scrollVelocity * 0.11 * tiltStrength, -0.34, 0.34)

                let maxAngle = clamp(0.46 * max(0.6, tiltStrength), 0.32, 0.85)
                let desiredRotX = clamp(targetRotX + motionTiltX + scrollDirectTiltX, -maxAngle, maxAngle)
                let desiredRotY = clamp(targetRotY + motionTiltY, -maxAngle, maxAngle)
                let desiredRotZ = clamp(idleRollZ + body.vel.x * 0.00004 * tiltStrength * openTiltAtten, -0.10, 0.10)

                // Integrate underdamped 3D pendulum angular springs (proportional & non-saturating)
                let rotXAcc = (desiredRotX - body.rotX) * angK - body.rotXVel * angC
                body.rotXVel += rotXAcc * dt
                body.rotX = clamp(body.rotX + body.rotXVel * dt, -maxAngle * 1.18, maxAngle * 1.18)

                let rotYAcc = (desiredRotY - body.rotY) * angK - body.rotYVel * angC
                body.rotYVel += rotYAcc * dt
                body.rotY = clamp(body.rotY + body.rotYVel * dt, -maxAngle * 1.18, maxAngle * 1.18)

                let rotZAcc = (desiredRotZ - body.rotZ) * 140.0 - body.rotZVel * (2.0 * sqrt(140.0) * 0.42)
                body.rotZVel += rotZAcc * dt
                body.rotZ = clamp(body.rotZ + body.rotZVel * dt, -0.18, 0.18)

                // 6. Elastic jelly squash & stretch spring
                let velStretch = clamp(abs(body.vel.y) * 0.000095 - abs(body.vel.x) * 0.000075, -0.15, 0.18) * jellyStrength
                let landingSquish = clamp(-abs(linAcc.y) * 0.000004, -0.06, 0.0) * jellyStrength
                let targetSquash = velStretch + landingSquish

                let qk = 330.0
                let qc = 2.0 * sqrt(qk) * 0.36
                let qAcc = (targetSquash - body.squash) * qk - body.squashVel * qc
                body.squashVel += qAcc * dt
                body.squash = clamp(body.squash + body.squashVel * dt, -0.22, 0.24)

                // 7. Scale spring (with exact Enter spring stiffness & overshoot damping!)
                let sk = isOpening ? enterK : 280.0
                let sc = 2.0 * sqrt(max(10.0, sk)) * (isOpening ? enterDamp : 0.62)
                let sAcc = (desiredScale - body.scale) * sk - body.scaleVel * sc
                body.scaleVel += sAcc * dt
                body.scale = max(0.05, body.scale + body.scaleVel * dt)

                body.hoverGlow += (targetHoverGlow - body.hoverGlow) * min(1.0, dt * 13.0)
            }

            bodies[app.id] = body
        }
    }

    // MARK: - Build Render List

    public func buildRenderStates(viewportSize: CGSize, settings: VitaSettingsSnapshot) -> [BubbleRenderState] {
        let metrics = VitaGridMetrics(viewportSize: viewportSize, settings: settings)
        let screenCenter = CGPoint(x: viewportSize.width * 0.5, y: viewportSize.height * 0.5)

        var states: [BubbleRenderState] = []
        states.reserveCapacity(apps.count)

        let launch = launchState
        var otherFade: Float = 1.0
        var otherSlideLeftX: CGFloat = 0.0
        var otherTiltKickY: Float = 0.0
        if let launch {
            switch launch.phase {
            case .spinning(let elapsed, _):
                // Non-launched bubbles & labels sweep swiftly off to the left while fading out
                let speed = max(0.20, settings.openSpeed)
                let t = clamp(elapsed / (0.26 / speed), 0.0, 1.0)
                let easeIn = pow(t, 2.0)
                otherFade = Float(1.0 - smoothstep(0.15, 1.0, t))
                otherSlideLeftX = -viewportSize.width * 0.62 * CGFloat(easeIn)
                otherTiltKickY = Float(-0.48 * easeIn)
            default:
                otherFade = 0.0
            }
        }

        if isHidden || pendingDismissFinishFrames > 0 {
            return []
        }

        for (idx, app) in apps.enumerated() {
            let geom = metrics.geometry(forGlobalIndex: idx)
            let isLaunchingThis = (launch?.appID == app.id)

            if isLaunchingThis, let launch {
                if let state = buildLaunchingBubbleState(
                    app: app,
                    globalIndex: idx,
                    page: geom.page,
                    launch: launch,
                    screenCenter: screenCenter,
                    metrics: metrics,
                    settings: settings
                ) {
                    states.append(state)
                }
                continue
            }

            let pageDelta = Double(geom.page) - scrollOffset
            guard abs(pageDelta) <= 1.40 else { continue }
            guard otherFade > 0.002 else { continue }

            let body = bodies[app.id]
            let enterA = Float(body?.enterAlpha ?? 1.0)
            guard enterA > 0.005 else { continue }

            let rawPos: CGPoint
            if let body, body.initialized {
                rawPos = CGPoint(x: body.pos.x, y: body.pos.y)
            } else {
                rawPos = CGPoint(x: geom.position.x, y: geom.position.y + CGFloat(pageDelta) * metrics.pageHeight * 1.02)
            }

            let pos = CGPoint(x: rawPos.x + otherSlideLeftX, y: rawPos.y)

            // Cull only once fully offscreen so consecutive pages glide cleanly edge-to-edge
            let cullMargin = metrics.bubbleRadius * 3.0
            guard pos.y >= -cullMargin && pos.y <= viewportSize.height + cullMargin,
                  pos.x >= -cullMargin && pos.x <= viewportSize.width + cullMargin else {
                continue
            }

            let isDrag = (app.id == draggingAppID)
            let rawScale = Float(max(0.01, body?.scale ?? 1.0))
            let q = body?.squash ?? 0.0
            let sy = Float(sqrt(max(0.74, 1.0 + q)))
            let sx = Float(1.0 / Double(sy))

            let alpha: Float = isDismissing
                ? Float(body?.dismissAlpha ?? 0.0)
                : (otherFade * enterA)
            guard alpha > 0.002 else { continue }

            // Labels hide quickly during rapid left-sweep launch exit or radial zoom-out dismiss
            let labelLaunchFade: Float = launch != nil ? max(0.0, otherFade * 2.0 - 1.0) : 1.0
            let labelDismissFade: Float = isDismissing ? Float(body?.dismissLabelAlpha ?? 0.0) : 1.0
            let labelAlpha = (settings.showLabels ? 1.0 : 0.0) * (isDismissing ? labelDismissFade : (alpha * labelLaunchFade)) * (isDrag ? 0.94 : 1.0)
            let shadowMult: Float = isDismissing ? Float(body?.dismissShadowAlpha ?? 0.0) : (isDrag ? Float(settings.dragShadowBoost) : Float(1.0 + (body?.hoverGlow ?? 0.0) * 0.28))

            states.append(
                BubbleRenderState(
                    appID: app.id,
                    globalIndex: idx,
                    page: geom.page,
                    screenCenter: pos,
                    radius: metrics.bubbleRadius,
                    scale: rawScale,
                    squashX: sx,
                    squashY: sy,
                    hoverGlow: Float(body?.hoverGlow ?? 0.0),
                    alpha: alpha,
                    labelAlpha: labelAlpha,
                    rotX: Float(body?.rotX ?? 0.0),
                    rotY: Float(body?.rotY ?? 0.0) + otherTiltKickY,
                    rotZ: Float(body?.rotZ ?? 0.0),
                    shadowBoost: shadowMult,
                    zoomBlurAmount: 0.0,
                    isDragging: isDrag,
                    isLaunching: false
                )
            )
        }

        states.sort { lhs, rhs in
            let lp = (lhs.isLaunching ? 2 : (lhs.isDragging ? 1 : 0))
            let rp = (rhs.isLaunching ? 2 : (rhs.isDragging ? 1 : 0))
            if lp != rp { return lp < rp }
            return lhs.globalIndex < rhs.globalIndex
        }

        return states
    }

    private func buildLaunchingBubbleState(
        app: AppEntry,
        globalIndex: Int,
        page: Int,
        launch: LaunchAnimationState,
        screenCenter: CGPoint,
        metrics: VitaGridMetrics,
        settings: VitaSettingsSnapshot
    ) -> BubbleRenderState? {
        let popScale = settings.popHeightAndScale
        let spins = Double(max(0, settings.openSpins))
        let windUp = settings.windUpBeforeFlyOut
        // Deep slingshot pullback (~0.46x at default 1.05 wind-up) before fly-out burst
        let windUpMinScale = max(0.36, popScale * max(0.26, 1.0 - 0.68 * windUp))

        switch launch.phase {
        case .idle:
            return nil

        case .spinning(let elapsed, let duration):
            let p = clamp(elapsed / max(0.001, duration), 0.0, 1.0)
            let posEase = 1.0 - pow(1.0 - p, 2.8)
            let arcLift = -Double(metrics.viewportSize.height) * 0.11 * max(0.25, popScale - 1.0) * sin(Double.pi * p)
            let cx = Double(launch.startCenter.x) + (Double(screenCenter.x) - Double(launch.startCenter.x)) * posEase
            let cy = Double(launch.startCenter.y) + (Double(screenCenter.y) - Double(launch.startCenter.y)) * posEase + arcLift

            let popImpulse = sin(Double.pi * min(1.0, p * 2.4)) * 0.07 * settings.jellySquashStrength
            let sy = Float(sqrt(1.0 + popImpulse))
            let sx = 1.0 / sy

            // Rises to popScale near apex, then smoothly settles to ~1.25x at center before slingshot pullback
            let apexBoost = sin(Double.pi * p) * (popScale - 1.0) * 0.55
            let scaleEase = 1.0 - pow(1.0 - p, 2.3)
            let scale = 1.0 + (popScale - 1.0) * scaleEase * 0.72 + apexBoost

            let spinEase = 1.0 - pow(1.0 - p, 2.15)
            let fallbackRotY = spins * Double.pi * 2.0 * spinEase
            let rotY = (launch.spinAngle > 0.0001) ? launch.spinAngle : fallbackRotY
            let rotX = -0.20 * sin(Double.pi * p)

            return BubbleRenderState(
                appID: app.id,
                globalIndex: globalIndex,
                page: page,
                screenCenter: CGPoint(x: cx, y: cy),
                radius: metrics.bubbleRadius,
                scale: Float(scale),
                squashX: sx,
                squashY: sy,
                hoverGlow: Float(0.45 * (1.0 - p)),
                alpha: 1.0,
                labelAlpha: 0.0,
                rotX: Float(rotX),
                rotY: Float(rotY),
                rotZ: 0.0,
                shadowBoost: Float(1.0 + 0.85 * scaleEase),
                zoomBlurAmount: 0.0,
                isDragging: false,
                isLaunching: true
            )

        case .waitingSpin(let elapsed, let angle, _, _):
            // Alive floating glass orb spinning smoothly at center while target app finishes cold-launching
            let baseCenterScale = 1.0 + (popScale - 1.0) * 0.72
            let pulse = sin(elapsed * 4.2)
            let scale = baseCenterScale + pulse * 0.038
            let hoverGlow = Float(0.24 + 0.16 * (0.5 + 0.5 * pulse))
            let rotX = -0.075 * sin(elapsed * 3.1)

            return BubbleRenderState(
                appID: app.id,
                globalIndex: globalIndex,
                page: page,
                screenCenter: screenCenter,
                radius: metrics.bubbleRadius,
                scale: Float(scale),
                squashX: 1.0,
                squashY: 1.0,
                hoverGlow: hoverGlow,
                alpha: 1.0,
                labelAlpha: 0.0,
                rotX: Float(rotX),
                rotY: Float(angle),
                rotZ: 0.0,
                shadowBoost: Float(1.55 + 0.12 * pulse),
                zoomBlurAmount: 0.0,
                isDragging: false,
                isLaunching: true
            )

        case .settlingSpin(let elapsed, let duration, let startAngle, let targetAngle):
            // Velocity-matched final revolution decelerating smoothly to exact front-face 0° before wind-up
            let p = clamp(elapsed / max(0.001, duration), 0.0, 1.0)
            let ease = 1.0 - (1.0 - p) * (1.0 - p)
            let rotY = startAngle + (targetAngle - startAngle) * ease
            let baseCenterScale = 1.0 + (popScale - 1.0) * 0.72
            let hoverGlow = Float(0.28 * (1.0 - p))

            return BubbleRenderState(
                appID: app.id,
                globalIndex: globalIndex,
                page: page,
                screenCenter: screenCenter,
                radius: metrics.bubbleRadius,
                scale: Float(baseCenterScale),
                squashX: 1.0,
                squashY: 1.0,
                hoverGlow: hoverGlow,
                alpha: 1.0,
                labelAlpha: 0.0,
                rotX: 0.0,
                rotY: Float(rotY),
                rotZ: 0.0,
                shadowBoost: 1.55,
                zoomBlurAmount: 0.0,
                isDragging: false,
                isLaunching: true
            )

        case .windUp(let elapsed, let duration):
            let p = clamp(elapsed / max(0.001, duration), 0.0, 1.0)
            let ease = smoothstep(0.0, 1.0, p)
            let startWindScale = 1.0 + (popScale - 1.0) * 0.72
            let scale = startWindScale + (windUpMinScale - startWindScale) * ease
            let sq = -0.06 * sin(Double.pi * p) * settings.jellySquashStrength
            let sy = Float(sqrt(max(0.8, 1.0 + sq)))
            let sx = 1.0 / sy

            return BubbleRenderState(
                appID: app.id,
                globalIndex: globalIndex,
                page: page,
                screenCenter: screenCenter,
                radius: metrics.bubbleRadius,
                scale: Float(scale),
                squashX: sx,
                squashY: sy,
                hoverGlow: Float(0.35 * ease),
                alpha: 1.0,
                labelAlpha: 0.0,
                rotX: 0.0,
                rotY: 0.0,
                rotZ: 0.0,
                shadowBoost: Float(1.4 - 0.7 * ease),
                zoomBlurAmount: 0.0,
                isDragging: false,
                isLaunching: true
            )

        case .flyOut(let elapsed, let duration):
            let p = clamp(elapsed / max(0.001, duration), 0.0, 1.0)
            let baseScale = windUp > 0.01 ? windUpMinScale : popScale
            let zoomCurve = pow(p, 2.55)
            let scale = baseScale + (settings.flyOutZoom - baseScale) * zoomCurve

            let fadeStart = clamp(settings.flyOutFadeStart, 0.05, 0.95)
            let alpha: Double
            if p <= fadeStart {
                alpha = 1.0
            } else {
                let ft = (p - fadeStart) / max(0.001, 1.0 - fadeStart)
                alpha = 1.0 - smootherstep(0.0, 1.0, ft)
            }

            let blurIntensity = sin(Double.pi * min(1.0, p * 1.12)) * pow(p, 0.58) * settings.motionBlurIntensity

            return BubbleRenderState(
                appID: app.id,
                globalIndex: globalIndex,
                page: page,
                screenCenter: screenCenter,
                radius: metrics.bubbleRadius,
                scale: Float(scale),
                squashX: 1.0,
                squashY: 1.0,
                hoverGlow: Float(0.30 * (1.0 - p)),
                alpha: Float(alpha),
                labelAlpha: 0.0,
                rotX: 0.0,
                rotY: 0.0,
                rotZ: 0.0,
                shadowBoost: Float(max(0.0, 1.0 - p * 2.8)),
                zoomBlurAmount: Float(blurIntensity),
                isDragging: false,
                isLaunching: true
            )

        case .fadingOutBackground, .finished:
            return nil
        }
    }
}

@inline(__always)
private func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
    min(max(v, lo), hi)
}

@inline(__always)
private func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
    let t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)
}

/// 5th-order C² continuous smootherstep (zero velocity AND zero acceleration jerk at endpoints).
@inline(__always)
private func smootherstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
    let t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0)
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)
}
