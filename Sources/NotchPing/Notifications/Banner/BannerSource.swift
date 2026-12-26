import AppKit
@preconcurrency import ApplicationServices
import NotchPingCore
import os

/// Reads Notification Center banners through Accessibility.
///
/// A banner is read as soon as it appears (~0.3 s, versus ~5 s for the database). With `hideNative`,
/// the banner window is moved off-screen and the banner is closed, or kept alive off-screen when it has
/// buttons, so the notch can use them.
///
/// Observed structure on macOS 27: `AXWindow(AXSystemDialog) → … → AXGroup(AXNotificationCenterBanner,
/// id = UUID)` with `AXStaticText` children `title` / `subtitle` / `body`, and an `AXDescription` of
/// `"<app>, <title>, <subtitle>, <body>"`. Buttons are custom actions (`"Name:Reply\nTarget:…"`).
final class BannerSource: NotificationSource, NativeActionPerforming, @unchecked Sendable {
    // @unchecked: mutable state lives in `state` (a lock) or is confined to `queue`.

    let events: AsyncStream<SourceEvent>
    private let continuation: AsyncStream<SourceEvent>.Continuation
    let log = DiagnosticsLog(logger: .banners)

    private struct State {
        var hideNative = true
        var status: SourceStatus = .starting
        var observedPID: pid_t = 0
        /// Banners already handled (id → when), forgotten after two minutes.
        var seen: [String: Date] = [:]
        /// Banners left to macOS (calls…): while one is on screen the window is not hidden.
        var interactiveIDs = Set<String>()
        var hold = HoldTracker()
        var heldLog: [String] = []
        var lastActivity = Date.distantPast
        var bursting = false
        /// Where the banner window was before moving it off-screen.
        var originalWindowPosition = CGPoint.zero
        /// Last time a banner was on screen. A closed banner leaves the AX tree at once but its exit
        /// animation lasts ~0.5 s: the window is restored only after a grace period.
        var lastBannerSeen = Date.distantPast
        var interval: TimeInterval = 0
        var lastScan = ""
        var scanCount = 0
        var lastWindowShape = ""
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let queue = DispatchQueue(label: "notchping.banners", qos: .userInitiated)
    /// Waiting for the reply field must not delay detection of other banners.
    private let ioQueue = DispatchQueue(label: "notchping.banners.io", qos: .userInitiated)
    private var timer: DispatchSourceTimer?
    /// One scan at a time (observer burst and fallback poll).
    private let scanLock = NSLock()

    // Pace: the AX observer reports new banner windows; polling is only a fallback.
    // Idle it is slow (1.5 s); after activity, or while banners are held, fast (100 ms).
    private static let idleInterval: TimeInterval = 1.5
    private static let activeInterval: TimeInterval = 0.1
    private static let activeWindow: TimeInterval = 10
    private static let restoreGrace: TimeInterval = 1.5
    private static let offscreen = CGPoint(x: 30000, y: -30000)
    private static let notificationCenterID = "com.apple.notificationcenterui"

    init() {
        (events, continuation) = AsyncStream.makeStream(of: SourceEvent.self)
    }

    var hideNative: Bool {
        get { state.withLock { $0.hideNative } }
        set { state.withLock { $0.hideNative = newValue } }
    }

    // MARK: Lifecycle

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        t.setEventHandler { [weak self] in self?.poll() }
        timer = t
        reschedule(Self.activeInterval)
        t.resume()
    }

    /// Puts the banner window back and closes held banners (otherwise no banner would be visible after quitting).
    func stop() {
        timer?.cancel()
        let pid = state.withLock { $0.observedPID }
        guard pid != 0 else { return }
        for window in bannerWindows(pid: pid) {
            for banner in Self.banners(in: window) {
                if let id = banner.identifier, state.withLock({ $0.hold[id] != nil }) { Self.close(banner) }
            }
            restoreWindow(window, force: true)
        }
        continuation.finish()
    }

    // MARK: Diagnostics

    var debugPace: String {
        state.withLock { String(format: "%.1fs/%d · scans %d · %@", $0.interval, $0.hold.entries.count, $0.scanCount, $0.lastScan) }
    }

    var heldLog: [String] { state.withLock { $0.heldLog } }

    // MARK: Polling

    private func reschedule(_ interval: TimeInterval) {
        let changed = state.withLock { s -> Bool in
            guard s.interval != interval else { return false }
            s.interval = interval
            return true
        }
        guard changed else { return }
        // wide leeway when idle lets the system coalesce wake-ups
        let leeway: DispatchTimeInterval = interval >= 1 ? .milliseconds(300) : .milliseconds(10)
        timer?.schedule(deadline: .now() + interval, repeating: interval, leeway: leeway)
    }

    private func adjustPace() {
        let busy = state.withLock { !$0.hold.isEmpty || Date().timeIntervalSince($0.lastActivity) < Self.activeWindow }
        reschedule(busy ? Self.activeInterval : Self.idleInterval)
    }

    private func noteActivity() { state.withLock { $0.lastActivity = Date() } }

    private func setStatus(_ status: SourceStatus) {
        let changed = state.withLock { s -> Bool in
            guard s.status != status else { return false }
            s.status = status
            return true
        }
        if changed { continuation.yield(.status(status)) }
    }

    private func poll() {
        guard AXIsProcessTrusted() else { return setStatus(.noAccess) }
        guard let nc = NSRunningApplication.runningApplications(withBundleIdentifier: Self.notificationCenterID).first else {
            return setStatus(.unavailable)
        }
        setStatus(.active)
        ensureObserver(pid: nc.processIdentifier)
        if scan(pid: nc.processIdentifier) > 0 { noteActivity() }
        adjustPace()
        let cutoff = Date().addingTimeInterval(-120)
        state.withLock { $0.seen = $0.seen.filter { $0.value > cutoff } }
    }

    private func bannerWindows(pid: pid_t) -> [AXElement] {
        AXElement.application(pid: pid).windows().windows.filter { $0.subrole == "AXSystemDialog" }
    }

    private static func banners(in window: AXElement) -> [AXElement] {
        window.all { $0.subrole == "AXNotificationCenterBanner" }
    }

    /// One pass over the banner windows. Returns how many banners are visible.
    @discardableResult
    private func scan(pid: pid_t) -> Int {
        scanLock.lock()
        defer { scanLock.unlock() }
        let started = Date()
        let (windows, error) = AXElement.application(pid: pid).windows()
        guard error == .success else {
            state.withLock { $0.lastScan = "AXWindows failed (\(error.rawValue))" }
            return 0
        }
        var visible = 0, dialogs = 0
        var live = Set<String>()
        for window in windows where window.subrole == "AXSystemDialog" {
            dialogs += 1
            let banners = Self.banners(in: window)
            live.formUnion(banners.compactMap(\.identifier))
            if banners.isEmpty {
                restoreWindow(window)  // after the grace period
                continue
            }
            visible += banners.count
            noteWindowShape(window, banners: banners.count)
            // the grace period counts from the LAST banner seen, not from when the window was hidden
            state.withLock { $0.lastBannerSeen = Date() }
            // 1) move the window off-screen BEFORE reading anything: macOS slides the banner in for ~0.4 s
            //    and only accepts "Close" after that, so this is what keeps it from being seen.
            //    A call on screen (or the option off) puts the window back.
            if hideNative, !containsInteractive(banners) {
                moveOffscreen(window)
            } else {
                restoreWindow(window, force: true)
            }
            // 2) read, show in the notch, close or hold
            for banner in banners { handle(banner) }
        }
        reconcileHeld(live: live)
        let summary = String(
            format: "windows %d, banner windows %d, banners %d, %.0f ms",
            windows.count, dialogs, visible, Date().timeIntervalSince(started) * 1000)
        state.withLock {
            $0.scanCount += 1
            $0.lastScan = summary
        }
        return visible
    }

    /// Diagnostics: size of each window that holds banners (logged when it changes), to tell banner
    /// windows from the Notification Center panel.
    private func noteWindowShape(_ window: AXElement, banners: Int) {
        let size = window.size ?? .zero
        let shape = String(format: "%.0fx%.0f/%d", size.width, size.height, banners)
        let changed = state.withLock { s -> Bool in
            guard s.lastWindowShape != shape else { return false }
            s.lastWindowShape = shape
            return true
        }
        if changed { log.note("window \(shape) (w×h/banners)") }
    }

    // MARK: Window off-screen / on-screen

    private func moveOffscreen(_ window: AXElement) {
        guard let p = window.position, p.x < 5000 else { return }  // already off-screen
        state.withLock {
            $0.originalWindowPosition = p; $0.lastBannerSeen = Date()
        }
        window.position = Self.offscreen
    }

    private func restoreWindow(_ window: AXElement, force: Bool = false) {
        guard let p = window.position, p.x >= 5000 else { return }
        let (original, lastSeen) = state.withLock { ($0.originalWindowPosition, $0.lastBannerSeen) }
        if !force, Date().timeIntervalSince(lastSeen) < Self.restoreGrace { return }
        window.position = original
    }

    // MARK: AX observer: macOS reports new Notification Center windows right away

    private func ensureObserver(pid: pid_t) {
        let isNew = state.withLock { s -> Bool in
            guard s.observedPID != pid else { return false }
            s.observedPID = pid
            return true
        }
        guard isNew else { return }
        let thread = Thread { [self] in
            // the source lives as long as the app, so an unretained pointer is safe
            let refcon = Unmanaged.passUnretained(self).toOpaque()
            var observer: AXObserver?
            let callback: AXObserverCallback = { _, _, _, refcon in
                guard let refcon else { return }
                Unmanaged<BannerSource>.fromOpaque(refcon).takeUnretainedValue().burst()
            }
            guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }
            // Only window creation: kAXCreatedNotification fires constantly for widgets. A banner landing in an
            // existing window is caught by polling, which is fast then (the window only exists with banners
            // or during the grace period after them).
            AXObserverAddNotification(observer, AXUIElementCreateApplication(pid), kAXWindowCreatedNotification as CFString, refcon)
            CFRunLoopAddSource(CFRunLoopGetCurrent(), AXObserverGetRunLoopSource(observer), .defaultMode)
            CFRunLoopRun()
        }
        thread.name = "notchping.ax-observer"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    /// While a banner is on screen, scan every few ms: the sooner it is hidden, the less it is seen.
    private func burst() {
        let alreadyRunning = state.withLock { s -> Bool in
            defer { s.bursting = true }
            return s.bursting
        }
        guard !alreadyRunning else { return }
        defer { state.withLock { $0.bursting = false } }

        let pid = state.withLock { $0.observedPID }
        let start = Date()
        var quietSince: Date?
        while Date().timeIntervalSince(start) < 2.0 {
            let visible = scan(pid: pid)
            if visible > 0 {
                quietSince = nil
                noteActivity()
                queue.async { [weak self] in self?.adjustPace() }  // the fallback goes fast for a while
            } else {
                let q = quietSince ?? Date()
                quietSince = q
                if Date().timeIntervalSince(q) > 0.35, Date().timeIntervalSince(start) > 0.5 { break }
            }
            Thread.sleep(forTimeInterval: 0.004)
        }
    }

    // MARK: Banners

    private struct BannerText {
        let payload: NotificationPayload
        let signature: String
    }

    private static func read(_ banner: AXElement) -> BannerText? {
        var fields: [String: String] = [:]
        for child in banner.children {
            if let id = child.identifier { fields[id] = child.value ?? "" }
        }
        guard
            let parsed = BannerParser.parse(
                title: fields["title"] ?? "", subtitle: fields["subtitle"] ?? "",
                body: fields["body"] ?? "", description: banner.axDescription ?? "")
        else { return nil }
        return BannerText(payload: parsed.payload, signature: parsed.signature)
    }

    private func handle(_ banner: AXElement) {
        guard let id = banner.identifier else { return }
        let (already, held) = state.withLock { ($0.seen[id] != nil, $0.hold[id]) }
        // a handled banner matters again only if it is held and its text changed
        // (an active conversation can update the same banner instead of creating a new one)
        if already && held == nil { return }
        guard let text = Self.read(banner) else { return }  // text not loaded yet: next scan

        if let held, already {
            guard held.signature != text.signature else { return }
            state.withLock { $0.hold.updateSignature(id, text.signature) }
            log.note("\(id.prefix(6)) text changed → new notification")
            continuation.yield(.notification(text.payload, banner: BannerInfo(id: id, actions: held.buttons, canReply: held.canReply)))
            return
        }
        let first = state.withLock { s -> Bool in
            guard s.seen[id] == nil else { return false }  // another thread took it
            s.seen[id] = Date()
            return true
        }
        guard first else { return }

        // calls, permission prompts…: left to the system so they keep working
        if Self.isInteractive(banner) {
            state.withLock { _ = $0.interactiveIDs.insert(id) }
            continuation.yield(.leftNative(text.payload))
            return
        }

        // banners with buttons (Reply, Snooze…): kept alive off-screen to use them from the notch
        let actions = banner.customActions.map(\.label)
        let canReply = actions.contains(where: BannerVocabulary.isReply) || ReplySender.textField(in: banner) != nil
        let extras = BannerVocabulary.extraButtons(actions)
        if hideNative, canReply || !extras.isEmpty {
            let buttons = canReply ? [] : Array(extras.prefix(3))
            state.withLock { $0.hold.hold(id, signature: text.signature, canReply: canReply, buttons: buttons) }
            log.note("\(id.prefix(6)) new, held (reply=\(canReply), buttons=\(buttons.count))")
            // show it first; opening the reply field (waits up to ~1 s) runs apart
            continuation.yield(.notification(text.payload, banner: BannerInfo(id: id, actions: buttons, canReply: canReply)))
            // The reply field is opened only when the user presses Reply in the notch (`prepareReply`): open,
            // it would keep the banner alive (ADR 0003) but take the keyboard from the app in use (ADR 0010).
            return
        }

        log.note("\(id.prefix(6)) new, no buttons\(hideNative ? ", closed" : "")")
        if hideNative { Self.close(banner) }
        continuation.yield(.notification(text.payload, banner: nil))
    }

    /// Is there an interactive banner (call…) on screen that must not be hidden?
    private func containsInteractive(_ banners: [AXElement]) -> Bool {
        banners.contains { banner in
            if let id = banner.identifier {
                let (interactive, handled) = state.withLock { ($0.interactiveIDs.contains(id), $0.seen[id] != nil) }
                if interactive { return true }
                if handled { return false }
            }
            return Self.isInteractive(banner)
        }
    }

    private static func isInteractive(_ banner: AXElement) -> Bool {
        if banner.actionNames.contains(where: BannerVocabulary.isInteractive) { return true }
        return banner.first(maxDepth: 5) { e in
            e.role == kAXButtonRole && [e.title, e.axDescription].contains { $0.map(BannerVocabulary.isInteractive) ?? false }
        } != nil
    }

    /// Performs the banner's "Close" action (named in the system language).
    private static func close(_ banner: AXElement) {
        let custom = banner.actionNames.filter { $0.hasPrefix("Name:") }
        if let pick = custom.first(where: { BannerVocabulary.matches($0, BannerVocabulary.close) }) ?? custom.last {
            banner.perform(pick)
        }
    }

    private func reconcileHeld(live: Set<String>) {
        let outcome = state.withLock { s -> HoldTracker.Outcome in
            let out = s.hold.reconcile(live: live)
            for g in out.gone {
                s.heldLog.append(String(format: "%@ lived %.1f s", String(g.id.prefix(6)), g.lived))
            }
            if s.heldLog.count > 20 { s.heldLog.removeFirst(s.heldLog.count - 20) }
            return out
        }
        for g in outcome.gone { continuation.yield(.bannerGone(id: g.id)) }
        for id in outcome.expired {
            queue.async { [weak self] in self?.findBanner(id: id).map(Self.close) }
            continuation.yield(.bannerGone(id: id))
        }
    }

    private func findBanner(id: String) -> AXElement? {
        let pid = state.withLock { $0.observedPID }
        guard pid != 0 else { return nil }
        for window in bannerWindows(pid: pid) {
            if let banner = Self.banners(in: window).first(where: { $0.identifier == id }) { return banner }
        }
        return nil
    }

    // MARK: NativeActionPerforming

    func setPinned(_ ids: Set<String>) { state.withLock { $0.hold.pinned = ids } }

    func perform(bannerID: String, label: String) async -> Bool {
        await withCheckedContinuation { done in
            queue.async { [self] in
                guard let banner = findBanner(id: bannerID),
                    let action = banner.customActions.first(where: { $0.label == label })
                else { return done.resume(returning: false) }
                done.resume(returning: banner.perform(action.raw).countsAsSuccess)
            }
        }
    }

    func prepareReply(bannerID: String) async -> Bool {
        await withCheckedContinuation { done in
            ioQueue.async { [self] in
                guard let banner = findBanner(id: bannerID) else { return done.resume(returning: false) }
                let opened = ReplySender.openField(in: banner) != nil
                log.note("\(bannerID.prefix(6)) reply field \(opened ? "open" : "did not open")")
                done.resume(returning: opened)
            }
        }
    }

    func reply(bannerID: String, text: String) async throws(ReplyError) {
        let result: Result<Void, ReplyError> = await withCheckedContinuation { done in
            queue.async { [self] in
                guard let banner = findBanner(id: bannerID) else { return done.resume(returning: .failure(.bannerClosed)) }
                do throws(ReplyError) {
                    try ReplySender(log: log).send(text, banner: banner, bannerID: bannerID)
                    done.resume(returning: .success(()))
                } catch {
                    done.resume(returning: .failure(error))
                }
            }
        }
        try result.get()
    }

    func release(bannerID: String) {
        guard state.withLock({ $0.hold.release(bannerID) }) else { return }
        queue.async { [weak self] in self?.findBanner(id: bannerID).map(Self.close) }
    }
}
