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
        jsonRequest(method: "POST", path: "todos", body: CreateTodoBody(title: title, groupId: groupId))
    }

    func createTodo(title: String, groupId: Int? = nil) async throws -> Todo {
        try await sendForItem(createTodoRequest(title: title, groupId: groupId), successStatus: 201, rejectedStatuses: [400])
    }

    func createGroupRequest(name: String) -> URLRequest {
        jsonRequest(method: "POST", path: "groups", body: GroupNameBody(name: name))
    }

    func createGroup(name: String) async throws -> TodoGroup {
        try await sendForItem(createGroupRequest(name: name), successStatus: 201, rejectedStatuses: [400, 409])
    }

    func editTodoRequest(id: Int, title: String) -> URLRequest {
        jsonRequest(method: "PATCH", path: "todos/\(id)", body: EditTodoBody(title: title))
    }

    func editTodo(id: Int, title: String) async throws -> Todo {
        try await sendForSameItem(editTodoRequest(id: id, title: title), id: id, rejectedStatuses: [400, 409])
    }

    func renameGroupRequest(id: Int, name: String) -> URLRequest {
        jsonRequest(method: "PATCH", path: "groups/\(id)", body: GroupNameBody(name: name))
    }

    func renameGroup(id: Int, name: String) async throws -> TodoGroup {
        try await sendForSameItem(renameGroupRequest(id: id, name: name), id: id, rejectedStatuses: [400, 409])
    }

    func deleteTodoRequest(id: Int) -> URLRequest {
        deleteRequest(path: "todos/\(id)")
    }

    func deleteTodo(id: Int) async throws -> Todo {
        try await sendForSameItem(deleteTodoRequest(id: id), id: id)
    }

    func deleteGroupRequest(id: Int) -> URLRequest {
        deleteRequest(path: "groups/\(id)")
    }

    func deleteGroup(id: Int) async throws -> TodoGroup {
        try await sendForSameItem(deleteGroupRequest(id: id), id: id)
    }

    private func deleteRequest(path: String) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = "DELETE"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    /// A `200` for another item than `id` is unreachable.
    private func sendForSameItem<Item: Decodable & Identifiable>(
        _ request: URLRequest, id: Item.ID, rejectedStatuses: Set<Int> = []
    ) async throws -> Item {
        let item: Item = try await sendForItem(request, successStatus: 200, rejectedStatuses: rejectedStatuses)
        guard item.id == id else { throw APIError.serverUnreachable }
        return item
    }

    private func jsonRequest(method: String, path: String, body: some Encodable) -> URLRequest {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        request.httpBody = try? encoder.encode(body)
        return request
    }

    /// `successStatus` decodes the item, `rejectedStatuses` carry the API's message, anything else is unreachable.
    private func sendForItem<Item: Decodable>(
        _ request: URLRequest, successStatus: Int, rejectedStatuses: Set<Int>
    ) async throws -> Item {
        let (data, status) = try await send(request)
        if status == successStatus, let item = try? JSONDecoder().decode(Item.self, from: data) {
            return item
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
        try await sendForSameItem(completeTodoRequest(id: id), id: id)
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

private struct EditTodoBody: Encodable {
    let title: String
}

private struct GroupNameBody: Encodable {
    let name: String
}

private struct ErrorBody: Decodable {
    let error: String
}
