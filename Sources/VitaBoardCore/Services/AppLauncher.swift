import AppKit
import CoreGraphics
import Foundation

@MainActor
public final class AppLauncher {
    private var readinessTask: Task<Void, Never>?
    private var activeTargetApp: NSRunningApplication?

    public init() {}

    /// Launches the target app behind the VitaBoard silk wave and invokes `onReady` once the app
    /// has actually finished launching and painted an on-screen layer-0 window (or hits a safe
    /// fallback timeout for windowless / menu-bar-only utilities). This keeps the 3D coin-flip
    /// smoothly continuous right into the app without ever dropping onto an empty desktop.
    public func launch(_ entry: AppEntry, onReady: @escaping @MainActor () -> Void) {
        readinessTask?.cancel()
        activeTargetApp = nil

        let wasAlreadyRunning = NSRunningApplication.runningApplications(withBundleIdentifier: entry.id)
            .contains { !$0.isTerminated && $0.isFinishedLaunching }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.addsToRecentItems = true

        NSWorkspace.shared.openApplication(at: entry.url, configuration: config) { [weak self] runningApp, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if error != nil || runningApp == nil {
                    onReady()
                    return
                }
                guard let app = runningApp else {
                    onReady()
                    return
                }
                self.activeTargetApp = app
                self.waitUntilAppWindowReady(
                    app: app,
                    wasAlreadyRunning: wasAlreadyRunning,
                    onReady: onReady
                )
            }
        }
    }

    /// Re-activates the launched target app right as the fly-out dissolves so its window is frontmost.
    public func activateLaunchedApp() {
        activeTargetApp?.activate()
    }

    public func cancelPendingWait() {
        readinessTask?.cancel()
        readinessTask = nil
    }

    private func waitUntilAppWindowReady(
        app: NSRunningApplication,
        wasAlreadyRunning: Bool,
        onReady: @escaping @MainActor () -> Void
    ) {
        readinessTask?.cancel()
        readinessTask = Task { @MainActor [weak self] in
            let pid = app.processIdentifier
            let start = CFAbsoluteTimeGetCurrent()
            var finishedLaunchAt: CFAbsoluteTime? = app.isFinishedLaunching ? start : nil

            // Already-running app with an active visible window: ready immediately with zero extra wait.
            if wasAlreadyRunning && Self.hasVisibleMainWindow(pid: pid) {
                app.activate()
                onReady()
                return
            }

            // Safety timeouts:
            // - Cold-launching heavy apps (ChatGPT, Electron, Xcode): wait up to 6.0s for a real window.
            // - Already-running app whose window is on another Space / being reopened: wait up to 0.55s.
            // - Post-isFinishedLaunching grace window handles menu-bar-only utilities that never open layer-0 windows.
            let maxTotalWait: CFAbsoluteTime = wasAlreadyRunning ? 0.55 : 6.0
            let maxPostFinishWait: CFAbsoluteTime = wasAlreadyRunning ? 0.45 : 2.2

            while !Task.isCancelled {
                let now = CFAbsoluteTimeGetCurrent()
                if app.isTerminated {
                    onReady()
                    return
                }
                if app.isFinishedLaunching && finishedLaunchAt == nil {
                    finishedLaunchAt = now
                }

                if app.isFinishedLaunching && Self.hasVisibleMainWindow(pid: pid) {
                    // Brief 90ms settle beat so the app's first rendered frame paints cleanly behind the wave.
                    try? await Task.sleep(for: .milliseconds(90))
                    guard !Task.isCancelled else { return }
                    app.activate()
                    onReady()
                    return
                }

                let elapsed = now - start
                if elapsed >= maxTotalWait {
                    app.activate()
                    onReady()
                    return
                }
                if let fin = finishedLaunchAt, (now - fin) >= maxPostFinishWait {
                    app.activate()
                    onReady()
                    return
                }

                try? await Task.sleep(for: .milliseconds(50))
            }
            _ = self
        }
    }

    private static func hasVisibleMainWindow(pid: pid_t) -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        for info in list {
            guard let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t, ownerPID == pid else { continue }
            let layer = (info[kCGWindowLayer as String] as? Int) ?? -1
            guard layer == 0 else { continue }
            let alpha = (info[kCGWindowAlpha as String] as? Double) ?? 0.0
            guard alpha > 0.05 else { continue }
            if let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
               let rect = CGRect(dictionaryRepresentation: boundsDict),
               rect.width >= 80 && rect.height >= 80 {
                return true
            }
        }
        return false
    }
}
