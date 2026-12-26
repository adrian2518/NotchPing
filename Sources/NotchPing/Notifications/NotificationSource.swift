import NotchPingCore

/// Health of a source, shown in Settings → Permissions and in the status endpoint.
enum SourceStatus: String, Sendable {
    case starting
    case active
    /// Missing permission (Full Disk Access / Accessibility).
    case noAccess = "no-access"
    /// The system component is not there (no database, Notification Center not running).
    case unavailable
}

/// What a live native banner offers, so the notch can use its buttons.
struct BannerInfo: Sendable, Equatable {
    let id: String
    /// Native buttons (without Reply, Show details or Close).
    let actions: [String]
    let canReply: Bool
}

enum SourceEvent: Sendable {
    /// A notification to show. `banner` is set when its native banner is kept alive.
    case notification(NotificationPayload, banner: BannerInfo?)
    /// A notification left to macOS (calls, permission prompts); used only to avoid duplicates.
    case leftNative(NotificationPayload)
    /// A banner we kept alive is gone: its buttons no longer work.
    case bannerGone(id: String)
    case status(SourceStatus)
}

/// Anything that produces notifications: the native banner reader, the Notification Center database,
/// the local HTTP server.
protocol NotificationSource: AnyObject, Sendable {
    /// Ordered stream of events. It has a single consumer.
    var events: AsyncStream<SourceEvent> { get }
    func start()
    func stop()
}

/// Errors replying to a native banner from the notch.
enum ReplyError: Error, Equatable, Sendable {
    case bannerClosed
    case fieldUnavailable
    case couldNotType
    case textRejected
    case noSendControl
    case sendFailed(code: Int32)
}

/// Operations on native banners that the notch can trigger.
protocol NativeActionPerforming: AnyObject, Sendable {
    /// Presses one of the banner's buttons. Returns whether it worked.
    func perform(bannerID: String, label: String) async -> Bool
    /// Opens the banner's reply field, which keeps the banner alive while the user types. Returns whether it opened.
    func prepareReply(bannerID: String) async -> Bool
    /// Types `text` in the banner's reply field and sends it.
    func reply(bannerID: String, text: String) async throws(ReplyError)
    /// The notch no longer needs the banner: close it.
    func release(bannerID: String)
    /// Banners in use (the user is looking at them or typing): never expire them.
    func setPinned(_ ids: Set<String>)
}
