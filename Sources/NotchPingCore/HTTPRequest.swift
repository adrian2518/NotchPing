import Foundation

/// Minimal HTTP/1.1 request parser for the local server.
public struct HTTPRequest: Equatable, Sendable {
    public var method: String
    public var path: String
    /// Header names lowercased.
    public var headers: [String: String]
    public var body: Data

    /// Returns nil while the request is incomplete (or malformed).
    public init?(_ data: Data) {
        guard let range = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        var lines = String(decoding: data[data.startIndex..<range.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count >= 2 else { return nil }

        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        guard length >= 0 else { return nil }
        let body = data[range.upperBound...]
        guard body.count >= length else { return nil }

        method = String(requestLine[0]).uppercased()
        path = String(requestLine[1]).components(separatedBy: "?")[0]
        self.headers = headers
        self.body = Data(body.prefix(length))
    }
}

/// Decides whether a request to the local server is allowed.
public struct RequestGuard: Sendable {
    public enum Verdict: Equatable, Sendable {
        case allowed
        /// 403: sent by a web page, or to an unexpected host (DNS rebinding).
        case forbidden
        /// 401: missing or wrong token.
        case unauthorized
    }

    public let token: String
    public let port: UInt16

    public init(token: String, port: UInt16) {
        self.token = token
        self.port = port
    }

    /// Paths that need no token (they reveal nothing).
    public static let publicPaths: Set<String> = ["/health"]

    public func check(_ request: HTTPRequest) -> Verdict {
        // Browsers always send Origin on cross-site requests: no web page may talk to the server.
        if request.headers["origin"] != nil { return .forbidden }
        // DNS rebinding: a page on evil.com resolved to 127.0.0.1 still sends Host: evil.com.
        if let host = request.headers["host"], !Self.isLoopback(host: host, port: port) { return .forbidden }
        if Self.publicPaths.contains(request.path) { return .allowed }
        guard let auth = request.headers["authorization"], auth.hasPrefix("Bearer ") else { return .unauthorized }
        return Self.constantTimeEquals(String(auth.dropFirst(7)), token) ? .allowed : .unauthorized
    }

    static func isLoopback(host: String, port: UInt16) -> Bool {
        let allowed = ["127.0.0.1", "localhost", "[::1]"]
        return allowed.contains(host) || allowed.contains { host == "\($0):\(port)" }
    }

    static func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count else { return false }
        return zip(x, y).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
