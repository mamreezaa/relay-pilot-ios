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
    private(set) var deletingTodoIDs: Set<Int> = []
    private var deletingGroupIDs: Set<Int> = []
    /// Groups deleted since the launch; the API never uses an id again.
    private var deletedGroupIDs: Set<Int> = []
    private var openGroupQuestion: GroupQuestion?
    /// The one open edit, in-memory only. It stays open while its row is hidden by a search.
    private(set) var edit: ItemEdit?
    private(set) var isSavingEdit = false
    /// True from `startEdit` until the field took the focus, so a row that comes back does not take it again.
    private(set) var editWantsFocus = false
    private let client: APIClient
    private var hasLoaded = false

    var listContent: TodoListContent? {
        guard case .loaded(let todos) = state else { return nil }
        return TodoSearch.content(todos, query: searchText)
    }

    var groupedContent: GroupedListContent? {
        listContent.map { TodoGrouping.content($0, groups: groups, query: searchText) }
    }

    /// Counts every loaded task, also those hidden by a search.
    var progress: TaskProgress? {
        guard case .loaded(let todos) = state else { return nil }
        return TaskProgress(todos)
    }

    /// Server-down replaces the whole screen, so it closes the question too.
    var groupQuestion: GroupQuestion? {
        guard case .loaded = state else { return nil }
        return openGroupQuestion
    }

    /// The text of the open field. Typing hides the message; during a save nothing changes.
    var editText: String {
        get { edit?.text ?? "" }
        set {
            guard var edit, !isSavingEdit, newValue != edit.text else { return }
            edit.text = newValue
            edit.error = nil
            self.edit = edit
        }
    }

    /// Does not depend on `isSavingEdit`: nothing on screen changes during a save.
    var canSaveEdit: Bool {
        edit?.trimmedText.isEmpty == false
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
            // The group may have been deleted meanwhile, and this task with it.
            if created.groupId.map(deletedGroupIDs.contains) != true {
                state = .loaded(current + [created])
            }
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
              !completingIDs.contains(id),
              !isBeingDeleted(.todo(id)) else { return }
        completingIDs.insert(id)
        defer { completingIDs.remove(id) }
        do {
            let updated = try await client.completeTodo(id: id)
            guard case .loaded(var current) = state,
                  let index = current.firstIndex(where: { $0.id == id }) else { return }
            // Only `done`: the answer may hold a title from before an edit.
            current[index].done = updated.done
            state = .loaded(current)
        } catch {
            state = .serverDown
        }
    }

    /// Not optimistic: the task stays in the list until the API's `200`.
    func deleteTodo(_ id: Int) async {
        guard case .loaded(let todos) = state,
              todos.contains(where: { $0.id == id }),
              !isBusy(.todo(id)) else { return }
        deletingTodoIDs.insert(id)
        defer { deletingTodoIDs.remove(id) }
        do {
            _ = try await client.deleteTodo(id: id)
            // Other actions may have changed the list meanwhile: find the task again.
            guard case .loaded(var current) = state else { return }
            current.removeAll { $0.id == id }
            state = .loaded(current)
            closeEditOfDeletedItem()
        } catch {
            state = .serverDown
        }
    }

    /// Opens the question when the group has tasks; an empty group is deleted at once.
    func requestGroupDelete(_ id: Int) async {
        guard case .loaded(let todos) = state,
              let group = groups.first(where: { $0.id == id }),
              !isBusy(.group(id)) else { return }
        let taskCount = todos.count { $0.groupId == id }
        if taskCount == 0 {
            await deleteGroup(id)
        } else {
            openGroupQuestion = GroupQuestion(groupID: id, name: group.name, taskCount: taskCount)
        }
    }

    func cancelGroupDelete() {
        openGroupQuestion = nil
    }

    /// Takes the question, because the alert may close, and so clear it here, before its button's action runs.
    func confirmGroupDelete(_ question: GroupQuestion) async {
        openGroupQuestion = nil
        await deleteGroup(question.groupID)
    }

    /// Not optimistic: the group and its tasks stay until the API's `200`.
    private func deleteGroup(_ id: Int) async {
        guard currentText(of: .group(id)) != nil, !isBusy(.group(id)) else { return }
        deletingGroupIDs.insert(id)
        defer { deletingGroupIDs.remove(id) }
        do {
            _ = try await client.deleteGroup(id: id)
            // Other actions may have changed the list meanwhile: take out what is in the group now.
            guard case .loaded(var current) = state else { return }
            current.removeAll { $0.groupId == id }
            groups.removeAll { $0.id == id }
            state = .loaded(current)
            deletedGroupIDs.insert(id)
            if selectedGroupID == id { selectedGroupID = nil }
            closeEditOfDeletedItem()
        } catch {
            state = .serverDown
        }
    }

    func startEdit(_ target: EditTarget) {
        guard !isSavingEdit, !isBeingDeleted(target), let text = currentText(of: target) else { return }
        edit = ItemEdit(target: target, text: text, error: nil)
        editWantsFocus = true
    }

    func cancelEdit() {
        guard case .loaded = state, !isSavingEdit, let edit, !isBeingDeleted(edit.target) else { return }
        closeEdit()
    }

    func editDidTakeFocus() {
        editWantsFocus = false
    }

    func saveEdit() async {
        guard !isSavingEdit, canSaveEdit, let edit, !isBeingDeleted(edit.target),
              let current = currentText(of: edit.target) else { return }
        let text = edit.trimmedText
        guard text != current else {
            closeEdit()
            return
        }
        if case .group(let id) = edit.target {
            switch GroupName.check(text, existing: groups.filter { $0.id != id }) {
            case .tooLong:
                self.edit?.error = Copy.groupNameLength
                return
            case .duplicate:
                self.edit?.error = Copy.groupNameTaken
                return
            case .empty, .valid:
                break
            }
        }
        isSavingEdit = true
        defer { isSavingEdit = false }
        do {
            // Other actions may have changed the lists meanwhile: find the item again, change only its text.
            switch edit.target {
            case .todo(let id):
                let saved = try await client.editTodo(id: id, title: text)
                guard case .loaded(var todos) = state,
                      let index = todos.firstIndex(where: { $0.id == id }) else { return }
                todos[index].title = saved.title
                state = .loaded(todos)
            case .group(let id):
                let saved = try await client.renameGroup(id: id, name: text)
                guard case .loaded = state,
                      let index = groups.firstIndex(where: { $0.id == id }) else { return }
                groups[index].name = saved.name
            }
            closeEdit()
        } catch APIError.rejected(let message) {
            self.edit?.error = message
        } catch {
            state = .serverDown
        }
    }

    /// The item waits for the answer to its delete, or to that of its group: it can't be completed or edited.
    private func isBeingDeleted(_ target: EditTarget) -> Bool {
        switch target {
        case .todo(let id):
            return deletingTodoIDs.contains(id)
                || loadedTodos.contains { $0.id == id && $0.groupId.map(deletingGroupIDs.contains) == true }
        case .group(let id):
            return deletingGroupIDs.contains(id)
        }
    }

    /// Any request for the item, or for a task of the group, is in flight.
    /// Only the trash waits for that: a pencil still opens during a complete.
    private func isBusy(_ target: EditTarget) -> Bool {
        if isBeingDeleted(target) || (isSavingEdit && edit?.target == target) { return true }
        switch target {
        case .todo(let id): return completingIDs.contains(id)
        case .group(let id): return loadedTodos.contains { $0.groupId == id && isBusy(.todo($0.id)) }
        }
    }

    private var loadedTodos: [Todo] {
        guard case .loaded(let todos) = state else { return [] }
        return todos
    }

    private func closeEditOfDeletedItem() {
        if let edit, currentText(of: edit.target) == nil { closeEdit() }
    }

    private func closeEdit() {
        edit = nil
        editWantsFocus = false
    }

    /// The saved title or name; nil when the list is not shown or has no such item.
    private func currentText(of target: EditTarget) -> String? {
        guard case .loaded(let todos) = state else { return nil }
        switch target {
        case .todo(let id): return todos.first { $0.id == id }?.title
        case .group(let id): return groups.first { $0.id == id }?.name
        }
    }
}
