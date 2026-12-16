import SwiftUI

struct TodoListView: View {
    @Bindable var model: TodoListModel

    var body: some View {
        switch model.state {
        case .loading:
            ProgressView()
                .accessibilityIdentifier("loading")
        case .serverDown:
            Text(Copy.serverDown)
                .accessibilityIdentifier("server-down")
        case .loaded:
            VStack {
                HStack {
                    TextField(Copy.newTaskPlaceholder, text: $model.draft)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("new-task-field")
                    GroupPicker(groups: model.groups, selection: $model.selectedGroupID)
                        .accessibilityIdentifier("group-picker")
                    Button(Copy.addButton) {
                        Task { await model.add() }
                    }
                    .accessibilityIdentifier("add-button")
                }
                .padding(.horizontal)
                if let addError = model.addError {
                    Text(addError)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("add-error")
                }
                HStack {
                    TextField(Copy.newGroupPlaceholder, text: $model.newGroupName)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("new-group-field")
                    Button(Copy.createGroupButton) {
                        Task { await model.createGroup() }
                    }
                    .accessibilityIdentifier("create-group-button")
                }
                .padding(.horizontal)
                if let groupError = model.groupError {
                    Text(groupError)
                        .foregroundStyle(.red)
                        .accessibilityIdentifier("group-error")
                }
                TextField(Copy.searchPlaceholder, text: $model.searchText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("search-field")
                    .padding(.horizontal)
                switch model.groupedContent {
                case .empty:
                    Text(Copy.emptyState)
                        .accessibilityIdentifier("empty-state")
                        .frame(maxHeight: .infinity)
                case .noMatch:
                    Text(Copy.noMatch)
                        .accessibilityIdentifier("no-match")
                        .frame(maxHeight: .infinity)
                case .grouped(let ungrouped, let sections):
                    List {
                        ForEach(ungrouped) { row($0) }
                        ForEach(sections) { section in
                            Section {
                                if section.todos.isEmpty {
                                    Text(Copy.emptyGroup)
                                        .accessibilityIdentifier("group-empty-\(section.group.id)")
                                }
                                ForEach(section.todos) { row($0) }
                            } header: {
                                Text(section.group.name)
                                    .textCase(nil)
                                    .accessibilityAddTraits(.isHeader)
                                    .accessibilityIdentifier("group-heading-\(section.group.id)")
                            }
                        }
                    }
                    .accessibilityIdentifier("todo-list")
                case nil:
                    EmptyView()
                }
            }
        }
    }

    private func row(_ todo: Todo) -> some View {
        TodoRow(todo: todo) {
            Task { await model.complete(todo.id) }
        }
    }
}

private struct TodoRow: View {
    let todo: Todo
    let onTap: () -> Void

    var body: some View {
        let symbol = TodoRowStyle.symbolName(done: todo.done)
        HStack {
            Image(systemName: symbol)
                .accessibilityIdentifier("todo-icon-\(todo.id)")
                .accessibilityValue(symbol)
            Text(todo.title)
                .strikethrough(TodoRowStyle.isStruckThrough(done: todo.done))
                .accessibilityIdentifier("todo-title-\(todo.id)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}
