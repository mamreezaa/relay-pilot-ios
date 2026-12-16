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
    /// API order (oldest first). Set just before `state` becomes `.loaded`.
    private(set) var groups: [TodoGroup] = []
    var draft: String = "" {
        didSet { if draft != oldValue { addError = nil } }
    }
    /// In-memory only; never persisted. Filtering is local and makes no API call.
    var searchText: String = ""
    private(set) var addError: String? = nil
    private(set) var isAdding = false
    var newGroupName: String = "" {
        didSet { if newGroupName != oldValue { groupError = nil } }
    }
    private(set) var groupError: String? = nil
    private(set) var isCreatingGroup = false
    /// The group new tasks go into; nil is 'No group'. In-memory only.
    var selectedGroupID: Int? = nil
    private(set) var completingIDs: Set<Int> = []
    private let client: APIClient
    private var hasLoaded = false

    var listContent: TodoListContent? {
        guard case .loaded(let todos) = state else { return nil }
        return TodoSearch.content(todos, query: searchText)
    }

    var groupedContent: GroupedListContent? {
        listContent.map { TodoGrouping.content($0, groups: groups, query: searchText) }
    }

    init(client: APIClient) {
        self.client = client
    }

    func loadOnLaunch() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        // Both requests are always sent and run to completion. A failure shows
        // server-down at once, without waiting for the other request.
        var todos: [Todo]?
        var groups: [TodoGroup]?
        await withTaskGroup(of: LaunchResult.self) { [client] group in
            group.addTask { (try? await client.fetchTodos()).map(LaunchResult.todos) ?? .failed }
            group.addTask { (try? await client.fetchGroups()).map(LaunchResult.groups) ?? .failed }
            for await result in group {
                switch result {
                case .todos(let loaded): todos = loaded
                case .groups(let loaded): groups = loaded
                case .failed: state = .serverDown
                }
            }
        }
        guard let todos, let groups else {
            state = .serverDown
            return
        }
        self.groups = groups
        state = .loaded(todos)
    }

    private enum LaunchResult: Sendable {
        case todos([Todo])
        case groups([TodoGroup])
        case failed
    }

    func add() async {
        guard case .loaded = state else { return }
        let title = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        guard !isAdding else { return }
        isAdding = true
        defer { isAdding = false }
        do {
            let created = try await client.createTodo(title: title, groupId: selectedGroupID)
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

    func createGroup() async {
        guard case .loaded = state else { return }
        guard !isCreatingGroup else { return }
        let name: String
        switch GroupName.check(newGroupName, existing: groups) {
        case .empty:
            return
        case .tooLong:
            groupError = Copy.groupNameLength
            return
        case .duplicate:
            groupError = Copy.groupNameTaken
            return
        case .valid(let trimmed):
            name = trimmed
        }
        isCreatingGroup = true
        defer { isCreatingGroup = false }
        do {
            let created = try await client.createGroup(name: name)
            guard case .loaded = state else { return }
            groups.append(created)
            newGroupName = ""
            groupError = nil
        } catch APIError.rejected(let message) {
            groupError = message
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
