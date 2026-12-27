import AppKit
import Combine
import NotchPingCore
import SwiftUI

enum NotchState: Equatable {
    case idle  // collapsed: flush with the real notch
    case peek  // brief notification when something arrives
    case expanded  // notification list
}

@MainActor
final class NotchModel: ObservableObject {
    @Published private(set) var items: [NotchItem] = [] { didSet { derivedCache = nil; scheduleSave() } }

    /// Values derived from the list (count and icons). Read on every hover tick (up to 30 per second):
    /// computed once per list or settings change, not on every read.
    private struct Derived { let unread: Int; let apps: [NotchItem] }
    private var derivedCache: Derived?
    private var derived: Derived {
        if let d = derivedCache { return d }
        var seen = Set<String>()
        let keep = settings.keepAppIcons
        let apps = settings.showAppIcons ? items.filter { (keep || !$0.read) && seen.insert($0.key).inserted } : []
        let d = Derived(unread: items.lazy.filter { !$0.read }.count, apps: apps)
        derivedCache = d
        return d
    }
    @Published private(set) var state: NotchState = .idle
    @Published private(set) var revealed: Set<UUID> = []
    @Published var metrics: NotchMetrics { didSet { peekCache.removeAll(); rowCache.removeAll() } }

    /// What the detector says (mic/camera in use).
    @Published var detectedCall = false
    @Published var callApps: [String] = []
    /// What the screen share detector says.
    @Published var screenShare: ScreenShareDetector.Reading = .none {
        didSet { if oldValue == .none, sharingScreen { hideForSharing() } }
    }

    let settings: Settings
    private var settingsObserver: AnyCancellable?

    private(set) var hovering = false
    /// After opening an app from the notch, don't reopen the panel until the mouse leaves.
    private var suppressExpand = false
    private var peekTask: Task<Void, Never>?
    private var hoverTask: Task<Void, Never>?

    // MARK: Native buttons and quick reply
    enum ReplyStatus: Equatable { case idle, sending, failed(String) }
    /// Notification being replied to from the notch (the text field is open).
    @Published var replyingID: UUID?
    /// Bumped when the native reply field is open: the notch window must take the keyboard back from it.
    @Published var keyboardRequest = 0
    @Published var replyText = ""
    @Published var replyStatus: ReplyStatus = .idle
    /// Operations on the native banners behind the items (set by the app).
    weak var nativeActions: (any NativeActionPerforming)?
    /// Diagnostics: button and reply events, to order what happened first.
    let eventLog = DiagnosticsLog(capacity: 20, logger: .app)
    /// Text heights per item (see NotchModel+Layout). Cleared when the notch size changes.
    var peekCache: [UUID: CGFloat] = [:]
    var rowCache: [UUID: CGFloat] = [:]

    private let maxItems = HistoryStore.maxItems
    private let persist: Bool
    private let history = HistoryStore()
    private var saveTask: Task<Void, Never>?
    static let rowMinHeight: CGFloat = 52
    static let rowSpacing: CGFloat = 6
    static let actionBarHeight: CGFloat = 32
    static let maxListHeight: CGFloat = 300

    init(settings: Settings? = nil, persist: Bool = false) {
        let settings = settings ?? Settings()
        self.settings = settings
        self.persist = persist
        self.metrics = NotchMetrics.detect()
        settingsObserver = settings.objectWillChange.sink { [weak self] _ in
            self?.derivedCache = nil
            self?.objectWillChange.send()
        }

        if persist, settings.saveHistory {
            items = history.load().map { NotchItem(stored: $0) }
        }
    }

    // MARK: History on disk

    private func scheduleSave() {
        guard persist, settings.saveHistory else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, self.settings.saveHistory else { return }
            self.history.save(self.items.map(\.stored))
        }
    }

    /// When "Save history" is toggled: saves now, or deletes the file.
    func historySettingChanged() {
        guard persist else { return }
        if settings.saveHistory {
            history.save(items.map(\.stored))
        } else {
            saveTask?.cancel()
            history.delete()
        }
    }

    var unreadCount: Int { derived.unread }

    /// One notification (the latest) per app to show on the left side of the notch, newest first:
    /// apps with unread notifications or, with "keep icons", every app in the list.
    var idleApps: [NotchItem] { derived.apps }

    /// Does the idle notch have something to show (count or icons)?
    var idleHasContent: Bool { unreadCount > 0 || !idleApps.isEmpty }

    /// Width of each idle side with unread notifications: a bit wider if it shows icons.
    /// (both sides are equal so the shape stays centered on the notch)
    var idleEarWidth: CGFloat {
        switch idleApps.count {
        case 0, 1: return 38
        case 2: return 48  // two separate icons
        case 3: return 52  // three, slightly overlapping
        default: return 58  // two + "+N"
        }
    }
    var latest: NotchItem? { items.first }

    // MARK: Effective mode

    var policy: ModePolicy { settings.policy(detectedCall: detectedCall, detectedSharing: screenShare != .none) }
    var inCall: Bool { policy.inCall }
    var sharingScreen: Bool { policy.sharingScreen }
    var effectiveMode: NotchMode { policy.effectiveMode }

    var privacyActive: Bool { effectiveMode == .privacy }

    func isHidden(_ item: NotchItem) -> Bool { privacyActive && !revealed.contains(item.id) }

    /// The screen just became visible to others: what is on it now was meant for the user only.
    private func hideForSharing() {
        revealed.removeAll()
        if state == .peek {
            peekTask?.cancel()
            state = .idle
        }
    }

    // MARK: Actions

    @discardableResult
    func post(_ payload: NotificationPayload, banner: BannerInfo? = nil) -> UUID? {
        var item = NotchItem(payload)
        if let banner {
            item.bannerID = banner.id
            item.actions = banner.actions
            item.canReply = banner.canReply
        }
        settings.learn(id: item.key, name: item.app.isEmpty ? item.key : item.app)

        // per-app rules: muted notifications are dropped
        if policy.drops(settings.rule(for: item)) { return nil }

        let mode = effectiveMode
        if state == .expanded || mode == .paused { item.read = true }
        items.insert(item, at: 0)
        if items.count > maxItems { items.removeLast(items.count - maxItems) }

        // Only normal mode pops up.
        guard mode == .normal, state != .expanded else { return item.id }
        state = .peek
        peekTask?.cancel()
        let chars = Double(item.title.count + item.body.count)
        let seconds = max(1.5, payload.duration ?? min(12, 4 + chars / 40))
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let self else { return }
            if self.state == .peek && !self.hovering { self.state = .idle }
        }
        return item.id
    }

    /// Completes an already shown notification (from the banner) with database data: bundle id and icon.
    func enrich(title: String, body: String, bundleID: String?) {
        guard let bundleID, !bundleID.isEmpty,
            let i = items.firstIndex(where: {
                $0.title.cleanedInvisibles == title.cleanedInvisibles && $0.body.cleanedInvisibles == body.cleanedInvisibles
                    && $0.bundleID.isEmpty
            })
        else { return }
        items[i].bundleID = bundleID
        if let info = AppInfo.resolve(bundleID: bundleID) {
            items[i].icon = info.icon
            if items[i].app.isEmpty { items[i].app = info.name }
        }
    }

    func dismiss(_ id: UUID) {
        // the banner may be shared by notifications of one conversation: close it only if no other uses it
        if let b = items.first(where: { $0.id == id })?.bannerID,
            !items.contains(where: { $0.id != id && $0.bannerID == b })
        {
            nativeActions?.release(bannerID: b)
        }
        if replyingID == id { cancelReply() }
        items.removeAll { $0.id == id }
        revealed.remove(id)
    }

    func clearAll() {
        for b in Set(items.compactMap(\.bannerID)) { nativeActions?.release(bannerID: b) }
        cancelReply()
        items.removeAll()
        revealed.removeAll()
    }

    // MARK: Native buttons

    /// The native banner is gone: its buttons no longer work.
    func bannerGone(_ bannerID: String) {
        eventLog.note("banner-gone \(bannerID.prefix(6))")
        for i in items.indices where items[i].bannerID == bannerID {
            items[i].bannerID = nil
            items[i].actions = []
            items[i].canReply = false
            if replyingID == items[i].id {
                replyStatus = .failed(String(localized: "The native notification expired: it can no longer be answered from here"))
            }
        }
    }

    /// Held banner of the same conversation (same app and title), to share it with a new notification.
    func heldBanner(forTitle title: String, bundleID: String?) -> BannerInfo? {
        let t = title.cleanedInvisibles
        guard
            let m = items.first(where: {
                $0.bannerID != nil && $0.hasActionBar && $0.title.cleanedInvisibles == t
                    && ($0.bundleID.isEmpty || bundleID == nil || $0.bundleID == bundleID)
            }), let id = m.bannerID
        else { return nil }
        return BannerInfo(id: id, actions: m.actions, canReply: m.canReply)
    }

    func performAction(_ id: UUID, label: String) {
        guard let b = items.first(where: { $0.id == id })?.bannerID, let actions = nativeActions else { return }
        Task {
            guard await actions.perform(bannerID: b, label: label) else { return }
            // the action usually resolves the notification (snooze, done…): remove it
            items.removeAll { $0.id == id }
        }
    }

    func startReply(_ id: UUID) {
        eventLog.note("reply-start \((items.first { $0.id == id }?.bannerID ?? "-").prefix(6))")
        replyingID = id
        replyText = ""
        replyStatus = .idle
        peekTask?.cancel()
        state = .expanded
        for i in items.indices { items[i].read = true }

        // opening the native field keeps the banner alive while the user types, but it takes the keyboard
        guard let b = items.first(where: { $0.id == id })?.bannerID, let actions = nativeActions else { return }
        Task {
            let opened = await actions.prepareReply(bannerID: b)
            guard replyingID == id else { return }
            if opened {
                keyboardRequest += 1
            } else {
                replyStatus = .failed(String(localized: "Could not open the reply field"))
            }
        }
    }

    func cancelReply() {
        replyingID = nil
        replyText = ""
        replyStatus = .idle
    }

    func sendReply() {
        let text = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = replyingID, !text.isEmpty, replyStatus != .sending,
            let b = items.first(where: { $0.id == id })?.bannerID, let actions = nativeActions
        else { return }
        replyStatus = .sending
        eventLog.note("reply-send")
        let sent = Date()
        Task {
            do throws(ReplyError) {
                try await actions.reply(bannerID: b, text: text)
                guard replyingID == id else { return }
                cancelReply()
                // answered: the chat is out of the list, except what arrived while sending (not seen yet).
                // The banner just used is left to close by itself.
                clearConversation(of: id, upTo: sent, keepingBanner: b)
            } catch {
                guard replyingID == id else { return }
                replyStatus = .failed(error.message)
            }
        }
    }

    /// Removes the notification and the others from its chat, closing the banners nothing else uses.
    private func clearConversation(of id: UUID, upTo cutoff: Date = .distantFuture, keepingBanner: String? = nil) {
        guard let chat = items.first(where: { $0.id == id })?.conversation else { return }
        let cleared = items.filter { $0.id == id || ($0.date <= cutoff && $0.conversation.matches(chat)) }
        let ids = Set(cleared.map(\.id))
        var banners = Set(cleared.compactMap(\.bannerID))
        banners.subtract(items.filter { !ids.contains($0.id) }.compactMap(\.bannerID))
        if let keepingBanner { banners.remove(keepingBanner) }

        if let replyingID, ids.contains(replyingID) { cancelReply() }
        items.removeAll { ids.contains($0.id) }
        revealed.subtract(ids)
        eventLog.note("chat-cleared \(ids.count)")
        for b in banners { nativeActions?.release(bannerID: b) }
    }

    /// Click on a notification (as with native ones): opens the source app and clears that chat.
    /// In private mode, the first click only reveals the content.
    func activate(_ id: UUID) {
        guard let item = items.first(where: { $0.id == id }) else { return }
        if isHidden(item) {
            revealed.insert(id)
            return
        }
        Self.openSourceApp(of: item)
        clearConversation(of: id)
        peekTask?.cancel()
        hoverTask?.cancel()
        suppressExpand = true
        state = .idle
        revealed.removeAll()
    }

    private static func openSourceApp(of item: NotchItem) {
        var url: URL?
        if !item.bundleID.isEmpty {
            url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.bundleID)
        }
        if url == nil, !item.app.isEmpty {
            // local notifications without bundle id: try by name
            for dir in ["/Applications", "/System/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
                let candidate = "\(dir)/\(item.app).app"
                if FileManager.default.fileExists(atPath: candidate) { url = URL(fileURLWithPath: candidate); break }
            }
        }
        guard let url else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config)
    }

    func updateHover(inside: Bool) {
        guard inside != hovering else { return }
        hovering = inside
        hoverTask?.cancel()

        if inside {
            switch state {
            case .expanded: break
            case .peek: expand()
            case .idle:
                guard !suppressExpand else { break }
                // short "dwell" so it doesn't open when the mouse just passes by
                hoverTask = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled, let self, self.hovering else { return }
                    self.expand()
                }
            }
        } else {
            suppressExpand = false
            hoverTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                guard !Task.isCancelled, let self, !self.hovering, self.state == .expanded else { return }
                // an open reply keeps the notch open only while it holds text the user would lose
                if self.replyingID != nil {
                    guard self.replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    self.cancelReply()
                }
                self.state = .idle
                self.revealed.removeAll()
            }
        }
    }

    /// Only for snapshots/debugging.
    func debugSet(_ newState: NotchState) {
        state = newState
        if newState == .expanded { for i in items.indices { items[i].read = true } }
    }

    private func expand() {
        peekTask?.cancel()
        state = .expanded
        for i in items.indices { items[i].read = true }
    }
}

extension ReplyError {
    /// Message shown under the reply field.
    var message: String {
        switch self {
        case .bannerClosed: return String(localized: "The native notification already closed")
        case .fieldUnavailable: return String(localized: "Could not open the reply field")
        case .couldNotType: return String(localized: "Could not type in the field")
        case .textRejected: return String(localized: "The field did not accept the text")
        case .noSendControl: return String(localized: "Could not find the Send button")
        case .sendFailed(let code): return String(localized: "Sending failed (\(code))")
        }
    }
}
