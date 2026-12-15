import XCTest
@testable import TodoApp

final class StubTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private let handler: @Sendable (URLRequest) throws -> (Data, URLResponse)

    var requests: [URLRequest] {
        lock.withLock { recorded }
    }

    init(handler: @escaping @Sendable (URLRequest) throws -> (Data, URLResponse)) {
        self.handler = handler
    }

    /// `status`/`body` answer every request except `GET /groups`, which gets `groupsStatus`/`groupsBody`.
    convenience init(status: Int, body: String, groupsStatus: Int = 200, groupsBody: String = "[]") {
        self.init { request in
            let isGroups = request.httpMethod == "GET" && request.url?.path == "/groups"
            let response = HTTPURLResponse(url: request.url!, statusCode: isGroups ? groupsStatus : status, httpVersion: nil, headerFields: nil)!
            return (Data((isGroups ? groupsBody : body).utf8), response)
        }
    }

    convenience init(error: Error) {
        self.init { _ in throw error }
    }

    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        lock.withLock { recorded.append(request) }
        return try handler(request)
    }
}
