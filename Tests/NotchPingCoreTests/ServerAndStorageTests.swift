import Foundation
import Testing

@testable import NotchPingCore

@Suite struct HTTPRequestTests {
    @Test func parsesHeadersAndBody() throws {
        let raw = "POST /notify?x=1 HTTP/1.1\r\nHost: 127.0.0.1:7878\r\nContent-Length: 4\r\nAuthorization: Bearer abc\r\n\r\nbody"
        let r = try #require(HTTPRequest(Data(raw.utf8)))
        #expect(r.method == "POST")
        #expect(r.path == "/notify")
        #expect(r.headers["authorization"] == "Bearer abc")
        #expect(r.body == Data("body".utf8))
    }

    @Test func incompleteRequestsAreNil() {
        #expect(HTTPRequest(Data("GET / HTTP/1.1\r\nHost: x".utf8)) == nil)
        #expect(HTTPRequest(Data("POST / HTTP/1.1\r\nContent-Length: 10\r\n\r\nabc".utf8)) == nil)
    }
}

@Suite struct RequestGuardTests {
    let guardian = RequestGuard(token: "secret", port: 7878)

    func request(path: String = "/notify", headers: [String: String]) -> HTTPRequest {
        let head = headers.map { "\($0): \($1)" }.joined(separator: "\r\n")
        return HTTPRequest(Data("POST \(path) HTTP/1.1\r\n\(head)\r\n\r\n".utf8))!
    }

    @Test func validToken() {
        #expect(guardian.check(request(headers: ["Host": "127.0.0.1:7878", "Authorization": "Bearer secret"])) == .allowed)
        #expect(guardian.check(request(headers: ["Host": "localhost:7878", "Authorization": "Bearer secret"])) == .allowed)
    }

    @Test func missingOrWrongToken() {
        #expect(guardian.check(request(headers: ["Host": "127.0.0.1:7878"])) == .unauthorized)
        #expect(guardian.check(request(headers: ["Host": "127.0.0.1:7878", "Authorization": "Bearer nope"])) == .unauthorized)
        #expect(guardian.check(request(headers: ["Host": "127.0.0.1:7878", "Authorization": "secret"])) == .unauthorized)
    }

    @Test func browsersAreRejected() {
        #expect(guardian.check(request(headers: ["Origin": "https://example.com", "Authorization": "Bearer secret"])) == .forbidden)
    }

    @Test func dnsRebindingIsRejected() {
        #expect(guardian.check(request(headers: ["Host": "evil.example:7878", "Authorization": "Bearer secret"])) == .forbidden)
    }

    @Test func healthNeedsNoToken() {
        #expect(guardian.check(request(path: "/health", headers: ["Host": "127.0.0.1:7878"])) == .allowed)
    }
}

@Suite struct StorageTests {
    func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("notchping-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func mode(_ url: URL) throws -> Int {
        try #require(FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
    }

    @Test func tokenIsCreatedOncePrivately() throws {
        let file = try tempDir().appendingPathComponent("token")
        let a = AuthToken.loadOrCreate(at: file)
        #expect(a.count == 64)
        #expect(AuthToken.loadOrCreate(at: file) == a)
        #expect(try mode(file) == 0o600)
    }

    @Test func historyRoundTripPrivacyAndLimits() throws {
        let store = HistoryStore(file: try tempDir().appendingPathComponent("history.json"))
        let now = Date()
        var items = (0..<60).map { StoredItem(title: "t\($0)", body: "", app: "", bundleID: "", date: now, read: false, symbol: nil) }
        items.append(StoredItem(title: "old", body: "", app: "", bundleID: "", date: now - 4 * 24 * 3600, read: true, symbol: nil))
        store.save(items, now: now)
        #expect(try mode(store.file) == 0o600)
        let loaded = store.load(now: now)
        #expect(loaded.count == HistoryStore.maxItems)
        #expect(!loaded.contains { $0.title == "old" })
        store.delete()
        #expect(store.load().isEmpty)
    }
}

@Suite struct PreferencesMigrationTests {
    func suite() -> UserDefaults {
        let name = "notchping-tests-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func copiesLegacyPreferencesOnce() {
        let old = suite(), new = suite()
        old.set("privacy", forKey: "manualMode")
        old.set(["com.example": "muteAlways"], forKey: "rules")
        let first = PreferencesMigration.migrate(from: old, to: new, keys: ["manualMode", "rules", "saveHistory"])
        #expect(Set(first) == ["manualMode", "rules"])
        #expect(new.string(forKey: "manualMode") == "privacy")
        old.set("paused", forKey: "manualMode")
        let second = PreferencesMigration.migrate(from: old, to: new, keys: ["manualMode"])
        #expect(second.isEmpty)
        #expect(new.string(forKey: "manualMode") == "privacy")
    }

    @Test func neverOverwritesExistingPreferences() {
        let old = suite(), new = suite()
        old.set("privacy", forKey: "manualMode")
        new.set("silent", forKey: "manualMode")
        let copied = PreferencesMigration.migrate(from: old, to: new, keys: ["manualMode"])
        #expect(copied.isEmpty)
        #expect(new.string(forKey: "manualMode") == "silent")
    }
}
