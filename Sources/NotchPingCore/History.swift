import Foundation

/// A notification saved in the on-disk history.
public struct StoredItem: Codable, Equatable, Sendable {
    public var title: String
    public var body: String
    public var app: String
    public var bundleID: String
    public var date: Date
    public var read: Bool
    public var symbol: String?

    public init(title: String, body: String, app: String, bundleID: String, date: Date, read: Bool, symbol: String?) {
        self.title = title
        self.body = body
        self.app = app
        self.bundleID = bundleID
        self.date = date
        self.read = read
        self.symbol = symbol
    }
}

/// On-disk history, so notifications survive quitting or restarting.
///
/// Privacy: this stores notification *text* in a regular file (the macOS database is protected by
/// Full Disk Access; this file is not). Hence: at most 50 items, 3 days, mode 0600 inside a 0700
/// folder, and it can be turned off (which deletes the file).
public struct HistoryStore: Sendable {
    public static let maxAge: TimeInterval = 3 * 24 * 3600
    public static let maxItems = 50

    public let file: URL

    public init(file: URL = NotchPingConfig.supportDirectory.appendingPathComponent("history.json")) {
        self.file = file
    }

    public func load(now: Date = Date()) -> [StoredItem] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let cutoff = now.addingTimeInterval(-Self.maxAge)
        return Array(((try? decoder.decode([StoredItem].self, from: data)) ?? []).filter { $0.date > cutoff }.prefix(Self.maxItems))
    }

    public func save(_ items: [StoredItem], now: Date = Date()) {
        let cutoff = now.addingTimeInterval(-Self.maxAge)
        let kept = Array(items.filter { $0.date > cutoff }.prefix(Self.maxItems))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        guard let data = try? encoder.encode(kept) else { return }
        try? FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        // write to a 0600 temp file and swap it in: the content is never readable by others, not even briefly
        let temp = file.deletingLastPathComponent().appendingPathComponent(".history-\(UUID().uuidString).tmp")
        guard FileManager.default.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: 0o600]) else { return }
        if (try? FileManager.default.replaceItemAt(file, withItemAt: temp)) == nil {
            try? FileManager.default.removeItem(at: temp)
        }
    }

    public func delete() {
        try? FileManager.default.removeItem(at: file)
    }
}
