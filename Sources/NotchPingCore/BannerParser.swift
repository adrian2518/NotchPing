import Foundation

/// Turns the text fields of a Notification Center banner into a payload.
public enum BannerParser {
    public struct Result: Equatable, Sendable {
        public let payload: NotificationPayload
        /// Identifies the banner's text, to notice when a held banner is updated in place.
        public let signature: String
    }

    /// - Parameter description: the banner's `AXDescription`, `"<app>, <title>, <subtitle>, <body>"`;
    ///   whatever precedes the text parts is the app name.
    /// - Returns: nil while the banner has no text yet.
    public static func parse(title: String, subtitle: String, body: String, description: String) -> Result? {
        let parts = [title, subtitle, body].filter { !$0.isEmpty }
        guard let head = parts.first else { return nil }
        let joined = parts.joined(separator: ", ")
        var app = ""
        if description.hasSuffix(joined) {
            app = String(description.dropLast(joined.count)).trimmingCharacters(in: CharacterSet(charactersIn: ", "))
        }
        let rest = parts.dropFirst().joined(separator: "\n")
        return Result(
            payload: NotificationPayload(title: head, body: rest.isEmpty ? nil : rest, app: app.isEmpty ? nil : app),
            signature: parts.joined(separator: "\u{1F}"))
    }
}
