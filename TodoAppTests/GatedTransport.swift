import XCTest
@testable import TodoApp

/// Answers GET immediately (`GET /groups` with `groupsBody`); holds every POST, PATCH and DELETE, and every GET
/// whose path is in `heldGETPaths`, until `release` is called. `onPostArrived` fires for each held request.
final class GatedTransport: HTTPTransport, @unchecked Sendable {
    private typealias Continuation = CheckedContinuation<(Data, URLResponse), Error>
    private let lock = NSLock()
    private var pending: [(request: URLRequest, continuation: Continuation)] = []
    private let listBody: String
    private let groupsBody: String
    private let heldGETPaths: Set<String>
    private let onPostArrived: @Sendable () -> Void
    private var recorded: [URLRequest] = []

    var requests: [URLRequest] { lock.withLock { recorded } }

    init(listBody: String, groupsBody: String = "[]", heldGETPaths: Set<String> = [],
         onPostArrived: @escaping @Sendable () -> Void = {}) {
        self.listBody = listBody
        self.groupsBody = groupsBody
        self.heldGETPaths = heldGETPaths
        self.onPostArrived = onPostArrived
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { recorded.append(request) }
        let held = ["POST", "PATCH", "DELETE"].contains(request.httpMethod) || heldGETPaths.contains(request.url?.path ?? "")
        if !held {
            let body = request.url?.path == "/groups" ? groupsBody : listBody
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        return try await withCheckedThrowingContinuation { continuation in
            lock.withLock { pending.append((request, continuation)) }
            onPostArrived()
        }
    }

    /// True while a request with this URL path is held.
    func isHolding(path: String) -> Bool {
        lock.withLock { pending.contains { $0.request.url?.path == path } }
    }

    /// Resumes the oldest held request.
    func release(status: Int, body: String) {
        release(where: { _ in true }, status: status, body: body)
    }

    /// Resumes the oldest held request whose URL path equals `path`.
    func release(path: String, status: Int, body: String) {
        release(where: { $0.url?.path == path }, status: status, body: body)
    }

    private func release(where match: (URLRequest) -> Bool, status: Int, body: String) {
        let entry = lock.withLock { () -> (request: URLRequest, continuation: Continuation)? in
            guard let index = pending.firstIndex(where: { match($0.request) }) else { return nil }
            return pending.remove(at: index)
        }
        guard let entry else { return }
        let response = HTTPURLResponse(url: entry.request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        entry.continuation.resume(returning: (Data(body.utf8), response))
    }
}
