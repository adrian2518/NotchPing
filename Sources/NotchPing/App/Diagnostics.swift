import Foundation
import os

extension Logger {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "local.notchping.app"
    static let banners = Logger(subsystem: subsystem, category: "banners")
    static let database = Logger(subsystem: subsystem, category: "database")
    static let server = Logger(subsystem: subsystem, category: "server")
    static let app = Logger(subsystem: subsystem, category: "app")
}

/// Short in-memory log of decisions (never notification text), exposed by the authenticated status
/// endpoint to debug detection timing. Also forwarded to the unified log.
final class DiagnosticsLog: Sendable {
    private let lines = OSAllocatedUnfairLock<[String]>(initialState: [])
    private let capacity: Int
    private let logger: Logger

    init(capacity: Int = 25, logger: Logger) {
        self.capacity = capacity
        self.logger = logger
    }

    func note(_ message: String) {
        logger.debug("\(message, privacy: .public)")
        let stamp = String(format: "%.1f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))
        lines.withLock {
            $0.append("\(stamp) \(message)")
            if $0.count > capacity { $0.removeFirst($0.count - capacity) }
        }
    }

    var entries: [String] { lines.withLock { $0 } }
}
