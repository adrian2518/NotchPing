import Foundation

/// Shared secret between the app's local server and its clients (the `notch` CLI, scripts).
///
/// Stored in `~/Library/Application Support/NotchPing/token` with mode 0600, so only processes of the
/// same user can read it. Every request except `GET /health` must send `Authorization: Bearer <token>`.
public enum AuthToken {
    public static var defaultURL: URL { NotchPingConfig.supportDirectory.appendingPathComponent("token") }

    /// Reads the token, if the app has created it.
    public static func read(at url: URL = defaultURL) -> String? {
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return token.isEmpty ? nil : token
    }

    /// Returns the existing token, or creates a new random one (256 bits) with mode 0600.
    public static func loadOrCreate(at url: URL = defaultURL) -> String {
        if let token = read(at: url) {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            return token
        }
        var rng = SystemRandomNumberGenerator()  // cryptographically secure on Apple platforms
        let token = (0..<4).map { _ in String(format: "%016llx", rng.next() as UInt64) }.joined()
        FileManager.default.createFile(atPath: url.path, contents: Data(token.utf8), attributes: [.posixPermissions: 0o600])
        return token
    }
}
