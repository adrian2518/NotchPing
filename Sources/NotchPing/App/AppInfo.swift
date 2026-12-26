import AppKit

/// App names and icons, resolved from bundle ids or display names.
@MainActor
enum AppInfo {
    private static var cache: [String: (name: String, icon: NSImage)?] = [:]

    static func resolve(bundleID: String) -> (name: String, icon: NSImage)? {
        if let hit = cache[bundleID] { return hit }
        var found: (String, NSImage)?
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            var name = FileManager.default.displayName(atPath: url.path)
            if name.hasSuffix(".app") { name.removeLast(4) }
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            icon.size = NSSize(width: 64, height: 64)
            found = (name, icon)
        }
        cache[bundleID] = found
        return found
    }

    private static var nameIndex: [String: String]?

    /// Builds (in the background) the "app name → bundle id" index to tell which app a banner comes from.
    static func prewarmIndex() {
        DispatchQueue.global(qos: .utility).async {
            let index = buildIndex()
            Task { @MainActor in nameIndex = index }
        }
    }

    static func bundleID(forName name: String) -> String? {
        if nameIndex == nil { nameIndex = buildIndex() }
        return nameIndex?[name.lowercased()]
    }

    nonisolated private static func buildIndex() -> [String: String] {
        var index: [String: String] = [:]
        let dirs = [
            "/Applications", "/System/Applications", "/System/Applications/Utilities",
            "/Applications/Utilities", NSHomeDirectory() + "/Applications",
        ]
        for dir in dirs {
            for entry in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where entry.hasSuffix(".app") {
                let path = dir + "/" + entry
                guard let bundle = Bundle(path: path), let id = bundle.bundleIdentifier else { continue }
                var names = [String(entry.dropLast(4))]
                var shown = FileManager.default.displayName(atPath: path)
                if shown.hasSuffix(".app") { shown.removeLast(4) }
                names.append(shown)
                for key in ["CFBundleDisplayName", "CFBundleName"] {
                    if let n = bundle.object(forInfoDictionaryKey: key) as? String { names.append(n) }
                    if let n = bundle.localizedInfoDictionary?[key] as? String { names.append(n) }
                }
                for n in names where !n.isEmpty { index[n.lowercased()] = id }
            }
        }
        return index
    }

    /// For helper processes ("com.microsoft.teams2.helper"), finds the parent app.
    static func familyName(for bundleID: String) -> String {
        var parts = bundleID.split(separator: ".").map(String.init)
        while parts.count >= 2 {
            if let app = resolve(bundleID: parts.joined(separator: ".")) { return app.name }
            parts.removeLast()
        }
        return bundleID
    }
}
