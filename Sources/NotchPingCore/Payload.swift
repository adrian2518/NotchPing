import Foundation

/// A notification, as sent to the notch by any source (HTTP, CLI, system).
public struct NotificationPayload: Codable, Sendable, Equatable {
    public var title: String
    public var body: String?
    /// App or source name ("Telegram", "Mail"…).
    public var app: String?
    /// SF Symbol name (e.g. "paperplane.fill").
    public var icon: String?
    /// Seconds the popup stays open. By default it depends on the text length.
    public var duration: Double?
    /// Bundle id of the source app (e.g. "com.microsoft.teams2"): enables rules and the real icon.
    public var bundleId: String?

    public init(
        title: String, body: String? = nil, app: String? = nil, icon: String? = nil, duration: Double? = nil, bundleId: String? = nil
    ) {
        self.title = title
        self.body = body
        self.app = app
        self.icon = icon
        self.duration = duration
        self.bundleId = bundleId
    }

    /// Limits for payloads coming from the local server.
    public static let maxTitleLength = 300
    public static let maxBodyLength = 4000

    /// The payload trimmed to sane sizes.
    public var clamped: NotificationPayload {
        var p = self
        p.title = String(title.prefix(Self.maxTitleLength))
        p.body = body.map { String($0.prefix(Self.maxBodyLength)) }
        p.app = app.map { String($0.prefix(100)) }
        p.icon = icon.map { String($0.prefix(100)) }
        p.bundleId = bundleId.map { String($0.prefix(255)) }
        p.duration = duration.map { min(max($0, 1), 60) }
        return p
    }
}

public enum NotchPingConfig {
    public static let defaultPort: UInt16 = 7878

    /// Local server port. Override with the NOTCHPING_PORT environment variable.
    public static var port: UInt16 {
        if let raw = ProcessInfo.processInfo.environment["NOTCHPING_PORT"], let p = UInt16(raw) { return p }
        return defaultPort
    }

    /// `~/Library/Application Support/NotchPing`, created with mode 0700.
    public static var supportDirectory: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NotchPing", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return dir
    }
}
