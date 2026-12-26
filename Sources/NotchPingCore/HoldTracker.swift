import Foundation

/// Bookkeeping for native banners kept alive (off-screen) so their buttons can be used from the notch.
///
/// Measured on macOS 27: while one banner is expanded no new banner appears, so banners are held briefly
/// (`maxHold`) unless pinned (the user is looking at the notch or typing a reply).
public struct HoldTracker: Sendable {
    public struct Entry: Equatable, Sendable {
        public let born: Date
        public var missingSince: Date?
        /// Text signature, to notice when a conversation updates the same banner.
        public var signature: String
        public var canReply: Bool
        public var buttons: [String]
    }

    public struct Outcome: Equatable, Sendable {
        /// Held banners that disappeared from the screen (with how long they lived).
        public var gone: [(id: String, lived: TimeInterval)] = []
        /// Held banners that must be closed now.
        public var expired: [String] = []

        public static func == (a: Outcome, b: Outcome) -> Bool {
            a.expired == b.expired && a.gone.map(\.id) == b.gone.map(\.id)
        }
    }

    public var maxHold: TimeInterval
    /// A banner missing from one scan may be re-rendering: it is gone only after this long.
    public var goneAfter: TimeInterval
    public private(set) var entries: [String: Entry] = [:]
    public var pinned: Set<String> = []

    public init(maxHold: TimeInterval = 20, goneAfter: TimeInterval = 0.4) {
        self.maxHold = maxHold
        self.goneAfter = goneAfter
    }

    public var isEmpty: Bool { entries.isEmpty }
    public subscript(id: String) -> Entry? { entries[id] }

    public mutating func hold(_ id: String, signature: String, canReply: Bool, buttons: [String], at now: Date = Date()) {
        entries[id] = Entry(born: now, missingSince: nil, signature: signature, canReply: canReply, buttons: buttons)
    }

    public mutating func updateSignature(_ id: String, _ signature: String) { entries[id]?.signature = signature }

    @discardableResult
    public mutating func release(_ id: String) -> Bool { entries.removeValue(forKey: id) != nil }

    /// Reconciles held banners with the ones currently on screen.
    public mutating func reconcile(live: Set<String>, at now: Date = Date()) -> Outcome {
        var out = Outcome()
        for (id, e) in entries {
            if live.contains(id) {
                entries[id]?.missingSince = nil
                if now.timeIntervalSince(e.born) > maxHold, !pinned.contains(id) { out.expired.append(id) }
            } else if let m = e.missingSince {
                if now.timeIntervalSince(m) > goneAfter { out.gone.append((id, now.timeIntervalSince(e.born))) }
            } else {
                entries[id]?.missingSince = now
            }
        }
        for g in out.gone { entries[g.id] = nil }
        for id in out.expired { entries[id] = nil }
        return out
    }
}
