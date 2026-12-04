import Foundation

public struct AppEntry: Identifiable, Hashable, Codable, Sendable {
    public let id: String           // Bundle ID or canonical path
    public let name: String         // Localized display name (without .app)
    public let bundlePath: String   // Full path to .app bundle

    public init(id: String, name: String, bundlePath: String) {
        self.id = id
        self.name = name
        self.bundlePath = bundlePath
    }

    public var url: URL {
        URL(fileURLWithPath: bundlePath)
    }
}

public struct LayoutStore: Sendable {
    private let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            let dir = appSupport.appendingPathComponent("VitaBoard", isDirectory: true)
            self.fileURL = dir.appendingPathComponent("layout.json")
        }
    }

    public func loadOrder() -> [String] {
        guard let data = try? Data(contentsOf: fileURL),
              let ids = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return ids
    }

    public func saveOrder(_ ids: [String]) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(ids) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    public func mergeOrder(discovered: [AppEntry], savedOrder: [String]) -> [AppEntry] {
        var byID: [String: AppEntry] = [:]
        for app in discovered {
            byID[app.id] = app
        }
        var result: [AppEntry] = []
        var seen = Set<String>()
        for id in savedOrder {
            if let app = byID[id], seen.insert(id).inserted {
                result.append(app)
            }
        }
        let remaining = discovered
            .filter { !seen.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        result.append(contentsOf: remaining)
        return result
    }
}
