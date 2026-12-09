import XCTest
@testable import TodoApp

/// Answers GET immediately; holds each POST until `release(status:body:)` is called.
final class GatedTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var pending: CheckedContinuation<(Data, URLResponse), Error>?
    private let listBody: String
    private let onPostArrived: @Sendable () -> Void
    private var recorded: [URLRequest] = []

    var requests: [URLRequest] { lock.withLock { recorded } }

    init(listBody: String, onPostArrived: @escaping @Sendable () -> Void) {
        self.listBody = listBody
        self.onPostArrived = onPostArrived
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { recorded.append(request) }
        if request.httpMethod != "POST" {
            return (Data(listBody.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        return try await withCheckedThrowingContinuation { continuation in
            lock.withLock { pending = continuation }
            onPostArrived()
        }
    }

    func release(status: Int, body: String) {
        let continuation = lock.withLock { () -> CheckedContinuation<(Data, URLResponse), Error>? in
            defer { pending = nil }
            return pending
        }
        let url = URL(string: "http://127.0.0.1:5555/todos")!
        continuation?.resume(returning: (Data(body.utf8), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!))
    }
}
