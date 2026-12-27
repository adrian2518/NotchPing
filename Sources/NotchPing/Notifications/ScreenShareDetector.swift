import CoreGraphics
import Foundation
import os

/// Whether others can see the screen: it is being captured (Teams, Meet, Zoom, QuickTime…) or mirrored.
///
/// Uses the same two signals as macOS's own Notification Center, which mutes its banners while the display is
/// shared or mirrored (ADR 0011): WindowServer's "screen watcher" flag and the display mirror set. Needs no
/// permissions.
@MainActor
final class ScreenShareDetector {
    enum Reading: String, Sendable {
        case none
        /// Some process is capturing the screen.
        case sharing
        /// A display mirrors another one (AirPlay, projector).
        case mirroring
    }

    var onChange: ((Reading) -> Void)?

    private(set) var reading: Reading = .none
    private var timer: Timer?
    private var offTask: Task<Void, Never>?

    func start() {
        if Self.isScreenWatcherPresent == nil { Logger.app.error("screen sharing: SkyLight symbol missing, only mirroring is detected") }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer?.tolerance = 0.3
        poll()
    }

    private func poll() {
        let now = Self.read()
        if now != .none {
            offTask?.cancel()
            offTask = nil
            if now != reading { publish(now) }
        } else if reading != .none, offTask == nil {
            // switching what is shared stops and restarts the capture: wait before considering the share over
            offTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled, let self else { return }
                self.offTask = nil
                self.publish(.none)
            }
        }
    }

    private func publish(_ new: Reading) {
        Logger.app.info("screen sharing: \(self.reading.rawValue, privacy: .public) → \(new.rawValue, privacy: .public)")
        reading = new
        onChange?(new)
    }

    private static func read() -> Reading {
        if isScreenWatcherPresent?() == true { return .sharing }
        return displays().contains { CGDisplayIsInMirrorSet($0) != 0 } ? .mirroring : .none
    }

    private static func displays() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetActiveDisplayList(count, &ids, &count) == .success else { return [] }
        return Array(ids.prefix(Int(count)))
    }

    // MARK: SkyLight

    /// Private WindowServer call that Notification Center links (as `CGSIsScreenWatcherPresent`). Resolved at run
    /// time so a future macOS without it degrades to mirroring-only detection instead of failing to launch.
    private static let isScreenWatcherPresent: (@convention(c) () -> Bool)? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY) else { return nil }
        for name in ["SLSIsScreenWatcherPresent", "CGSIsScreenWatcherPresent"] {
            if let symbol = dlsym(handle, name) { return unsafeBitCast(symbol, to: (@convention(c) () -> Bool).self) }
        }
        return nil
    }()
}

extension ScreenShareDetector.Reading {
    /// Lowercase fragment for the menu bar status line.
    var statusLabel: String {
        switch self {
        case .none: return ""
        case .sharing: return String(localized: "sharing the screen")
        case .mirroring: return String(localized: "mirroring the screen")
        }
    }
}
