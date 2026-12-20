import Foundation

/// One scripted answer of a stub: a response or a failed connection.
enum Reply: Sendable {
    case json(Int, String)
    case failure(URLError.Code)

    func response(to request: URLRequest) throws -> (Data, URLResponse) {
        switch self {
        case .json(let status, let body):
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        case .failure(let code):
            throw URLError(code)
        }
    }
}

extension StubTransport {
    /// `replies` are keyed "METHOD path"; a request without a reply fails like a lost connection.
    convenience init(replies: [String: Reply]) {
        self.init { request in
            let key = "\(request.httpMethod ?? "") \(request.url?.path ?? "")"
            return try (replies[key] ?? .failure(.networkConnectionLost)).response(to: request)
        }
    }
}
