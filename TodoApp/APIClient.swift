import Foundation

protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPTransport {
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try await data(for: request, delegate: nil)
    }
}

enum APIError: Error, Equatable {
    case serverUnreachable
}

struct APIClient: Sendable {
    let baseURL: URL
    private let transport: any HTTPTransport

    init(baseURL: URL, transport: any HTTPTransport = URLSession.shared) {
        self.baseURL = baseURL
        self.transport = transport
    }

    func listTodosRequest() -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "todos"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    func fetchTodos() async throws -> [Todo] {
        do {
            let (data, response) = try await transport.data(for: listTodosRequest())
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw APIError.serverUnreachable
            }
            return try JSONDecoder().decode([Todo].self, from: data)
        } catch {
            throw APIError.serverUnreachable
        }
    }
}
