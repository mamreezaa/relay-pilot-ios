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
        try await fetchList(listTodosRequest())
    }

    func listGroupsRequest() -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "groups"))
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    func fetchGroups() async throws -> [TodoGroup] {
        try await fetchList(listGroupsRequest())
    }

    private func fetchList<Element: Decodable>(_ request: URLRequest) async throws -> [Element] {
        do {
            let (data, response) = try await transport.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw APIError.serverUnreachable
            }
            return try JSONDecoder().decode([Element].self, from: data)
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
        let (data, status) = try await send(createTodoRequest(title: title))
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

    func completeTodoRequest(id: Int) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: "todos/\(id)/complete"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    func completeTodo(id: Int) async throws -> Todo {
        let (data, status) = try await send(completeTodoRequest(id: id))
        guard status == 200,
              let todo = try? JSONDecoder().decode(Todo.self, from: data),
              todo.id == id else {
            throw APIError.serverUnreachable
        }
        return todo
    }

    private func send(_ request: URLRequest) async throws -> (Data, Int) {
        do {
            let (body, response) = try await transport.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw APIError.serverUnreachable }
            return (body, http.statusCode)
        } catch {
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
