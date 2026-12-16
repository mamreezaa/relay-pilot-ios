import Foundation
import Network

/// A tiny HTTP/1.1 server that runs inside the UI-test process and serves canned JSON
/// to the app under test (which reaches it on the same simulator via 127.0.0.1).
///
/// One request per connection: the server reads the headers up to `\r\n\r\n` plus
/// `Content-Length` body bytes, records the request, waits the stubbed `delay`, replies
/// with `Connection: close` and closes the connection. Unstubbed routes get a 404.
///
/// All Network callbacks run on a private serial queue; state shared with the test
/// (routes, recorded requests, listener, open connections) is guarded by `lock`.
final class StubServer: @unchecked Sendable {
    struct Response: Sendable {
        var status: Int
        var body: String
        var delay: TimeInterval = 0
    }

    struct RecordedRequest: Sendable, Equatable {
        let method: String
        let path: String
        let body: Data
    }

    enum StubServerError: Error {
        case alreadyStarted
        case notReady
        case listenerFailed(NWError)
        case noPort
    }

    private static let notFound = Response(status: 404, body: #"{"error":"not found"}"#)

    private let queue = DispatchQueue(label: "pilot.relay.TodoAppUITests.StubServer")
    private let lock = NSLock()

    // Guarded by `lock`.
    private var listener: NWListener?
    private var listenerCancelled: DispatchSemaphore?
    private var listenerError: NWError?
    private var routes: [String: Response] = [
        "GET /groups": Response(status: 200, body: "[]"),
    ]
    private var requests: [RecordedRequest] = []
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    init() {}

    deinit {
        shutdown(waitForListener: false)
    }

    // MARK: - Test API

    /// Starts listening on 127.0.0.1 on an ephemeral port and returns `http://127.0.0.1:<port>`.
    /// Blocks until the listener is ready (5 s timeout).
    func start() throws -> URL {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        let ready = DispatchSemaphore(value: 0)
        let cancelled = DispatchSemaphore(value: 0)

        try lock.withLock {
            guard self.listener == nil else { throw StubServerError.alreadyStarted }
            self.listener = listener
            self.listenerCancelled = cancelled
            self.listenerError = nil
        }

        listener.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                ready.signal()
            case .failed(let error):
                self?.recordListenerError(error)
                ready.signal()
            case .cancelled:
                cancelled.signal()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else {
                connection.cancel()
                return
            }
            self.accept(connection)
        }
        listener.start(queue: queue)

        guard ready.wait(timeout: .now() + 5) == .success else {
            stop()
            throw StubServerError.notReady
        }
        if let error = lock.withLock({ listenerError }) {
            stop()
            throw StubServerError.listenerFailed(error)
        }
        guard let port = listener.port?.rawValue, port != 0,
              let url = URL(string: "http://127.0.0.1:\(port)")
        else {
            stop()
            throw StubServerError.noPort
        }
        return url
    }

    /// Stops listening and closes any open connections. Safe to call more than once.
    func stop() {
        shutdown(waitForListener: true)
    }

    func stub(_ method: String, _ path: String, _ response: Response) {
        lock.withLock { routes[Self.routeKey(method, path)] = response }
    }

    func requestCount(_ method: String, _ path: String) -> Int {
        let key = Self.routeKey(method, path)
        return lock.withLock { requests.filter { Self.routeKey($0.method, $0.path) == key }.count }
    }

    var recordedRequests: [RecordedRequest] {
        lock.withLock { requests }
    }

    /// A URL on 127.0.0.1 whose port was just bound and released, so nothing listens on it.
    static func closedPortURL() throws -> URL {
        let server = StubServer()
        let url = try server.start()
        server.stop()
        return url
    }

    // MARK: - Lifecycle

    private func shutdown(waitForListener: Bool) {
        let (listener, cancelled, open) = lock.withLock {
            () -> (NWListener?, DispatchSemaphore?, [NWConnection]) in
            let result = (self.listener, self.listenerCancelled, Array(self.connections.values))
            self.listener = nil
            self.listenerCancelled = nil
            self.connections = [:]
            return result
        }
        open.forEach { $0.cancel() }
        guard let listener else { return }
        listener.cancel()
        if waitForListener {
            // The port is released once the listener reports `.cancelled` (delivered on `queue`).
            _ = cancelled?.wait(timeout: .now() + 2)
        }
    }

    private func recordListenerError(_ error: NWError) {
        lock.withLock { listenerError = error }
    }

    // MARK: - Connections (run on `queue`)

    private func accept(_ connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        let accepted = lock.withLock { () -> Bool in
            guard listener != nil else { return false }
            connections[id] = connection
            return true
        }
        guard accepted else {
            connection.cancel()
            return
        }
        connection.stateUpdateHandler = { [weak self, weak connection] state in
            switch state {
            case .failed:
                connection?.cancel()
            case .cancelled:
                self?.forget(id)
            default:
                break
            }
        }
        connection.start(queue: queue)
        receive(on: connection, buffer: Data())
    }

    private func forget(_ id: ObjectIdentifier) {
        lock.withLock { _ = connections.removeValue(forKey: id) }
    }

    /// Accumulates bytes until one full request (headers + Content-Length body) is buffered.
    private func receive(on connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) {
            [weak self] content, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }
            var buffer = buffer
            if let content { buffer.append(content) }
            if let request = Self.parseRequest(buffer) {
                self.respond(to: request, on: connection)
            } else if isComplete || error != nil {
                connection.cancel()
            } else {
                self.receive(on: connection, buffer: buffer)
            }
        }
    }

    private func respond(to request: RecordedRequest, on connection: NWConnection) {
        let response = lock.withLock { () -> Response in
            requests.append(request)
            return routes[Self.routeKey(request.method, request.path)] ?? Self.notFound
        }
        if response.delay > 0 {
            // Delay without blocking the queue, so other connections are still served.
            queue.asyncAfter(deadline: .now() + response.delay) {
                Self.send(response, on: connection)
            }
        } else {
            Self.send(response, on: connection)
        }
    }

    private static func send(_ response: Response, on connection: NWConnection) {
        let body = Data(response.body.utf8)
        let head = "HTTP/1.1 \(response.status) \(reasonPhrase(response.status))\r\n"
            + "Content-Type: application/json\r\n"
            + "Content-Length: \(body.count)\r\n"
            + "Connection: close\r\n"
            + "\r\n"
        connection.send(
            content: Data(head.utf8) + body,
            contentContext: .finalMessage,
            isComplete: true,
            completion: .contentProcessed { _ in connection.cancel() }
        )
    }

    // MARK: - HTTP parsing

    /// Returns the request once headers and `Content-Length` body bytes are complete, else nil.
    static func parseRequest(_ data: Data) -> RecordedRequest? {
        guard let headerEnd = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let head = String(decoding: data[data.startIndex..<headerEnd.lowerBound], as: UTF8.self)
        let lines = head.components(separatedBy: "\r\n")

        let requestLine = lines.first?.split(separator: " ") ?? []
        let method = requestLine.count > 0 ? String(requestLine[0]) : ""
        let target = requestLine.count > 1 ? String(requestLine[1]) : ""
        let path = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? ""

        var contentLength = 0
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces)
            guard name.caseInsensitiveCompare("Content-Length") == .orderedSame else { continue }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            contentLength = max(0, Int(value) ?? 0)
        }

        let body = data[headerEnd.upperBound...]
        guard body.count >= contentLength else { return nil }
        return RecordedRequest(method: method, path: path, body: Data(body.prefix(contentLength)))
    }

    private static func routeKey(_ method: String, _ path: String) -> String {
        "\(method.uppercased()) \(path)"
    }

    private static func reasonPhrase(_ status: Int) -> String {
        switch status {
        case 200: "OK"
        case 201: "Created"
        case 204: "No Content"
        case 400: "Bad Request"
        case 404: "Not Found"
        case 409: "Conflict"
        case 500: "Internal Server Error"
        case 503: "Service Unavailable"
        default: "Status \(status)"
        }
    }
}
