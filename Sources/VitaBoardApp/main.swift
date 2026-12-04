import AppKit
import VitaBoardCore

@MainActor
private func launchVitaBoard() {
    let app = NSApplication.shared
    let delegate = VitaBoardAppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) {
        app.run()
    }
}

launchVitaBoard()
