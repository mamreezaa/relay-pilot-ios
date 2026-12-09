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
    case rejected(String)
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

    func createTodoRequest(title: String) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "todos"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        request.httpBody = try? encoder.encode(CreateBody(title: title))
        return request
    }

    func createTodo(title: String) async throws -> Todo {
        let data: Data
        let status: Int
        do {
            let (body, response) = try await transport.data(for: createTodoRequest(title: title))
            guard let http = response as? HTTPURLResponse else { throw APIError.serverUnreachable }
            data = body
            status = http.statusCode
        } catch {
            throw APIError.serverUnreachable
        }
        switch status {
        case 201:
            guard let todo = try? JSONDecoder().decode(Todo.self, from: data) else {
                throw APIError.serverUnreachable
            }
            return todo
        case 400:
            guard let body = try? JSONDecoder().decode(ErrorBody.self, from: data) else {
                throw APIError.serverUnreachable
            }
            throw APIError.rejected(body.error)
        default:
            throw APIError.serverUnreachable
        }
    }
}

private struct CreateBody: Encodable {
    let title: String
}

private struct ErrorBody: Decodable {
    let error: String
}
