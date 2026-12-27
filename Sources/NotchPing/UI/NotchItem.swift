import AppKit
import NotchPingCore
import SwiftUI

struct ItemStyle {
    var symbol: String
    var color: Color
}

struct NotchItem: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var body: String
    var app: String
    var bundleID: String
    var date = Date()
    var read = false
    var style: ItemStyle
    var icon: NSImage?
    /// SF Symbol explicitly requested by the sender (saved in history).
    var symbolName: String?
    /// Native banner (hidden, alive) behind this notification: allows using its buttons. Not saved to disk.
    var bannerID: String?
    /// The banner's native buttons (Snooze, Done…), without Reply.
    var actions: [String] = []
    var canReply = false

    var conversation: Conversation { Conversation(title: title, app: app, bundleID: bundleID) }

    /// Is there anything to act on? (the row reserves space for the button bar)
    var hasActionBar: Bool { canReply || !actions.isEmpty }

    /// Key for per-app rules: bundle id, or the lowercase name.
    var key: String { AppRuleBook.key(bundleID: bundleID, app: app) }

    static func == (lhs: NotchItem, rhs: NotchItem) -> Bool {
        lhs.id == rhs.id && lhs.read == rhs.read && lhs.actions == rhs.actions && lhs.canReply == rhs.canReply
    }

    @MainActor
    init(_ payload: NotificationPayload) {
        title = payload.title
        body = payload.body ?? ""
        symbolName = payload.icon
        // the bundle id may be explicit or inferred from the app name (banners)
        let bid = payload.bundleId ?? payload.app.flatMap { AppInfo.bundleID(forName: $0.cleanedInvisibles) }
        bundleID = bid ?? ""

        let resolved = bid.flatMap { AppInfo.resolve(bundleID: $0) }
        let fallbackName = bid?.split(separator: ".").last.map(String.init) ?? ""
        app = payload.app?.cleanedInvisibles ?? resolved?.name ?? fallbackName
        icon = resolved?.icon
        style = NotchItem.style(app: "\(app) \(bundleID)", icon: payload.icon)
    }

    /// Rebuilds a notification saved to disk.
    @MainActor
    init(stored: StoredItem) {
        self.init(
            NotificationPayload(
                title: stored.title, body: stored.body.isEmpty ? nil : stored.body,
                app: stored.app.isEmpty ? nil : stored.app,
                icon: stored.symbol, bundleId: stored.bundleID.isEmpty ? nil : stored.bundleID))
        date = stored.date
        read = stored.read
    }

    var stored: StoredItem {
        StoredItem(title: title, body: body, app: app, bundleID: bundleID, date: date, read: read, symbol: symbolName)
    }

    private static func style(app: String, icon: String?) -> ItemStyle {
        var base: ItemStyle
        switch app.lowercased() {
        case let a where a.contains("telegram"):
            base = ItemStyle(symbol: "paperplane.fill", color: Color(red: 0.16, green: 0.67, blue: 0.89))
        case let a where a.contains("whatsapp"): base = ItemStyle(symbol: "message.fill", color: .green)
        case let a where a.contains("mail"): base = ItemStyle(symbol: "envelope.fill", color: .blue)
        case let a where a.contains("calendar") || a.contains("calendario"): base = ItemStyle(symbol: "calendar", color: .red)
        case let a where a.contains("slack"): base = ItemStyle(symbol: "number", color: .purple)
        case let a where a.contains("teams"): base = ItemStyle(symbol: "person.2.fill", color: .indigo)
        default: base = ItemStyle(symbol: "bell.fill", color: .orange)
        }
        if let icon, NSImage(systemSymbolName: icon, accessibilityDescription: nil) != nil {
            base.symbol = icon
        }
        return base
    }
}
