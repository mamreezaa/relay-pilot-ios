import Foundation
import Observation

@MainActor
@Observable
final class TodoListModel {
    enum State: Equatable {
        case loading
        case loaded([Todo])
        case serverDown
    }

    private(set) var state: State = .loading
    var draft: String = "" {
        didSet { if draft != oldValue { addError = nil } }
    }
    /// In-memory only; never persisted. Filtering is local and makes no API call.
    var searchText: String = ""
    private(set) var addError: String? = nil
    private(set) var isAdding = false
    private(set) var completingIDs: Set<Int> = []
    private let client: APIClient
    private var hasLoaded = false

    var listContent: TodoListContent? {
        guard case .loaded(let todos) = state else { return nil }
        return TodoSearch.content(todos, query: searchText)
    }

    init(client: APIClient) {
        self.client = client
    }

    func loadOnLaunch() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        do {
            state = .loaded(try await client.fetchTodos())
        } catch {
            state = .serverDown
        }
    }

    func add() async {
        guard case .loaded = state else { return }
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        guard !isAdding else { return }
        isAdding = true
        defer { isAdding = false }
        do {
            let created = try await client.createTodo(title: title)
            guard case .loaded(let current) = state else { return }
            state = .loaded(current + [created])
            draft = ""
            addError = nil
        } catch APIError.rejected(let message) {
            addError = message
        } catch {
            state = .serverDown
        }
    }

    func complete(_ id: Int) async {
        guard case .loaded(let todos) = state,
              let todo = todos.first(where: { $0.id == id }),
              !todo.done,
              !completingIDs.contains(id) else { return }
        completingIDs.insert(id)
        defer { completingIDs.remove(id) }
        do {
            let updated = try await client.completeTodo(id: id)
            guard case .loaded(var current) = state,
                  let index = current.firstIndex(where: { $0.id == id }) else { return }
            current[index] = updated
            state = .loaded(current)
        } catch {
            state = .serverDown
        }
    }
}
