import Foundation

/// Merges the two system sources: the banner (fast, ~0.3 s) and the database (complete, ~5 s late).
///
/// Every notification shown from a banner is remembered for a while; when the same text shows up in the
/// database it is matched and consumed instead of being shown twice.
public struct DedupeTracker: Sendable {
    private var pending: [(key: String, at: Date)] = []
    /// How long a banner waits for its database record.
    public var window: TimeInterval

    public init(window: TimeInterval = 90) { self.window = window }

    public static func key(title: String, body: String?) -> String {
        title.cleanedInvisibles + "\u{1F}" + (body ?? "").cleanedInvisibles
    }

    /// A notification was already handled from its banner.
    public mutating func noteBanner(title: String, body: String?, at now: Date = Date()) {
        pending.append((Self.key(title: title, body: body), now))
    }

    /// A database record arrived. Returns true if it duplicates a banner (and consumes the match).
    public mutating func consumeDatabase(title: String, body: String?, at now: Date = Date()) -> Bool {
        pending.removeAll { now.timeIntervalSince($0.at) > window }
        let key = Self.key(title: title, body: body)
        guard let i = pending.firstIndex(where: { $0.key == key }) else { return false }
        pending.remove(at: i)
        return true
    }

    public var count: Int { pending.count }
}
