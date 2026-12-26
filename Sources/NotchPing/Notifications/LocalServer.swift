import Foundation
import Network
import NotchPingCore
import os

/// Tiny HTTP server on loopback only, so scripts and the `notch` CLI can send notifications.
///
///     POST /notify   {"title": "…", "body": "…", "app": "…", "icon": "sf.symbol", "duration": 5}
///     GET  /status   diagnostics (counters and timings, never notification text)
///     GET  /health   no token needed
///
/// Every request except /health needs `Authorization: Bearer <token>` (see `AuthToken`). Requests from
/// browsers (`Origin` header) or to a non-loopback `Host` are rejected.
final class LocalServer: NotificationSource, @unchecked Sendable {
    // @unchecked: `listener` is only touched on `queue`.

    let events: AsyncStream<SourceEvent>
    private let continuation: AsyncStream<SourceEvent>.Continuation
    private let port: NWEndpoint.Port
    private let guardian: RequestGuard
    private let queue = DispatchQueue(label: "notchping.server")
    private var listener: NWListener?
    private let maxRequestSize = 64 * 1024
    /// Diagnostics JSON for GET /status.
    let statusProvider: @Sendable () async -> Data

    init?(port: UInt16, token: String, statusProvider: @escaping @Sendable () async -> Data) {
        guard let p = NWEndpoint.Port(rawValue: port) else { return nil }
        self.port = p
        self.guardian = RequestGuard(token: token, port: port)
        self.statusProvider = statusProvider
        (events, continuation) = AsyncStream.makeStream(of: SourceEvent.self)
    }

    func start() {
        queue.async { [self] in
            do {
                let params = NWParameters.tcp
                params.requiredInterfaceType = .loopback
                params.acceptLocalOnly = true
                let listener = try NWListener(using: params, on: port)
                listener.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
                listener.stateUpdateHandler = { [weak self, port] state in
                    switch state {
                    case .ready:
                        Logger.server.info("listening on 127.0.0.1:\(port.rawValue)")
                        self?.continuation.yield(.status(.active))
                    case .failed(let error):
                        Logger.server.error("server failed: \(error.localizedDescription, privacy: .public)")
                        self?.continuation.yield(.status(.unavailable))
                    default: break
                    }
                }
                listener.start(queue: queue)
                self.listener = listener
            } catch {
                Logger.server.error("cannot open port \(self.port.rawValue): \(error.localizedDescription, privacy: .public)")
                continuation.yield(.status(.unavailable))
            }
        }
    }

    func stop() {
        queue.async { [self] in
            listener?.cancel()
            listener = nil
            continuation.finish()
        }
    }

    // MARK: Connections

    private func handle(_ conn: NWConnection) {
        conn.start(queue: queue)
        receive(conn, buffer: Data())
    }

    private func receive(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if buffer.count > self.maxRequestSize { return self.respond(conn, status: 413, text: "too large") }
            if error != nil { return conn.cancel() }
            if let request = HTTPRequest(buffer) { return self.route(request, on: conn) }
            if isComplete { return conn.cancel() }
            self.receive(conn, buffer: buffer)
        }
    }

    private func route(_ req: HTTPRequest, on conn: NWConnection) {
        switch guardian.check(req) {
        case .forbidden: return respond(conn, status: 403, text: "forbidden")
        case .unauthorized:
            return respond(conn, status: 401, text: "missing or wrong token (see ~/Library/Application Support/NotchPing/token)")
        case .allowed: break
        }

        switch (req.method, req.path) {
        case ("GET", "/health"):
            respond(conn, status: 200, text: "ok")
        case ("GET", "/status"):
            let provider = statusProvider
            Task { [weak self] in
                let body = await provider()
                guard let self else { return }
                self.queue.async { self.respond(conn, status: 200, body: body, contentType: "application/json") }
            }
        case ("POST", "/notify"):
            guard let payload = try? JSONDecoder().decode(NotificationPayload.self, from: req.body),
                !payload.title.trimmingCharacters(in: .whitespaces).isEmpty
            else {
                return respond(conn, status: 400, text: "bad payload")
            }
            continuation.yield(.notification(payload.clamped, banner: nil))
            respond(conn, status: 200, text: "ok")
        default:
            respond(conn, status: 404, text: "not found")
        }
    }

    private func respond(_ conn: NWConnection, status: Int, text: String) {
        respond(conn, status: status, body: Data(text.utf8), contentType: "text/plain; charset=utf-8")
    }

    private func respond(_ conn: NWConnection, status: Int, body: Data, contentType: String) {
        let reasons = [200: "OK", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 413: "Payload Too Large"]
        let head =
            "HTTP/1.1 \(status) \(reasons[status] ?? "OK")\r\nContent-Type: \(contentType)\r\n"
            + "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n"
        conn.send(content: Data(head.utf8) + body, completion: .contentProcessed { _ in conn.cancel() })
    }
}
