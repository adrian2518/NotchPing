import Foundation
import NotchPingCore
import os

extension NotchMode {
    var label: String {
        switch self {
        case .normal: return String(localized: "Normal")
        case .silent: return String(localized: "No popup")
        case .privacy: return String(localized: "Private")
        case .paused: return String(localized: "Paused")
        }
    }
}

extension AppRule {
    var label: String {
        switch self {
        case .normal: return String(localized: "Normal")
        case .muteInCalls: return String(localized: "Mute during calls")
        case .muteAlways: return String(localized: "Always mute")
        }
    }
}

/// User preferences, persisted in `UserDefaults`.
@MainActor
final class Settings: ObservableObject {
    private let defaults: UserDefaults

    @Published var manualMode: NotchMode { didSet { defaults.set(manualMode.rawValue, forKey: "manualMode") } }
    /// Mode applied while a call lasts.
    @Published var callMode: NotchMode { didSet { defaults.set(callMode.rawValue, forKey: "callMode") } }
    @Published var autoDetectCalls: Bool { didSet { defaults.set(autoDetectCalls, forKey: "autoDetectCalls") } }
    /// Mode applied while the screen is shared or mirrored.
    @Published var sharingMode: NotchMode { didSet { defaults.set(sharingMode.rawValue, forKey: "sharingMode") } }
    @Published var autoDetectSharing: Bool { didSet { defaults.set(autoDetectSharing, forKey: "autoDetectSharing") } }
    /// Closes the native macOS banner once NotchPing shows it (needs Accessibility).
    @Published var hideNativeBanners: Bool { didSet { defaults.set(hideNativeBanners, forKey: "hideNativeBanners") } }
    /// Saves recent notifications to disk so they survive restarts.
    @Published var saveHistory: Bool { didSet { defaults.set(saveHistory, forKey: "saveHistory") } }
    /// Icons of apps with unread notifications on the left side of the notch.
    @Published var showAppIcons: Bool { didSet { defaults.set(showAppIcons, forKey: "showAppIcons") } }
    /// Icons stay visible after opening the notch (for all notifications in the list, not only unread ones).
    @Published var keepAppIcons: Bool { didSet { defaults.set(keepAppIcons, forKey: "keepAppIcons") } }
    /// Menu bar icon. If hidden, open Settings by opening the app again (Spotlight / Applications).
    @Published var showMenuBarIcon: Bool { didSet { defaults.set(showMenuBarIcon, forKey: "showMenuBarIcon") } }
    /// Dock icon (with its menu and "Quit").
    @Published var showInDock: Bool { didSet { defaults.set(showInDock, forKey: "showInDock") } }
    /// Manual "I'm on a call". Not persisted.
    @Published var manualInCall = false
    /// id (bundle id, or lowercase name if there is none) → rule
    @Published private(set) var rules: [String: AppRule] {
        didSet { defaults.set(rules.mapValues(\.rawValue), forKey: "rules") }
    }
    /// id → display name. Apps that have already sent something.
    @Published private(set) var knownApps: [String: String] {
        didSet { defaults.set(knownApps, forKey: "knownApps") }
    }

    /// Every persisted key, for the migration from the legacy bundle identifier.
    static let persistedKeys = [
        "manualMode", "callMode", "autoDetectCalls", "sharingMode", "autoDetectSharing", "hideNativeBanners", "saveHistory", "showAppIcons",
        "keepAppIcons", "showMenuBarIcon", "showInDock", "rules", "knownApps",
    ]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if defaults == .standard {
            let copied = PreferencesMigration.migrate(
                from: UserDefaults(suiteName: AppIdentity.legacy), to: defaults, keys: Self.persistedKeys)
            if !copied.isEmpty { Logger.app.info("migrated \(copied.count) preferences from \(AppIdentity.legacy, privacy: .public)") }
        }
        manualMode = NotchMode(rawValue: defaults.string(forKey: "manualMode") ?? "") ?? .normal
        callMode = NotchMode(rawValue: defaults.string(forKey: "callMode") ?? "") ?? .silent
        // off by default: a call alone does not expose the notch, sharing does (ADR 0011)
        autoDetectCalls = defaults.object(forKey: "autoDetectCalls") as? Bool ?? false
        sharingMode = NotchMode(rawValue: defaults.string(forKey: "sharingMode") ?? "") ?? .privacy
        autoDetectSharing = defaults.object(forKey: "autoDetectSharing") as? Bool ?? true
        hideNativeBanners = defaults.object(forKey: "hideNativeBanners") as? Bool ?? true
        saveHistory = defaults.object(forKey: "saveHistory") as? Bool ?? true
        showAppIcons = defaults.object(forKey: "showAppIcons") as? Bool ?? true
        keepAppIcons = defaults.object(forKey: "keepAppIcons") as? Bool ?? false
        showMenuBarIcon = defaults.object(forKey: "showMenuBarIcon") as? Bool ?? true
        showInDock = defaults.object(forKey: "showInDock") as? Bool ?? false

        if let raw = defaults.dictionary(forKey: "rules") as? [String: String] {
            rules = raw.compactMapValues(AppRule.init(rawValue:))
            knownApps = defaults.dictionary(forKey: "knownApps") as? [String: String] ?? [:]
        } else {
            // first launch: Teams muted during calls
            rules = AppRuleBook.defaults.rules
            knownApps = ["com.microsoft.teams2": "Microsoft Teams", "com.microsoft.teams": "Microsoft Teams (classic)"]
        }
    }

    func rule(for item: NotchItem) -> AppRule {
        AppRuleBook(rules).rule(bundleID: item.bundleID, app: item.app)
    }

    func setRule(_ rule: AppRule, for id: String) {
        var book = AppRuleBook(rules)
        book.set(rule, for: id)
        rules = book.rules
    }

    /// Mode/call/sharing state for the given detector readings.
    func policy(detectedCall: Bool, detectedSharing: Bool) -> ModePolicy {
        ModePolicy(
            manualMode: manualMode, callMode: callMode, autoDetectCalls: autoDetectCalls,
            manualInCall: manualInCall, detectedCall: detectedCall,
            sharingMode: sharingMode, autoDetectSharing: autoDetectSharing, detectedSharing: detectedSharing)
    }

    func learn(id: String, name: String) {
        guard !id.isEmpty, knownApps[id] == nil else { return }
        knownApps[id] = name
    }
}
