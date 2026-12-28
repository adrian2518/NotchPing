/// Which chat a notification belongs to, so that opening or answering one clears the others.
///
/// Banners carry no thread id, so a chat is "same app, same title": the contact in a private chat, the group
/// name in a group. A private chat and a group are different conversations even with the same sender.
/// Only messaging apps have chats: elsewhere a repeated title (a mail sender, a workspace) does not mean the
/// notifications are read together. Add an app here once its title is known to name the chat.
public struct Conversation: Sendable {
    private static let messagingBundleIDs: Set<String> = [
        "net.whatsapp.WhatsApp", "ru.keepcoder.Telegram", "com.tdesktop.Telegram", "org.telegram.desktop",
        "com.apple.MobileSMS", "org.whispersystems.signal-desktop",
    ]
    /// Lowercase, for banners not yet matched to a bundle id.
    private static let messagingNames: Set<String> = ["whatsapp", "telegram", "messages", "mensajes", "signal"]

    private let title: String
    private let app: String
    private let bundleID: String

    public init(title: String, app: String, bundleID: String) {
        self.title = title.cleanedInvisibles
        self.app = app.cleanedInvisibles.lowercased()
        self.bundleID = bundleID
    }

    private var isMessaging: Bool {
        bundleID.isEmpty ? Self.messagingNames.contains(app) : Self.messagingBundleIDs.contains(bundleID)
    }

    /// Bundle ids decide when both are known; a banner not yet matched to one is compared by app name.
    /// Without a title, or outside a messaging app, there is no chat to identify, so nothing matches.
    public func matches(_ other: Conversation) -> Bool {
        guard isMessaging, other.isMessaging, !title.isEmpty, title == other.title else { return false }
        if !bundleID.isEmpty, !other.bundleID.isEmpty { return bundleID == other.bundleID }
        return app == other.app
    }
}
