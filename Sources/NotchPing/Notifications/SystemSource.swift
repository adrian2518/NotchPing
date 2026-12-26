import Foundation
import NotchPingCore
import SQLite3
import os

/// Reads the Notification Center database (read-only) and emits every new notification.
/// Needs Full Disk Access for NotchPing.app.
///
/// Table `record` holds one plist per notification (`req.titl` / `req.subt` / `req.body`) and table `app`
/// the bundle id. Records are deleted when dismissed and `rec_id` can be reused, so "new" is decided by
/// the record's uuid, not its id.
final class SystemNotificationSource: NotificationSource, @unchecked Sendable {
    // @unchecked: all mutable state is confined to `queue`.

    let events: AsyncStream<SourceEvent>
    private let continuation: AsyncStream<SourceEvent>.Continuation
    private let queue = DispatchQueue(label: "notchping.system-source")
    private var timer: DispatchSourceTimer?
    private var seen = Set<Data>()
    private var primed = false
    private var status: SourceStatus = .starting

    private let ownIdentifiers = AppIdentity.all.union([AppIdentity.current])
    private let path = NSHomeDirectory() + "/Library/Group Containers/group.com.apple.usernoted/db2/db"

    init() {
        (events, continuation) = AsyncStream.makeStream(of: SourceEvent.self)
    }

    func stop() {
        queue.async { [self] in
            timer?.cancel()
            continuation.finish()
        }
    }

    func start() {
        let t = DispatchSource.makeTimerSource(queue: queue)
        // The database is the backup (banners come first): every 2.5 s is enough, with tolerance to coalesce wake-ups.
        t.schedule(deadline: .now(), repeating: 2.5, leeway: .milliseconds(500))
        t.setEventHandler { [weak self] in self?.poll() }
        t.resume()
        timer = t
    }

    private func setStatus(_ s: SourceStatus) {
        guard s != status else { return }
        status = s
        if s == .noAccess { Logger.database.notice("no access to the Notification Center database (Full Disk Access)") }
        continuation.yield(.status(s))
    }

    /// Date and size of the database and its WAL at the last read: if unchanged, there is nothing new to read.
    private var lastSignature = ""

    private func fileSignature() -> String {
        [path, path + "-wal"].map { p -> String in
            var st = stat()
            guard stat(p, &st) == 0 else { return "-" }
            return "\(st.st_mtimespec.tv_sec).\(st.st_mtimespec.tv_nsec):\(st.st_size)"
        }.joined(separator: "|")
    }

    private func poll() {
        guard FileManager.default.fileExists(atPath: path) else { return setStatus(.unavailable) }
        // cheap shortcut: if the files did not change, don't open the database
        let signature = fileSignature()
        if signature == lastSignature, status == .active { return }

        var db: OpaquePointer?
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db else {
            sqlite3_close(db)
            return setStatus(.noAccess)
        }
        defer { sqlite3_close(db) }
        sqlite3_busy_timeout(db, 250)

        let sql = """
            SELECT r.rec_id, r.uuid, r.data, a.identifier
            FROM record r LEFT JOIN app a ON a.app_id = r.app_id
            ORDER BY r.rec_id
            """
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return setStatus(.noAccess) }
        defer { sqlite3_finalize(st) }

        var current = Set<Data>()
        var fresh: [NotificationPayload] = []

        while sqlite3_step(st) == SQLITE_ROW {
            let recID = sqlite3_column_int64(st, 0)
            let key: Data
            if let b = sqlite3_column_blob(st, 1), sqlite3_column_bytes(st, 1) > 0 {
                key = Data(bytes: b, count: Int(sqlite3_column_bytes(st, 1)))
            } else {
                key = withUnsafeBytes(of: recID) { Data($0) }
            }
            current.insert(key)
            guard primed, !seen.contains(key) else { continue }

            guard let b = sqlite3_column_blob(st, 2) else { continue }
            let blob = Data(bytes: b, count: Int(sqlite3_column_bytes(st, 2)))
            let identifier = sqlite3_column_text(st, 3).map { String(cString: $0) }
            if let payload = Self.decode(blob, fallbackBundleID: identifier), !ownIdentifiers.contains(payload.bundleId ?? "") {
                fresh.append(payload)
            }
        }

        seen = current
        primed = true
        lastSignature = signature
        setStatus(.active)
        for payload in fresh { continuation.yield(.notification(payload, banner: nil)) }
    }

    private static func decode(_ blob: Data, fallbackBundleID: String?) -> NotificationPayload? {
        guard let plist = try? PropertyListSerialization.propertyList(from: blob, options: [], format: nil) as? [String: Any],
            let req = plist["req"] as? [String: Any]
        else { return nil }

        let bundleID = (plist["app"] as? String) ?? fallbackBundleID
        let title = (req["titl"] as? String) ?? ""
        let subtitle = (req["subt"] as? String) ?? ""
        let body = (req["body"] as? String) ?? ""
        guard !(title.isEmpty && subtitle.isEmpty && body.isEmpty) else { return nil }

        // real title; if missing, the first available text serves as title
        var parts = [subtitle, body].filter { !$0.isEmpty }
        let head = title.isEmpty ? parts.removeFirst() : title
        return NotificationPayload(
            title: head,
            body: parts.isEmpty ? nil : parts.joined(separator: "\n"),
            bundleId: bundleID
        )
    }
}
