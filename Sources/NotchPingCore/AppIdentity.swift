import Foundation

/// Bundle identifiers. Releases and local development builds use different ones, so both can be installed side
/// by side without fighting over login items, permissions or Spotlight (see ADR 0009).
public enum AppIdentity {
    public static let release = "io.github.adrian2518.notchping"
    public static let development = release + ".dev"
    /// Identifier used before 0.1.1; its preferences are migrated on first launch.
    public static let legacy = "local.notchping.app"

    /// The running app's identifier (falls back to the release one for `swift run`).
    public static var current: String { Bundle.main.bundleIdentifier ?? release }

    /// Every NotchPing identifier, to ignore our own notifications and microphone use.
    public static let all: Set<String> = [release, development, legacy]
}

/// Copies preferences from an older bundle identifier the first time a new one launches.
public enum PreferencesMigration {
    public static let doneKey = "migratedFromLegacyIdentifier"

    /// Copies `keys` from `source` into `target` unless already done or the target already has preferences.
    /// - Returns: the keys copied.
    @discardableResult
    public static func migrate(from source: UserDefaults?, to target: UserDefaults, keys: [String]) -> [String] {
        guard !target.bool(forKey: doneKey) else { return [] }
        defer { target.set(true, forKey: doneKey) }
        guard let source, !keys.contains(where: { target.object(forKey: $0) != nil }) else { return [] }
        var copied: [String] = []
        for key in keys {
            if let value = source.object(forKey: key) {
                target.set(value, forKey: key)
                copied.append(key)
            }
        }
        return copied
    }
}
