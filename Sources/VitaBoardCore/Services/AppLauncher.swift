import AppKit
import Foundation

@MainActor
public final class AppLauncher {
    public init() {}

    /// Starts launching the target application immediately in the background so that by the time
    /// the Vita 3D coin-flip and fly-out zoom finish, the app is already awake right behind the wave.
    public func launch(_ entry: AppEntry) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.addsToRecentItems = true

        NSWorkspace.shared.openApplication(at: entry.url, configuration: config) { _, _ in
            // App opens cleanly behind the fullscreen VitaBoard overlay, then becomes visible
            // as VitaBoard fades out its wave background.
        }
    }
}
