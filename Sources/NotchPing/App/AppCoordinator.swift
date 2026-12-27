import AppKit
import Combine
import NotchPingCore

/// Builds the app's parts and connects them: sources → model → notch window.
///
/// Three sources feed the model:
/// - `BannerSource`: native banners via Accessibility (fast, with buttons);
/// - `SystemNotificationSource`: the Notification Center database (complete, ~5 s late);
/// - `LocalServer`: scripts and the `notch` CLI.
/// The same notification usually arrives from the banner and then from the database; `DedupeTracker` merges them.
@MainActor
final class AppCoordinator {
    enum SourceKind: String, CaseIterable {
        case banners, database, server
    }

    let settings = Settings()
    private(set) lazy var model = NotchModel(settings: settings, persist: true)
    private(set) var status: [SourceKind: SourceStatus] = [:]

    private let banners = BannerSource()
    private let database = SystemNotificationSource()
    private var server: LocalServer?
    private let callDetector = CallDetector()
    private let screenShareDetector = ScreenShareDetector()
    private var window: NotchWindowController?
    private var settingsWindow: SettingsWindowController?
    private var dedupe = DedupeTracker()
    private var listeners: [Task<Void, Never>] = []
    private var observers = Set<AnyCancellable>()
    private var testCounter = 0

    func start() {
        window = NotchWindowController(model: model)
        window?.show()
        AppInfo.prewarmIndex()

        model.nativeActions = banners
        banners.hideNative = settings.hideNativeBanners
        server = LocalServer(port: NotchPingConfig.port, token: AuthToken.loadOrCreate()) { [weak self] in
            await self?.statusJSON() ?? Data("{}".utf8)
        }

        listen(to: banners, as: .banners)
        listen(to: database, as: .database)
        if let server { listen(to: server, as: .server) }
        banners.start()
        database.start()
        server?.start()

        callDetector.onChange = { [weak self] active, apps in
            self?.model.detectedCall = active
            self?.model.callApps = apps
        }
        callDetector.start()
        screenShareDetector.onChange = { [weak self] reading in self?.model.screenShare = reading }
        screenShareDetector.start()
        observeSettings()
    }

    func stop() {
        banners.stop()
        database.stop()
        server?.stop()
        listeners.forEach { $0.cancel() }
    }

    // MARK: Sources

    private func listen(to source: any NotificationSource, as kind: SourceKind) {
        listeners.append(
            Task { [weak self] in
                for await event in source.events {
                    self?.handle(event, from: kind)
                }
            })
    }

    private func handle(_ event: SourceEvent, from kind: SourceKind) {
        switch event {
        case .status(let s):
            status[kind] = s
        case .leftNative(let payload):
            // macOS shows it; remember it so the database copy is not shown either
            dedupe.noteBanner(title: payload.title, body: payload.body)
        case .bannerGone(let id):
            model.bannerGone(id)
        case .notification(let payload, let banner):
            switch kind {
            case .banners: handleBanner(payload, banner)
            case .database: handleDatabase(payload)
            case .server: model.post(payload)
            }
        }
    }

    private func handleBanner(_ payload: NotificationPayload, _ banner: BannerInfo?) {
        dedupe.noteBanner(title: payload.title, body: payload.body)
        let posted = model.post(payload, banner: banner)
        // a rule muted it: nothing to act on, close the banner we were holding
        if posted == nil, let banner { banners.release(bannerID: banner.id) }
    }

    private func handleDatabase(_ payload: NotificationPayload) {
        if dedupe.consumeDatabase(title: payload.title, body: payload.body) {
            // already shown from the banner: only fill in the bundle id and icon
            model.enrich(title: payload.title, body: payload.body ?? "", bundleID: payload.bundleId)
        } else {
            // No banner (style "None", Focus…) or blocked by a held banner (macOS shows no new banners while
            // one is expanded). From the same conversation it shares that banner, so replying from either
            // one writes to the same chat.
            model.post(payload, banner: model.heldBanner(forTitle: payload.title, bundleID: payload.bundleId))
        }
    }

    private func observeSettings() {
        // banners in use (the user is looking at the notch or typing) are never expired
        model.objectWillChange.sink { [weak self] _ in
            DispatchQueue.main.async { self?.updatePinned() }
        }.store(in: &observers)
        settings.$hideNativeBanners.sink { [weak self] value in
            self?.banners.hideNative = value
        }.store(in: &observers)
        settings.$saveHistory.dropFirst().sink { [weak self] _ in
            // @Published emits before the value is stored: read it on the next cycle
            DispatchQueue.main.async { self?.model.historySettingChanged() }
        }.store(in: &observers)
    }

    private func updatePinned() {
        var ids = Set<String>()
        if let r = model.replyingID, let b = model.items.first(where: { $0.id == r })?.bannerID { ids.insert(b) }
        if model.hovering, model.state == .expanded { ids.formUnion(model.items.compactMap(\.bannerID)) }
        banners.setPinned(ids)
    }

    // MARK: Permissions

    var hasDiskAccess: Bool { status[.database] == .active }
    var permissionsMissing: Bool { !hasDiskAccess || !Permissions.hasAccessibility }

    // MARK: Settings window

    var isSettingsVisible: Bool { settingsWindow?.isVisible == true }

    func showSettings() {
        if settingsWindow == nil {
            let controls = SettingsControls()
            controls.diskAccessProvider = { [weak self] in self?.hasDiskAccess ?? false }
            controls.sendTest = { [weak self] in self?.sendTest() }
            controls.clearAll = { [weak self] in self?.model.clearAll() }
            settingsWindow = SettingsWindowController(settings: settings, model: model, controls: controls)
        }
        settingsWindow?.show()
    }

    func sendTest() {
        let samples: [NotificationPayload] = [
            .init(title: "Marta", body: String(localized: "Lunch at noon? I'll wait for you at the door."), app: "Telegram"),
            .init(title: String(localized: "Meeting in 10 minutes"), body: String(localized: "Team daily · Room 2"), app: "Calendar"),
            .init(title: String(localized: "Build finished"), body: "swift build · 0 errors", app: "Terminal", icon: "hammer.fill"),
            .init(title: String(localized: "Invoice #2041"), app: "Mail"),
        ]
        model.post(samples[testCounter % samples.count])
        testCounter += 1
    }

    // MARK: Diagnostics

    /// JSON for GET /status: counters, states and timings. Never notification text.
    private func statusJSON() -> Data {
        let json: [String: Any] = [
            "mode": model.effectiveMode.rawValue,
            "inCall": model.inCall,
            "callApps": model.callApps,
            "sharingScreen": model.sharingScreen,
            "screenShare": model.screenShare.rawValue,
            "state": "\(model.state)",
            "items": model.items.count,
            "unread": model.unreadCount,
            "sources": Dictionary(uniqueKeysWithValues: SourceKind.allCases.map { ($0.rawValue, (status[$0] ?? .starting).rawValue) }),
            "hideNative": settings.hideNativeBanners,
            "lastApp": model.latest?.app ?? "",
            "pace": banners.debugPace,
            "detect": banners.log.entries,
            "events": model.eventLog.entries,
            "heldLog": banners.heldLog,
            "knownApps": settings.knownApps.count,
        ]
        return (try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])) ?? Data("{}".utf8)
    }
}
