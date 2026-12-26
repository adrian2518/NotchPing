import Foundation

/// What NotchPing does with incoming notifications.
public enum NotchMode: String, CaseIterable, Comparable, Sendable {
    /// Popup + list.
    case normal
    /// No popup: stored, counted as unread.
    case silent
    /// Like `silent`, and the list hides the text until clicked.
    case privacy
    /// Stored silently: no popup, no counter.
    case paused

    /// How restrictive the mode is; during a call the most restrictive of (manual, call) wins.
    public var rank: Int {
        switch self {
        case .normal: return 0
        case .silent: return 1
        case .privacy: return 2
        case .paused: return 3
        }
    }

    public static func < (a: NotchMode, b: NotchMode) -> Bool { a.rank < b.rank }
}

/// Per-app rule.
public enum AppRule: String, CaseIterable, Sendable {
    case normal
    case muteInCalls
    case muteAlways
}

/// Pure decision logic for modes, calls and per-app rules.
public struct ModePolicy: Equatable, Sendable {
    public var manualMode: NotchMode
    public var callMode: NotchMode
    public var autoDetectCalls: Bool
    public var manualInCall: Bool
    public var detectedCall: Bool

    public init(manualMode: NotchMode, callMode: NotchMode, autoDetectCalls: Bool, manualInCall: Bool, detectedCall: Bool) {
        self.manualMode = manualMode
        self.callMode = callMode
        self.autoDetectCalls = autoDetectCalls
        self.manualInCall = manualInCall
        self.detectedCall = detectedCall
    }

    public var inCall: Bool { manualInCall || (autoDetectCalls && detectedCall) }

    /// The mode in effect: during a call, the more restrictive of the manual and call modes.
    public var effectiveMode: NotchMode { inCall ? max(manualMode, callMode) : manualMode }

    /// Whether a notification with this rule is dropped right now.
    public func drops(_ rule: AppRule) -> Bool {
        switch rule {
        case .normal: return false
        case .muteInCalls: return inCall
        case .muteAlways: return true
        }
    }
}

/// Rules keyed by bundle id, or by lowercase app name when there is no bundle id.
public struct AppRuleBook: Equatable, Sendable {
    public private(set) var rules: [String: AppRule]

    public init(_ rules: [String: AppRule] = [:]) { self.rules = rules }

    /// Rules shipped on first launch: Teams is muted during calls.
    public static let defaults = AppRuleBook(["com.microsoft.teams2": .muteInCalls, "com.microsoft.teams": .muteInCalls])

    public func rule(bundleID: String, app: String) -> AppRule {
        if !bundleID.isEmpty, let r = rules[bundleID] { return r }
        if !app.isEmpty, let r = rules[app.lowercased()] { return r }
        return .normal
    }

    public mutating func set(_ rule: AppRule, for id: String) {
        rules[id] = rule == .normal ? nil : rule
    }

    /// Key for an app: its bundle id, or the lowercase name.
    public static func key(bundleID: String, app: String) -> String { bundleID.isEmpty ? app.lowercased() : bundleID }
}
