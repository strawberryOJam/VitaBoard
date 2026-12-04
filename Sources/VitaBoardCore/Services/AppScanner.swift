import AppKit
import Foundation

public struct AppScanner: Sendable {
    public init() {}

    public func scanApplications() -> [AppEntry] {
        let homeApps = URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Applications")
        let searchRoots: [URL] = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/System/Applications/Utilities"),
            homeApps
        ]

        let fm = FileManager.default
        var seenIDs = Set<String>()
        var results: [AppEntry] = []

        for root in searchRoots {
            guard fm.fileExists(atPath: root.path) else { continue }
            guard let items = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .localizedNameKey],
                options: [.skipsHiddenFiles]
            ) else { continue }

            for item in items {
                if item.pathExtension.lowercased() == "app" {
                    if let entry = makeEntry(from: item), seenIDs.insert(entry.id).inserted {
                        results.append(entry)
                    }
                } else {
                    // Check one level deep for app folders like /Applications/Utilities or Xcode folders
                    let isDir = (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    if isDir && root.path == "/Applications" {
                        if let nested = try? fm.contentsOfDirectory(
                            at: item,
                            includingPropertiesForKeys: [.localizedNameKey],
                            options: [.skipsHiddenFiles]
                        ) {
                            for sub in nested where sub.pathExtension.lowercased() == "app" {
                                if let entry = makeEntry(from: sub), seenIDs.insert(entry.id).inserted {
                                    results.append(entry)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Exclude VitaBoard itself from the Launchpad grid
        results.removeAll { $0.id == "com.vitaboard.app" || $0.name == "VitaBoard" }

        return results.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private func makeEntry(from url: URL) -> AppEntry? {
        let resolved = url.resolvingSymlinksInPath()
        let bundle = Bundle(url: resolved)

        // Skip background-only helper apps (LSUIElement / LSBackgroundOnly) unless they are well-known user utilities
        if let info = bundle?.infoDictionary {
            if let bgOnly = info["LSBackgroundOnly"] as? Bool, bgOnly { return nil }
            if let bgOnlyStr = info["LSBackgroundOnly"] as? String, bgOnlyStr == "1" { return nil }
        }

        let bundleID = bundle?.bundleIdentifier ?? resolved.path

        // Prefer localized display name cleanly stripped of ".app"
        let localized = (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent

        let cleanName = localized.hasSuffix(".app")
            ? String(localized.dropLast(4))
            : localized

        guard !cleanName.isEmpty else { return nil }
        return AppEntry(id: bundleID, name: cleanName, bundlePath: url.path)
    }
}
