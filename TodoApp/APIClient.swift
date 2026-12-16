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

    func createTodoRequest(title: String, groupId: Int? = nil) -> URLRequest {
        createRequest(path: "todos", body: CreateTodoBody(title: title, groupId: groupId))
    }

    func createTodo(title: String, groupId: Int? = nil) async throws -> Todo {
        try await create(createTodoRequest(title: title, groupId: groupId), rejectedStatuses: [400])
    }

    func createGroupRequest(name: String) -> URLRequest {
        createRequest(path: "groups", body: CreateGroupBody(name: name))
    }

    func createGroup(name: String) async throws -> TodoGroup {
        try await create(createGroupRequest(name: name), rejectedStatuses: [400, 409])
    }

    private func createRequest(path: String, body: some Encodable) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        request.httpBody = try? encoder.encode(body)
        return request
    }

    /// `201` decodes the created item, `rejectedStatuses` carry the API's message, anything else is unreachable.
    private func create<Created: Decodable>(_ request: URLRequest, rejectedStatuses: Set<Int>) async throws -> Created {
        let (data, status) = try await send(request)
        if status == 201, let created = try? JSONDecoder().decode(Created.self, from: data) {
            return created
        }
        if rejectedStatuses.contains(status), let body = try? JSONDecoder().decode(ErrorBody.self, from: data) {
            throw APIError.rejected(body.error)
        }
        throw APIError.serverUnreachable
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

private struct CreateTodoBody: Encodable {
    let title: String
    /// Left out of the JSON when nil.
    let groupId: Int?
}

private struct CreateGroupBody: Encodable {
    let name: String
}

private struct ErrorBody: Decodable {
    let error: String
}
