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
                    ScrollViewReader { list in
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
                                    GroupHeading(model: model, group: section.group)
                                        .id(EditTarget.group(section.group.id))
                                        .textCase(nil)
                                }
                            }
                        }
                        .accessibilityIdentifier("todo-list")
                        // A message makes the edited line taller: keep it in front of the keyboard.
                        .onChange(of: model.edit?.error) {
                            guard let edit = model.edit, edit.error != nil else { return }
                            list.scrollTo(edit.target)
                        }
                    }
                case nil:
                    EmptyView()
                }
            }
        }
    }

    private func row(_ todo: Todo) -> some View {
        // The 44-high controls bring their own space, so a row stays about as high as one without them.
        TodoRow(model: model, todo: todo)
            .listRowInsets(.vertical, 4)
            .id(EditTarget.todo(todo.id))
    }
}

private struct GroupHeading: View {
    let model: TodoListModel
    let group: TodoGroup

    var body: some View {
        if model.edit?.target == .group(group.id) {
            EditLine(model: model, target: .group(group.id), label: Copy.groupNameField) {}
        } else {
            HStack(spacing: 0) {
                Text(group.name)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("group-heading-\(group.id)")
                IconButton(symbol: "pencil", label: Copy.renameGroup(group.name)) {
                    model.startEdit(.group(group.id))
                }
                .accessibilityIdentifier("rename-group-\(group.id)")
            }
        }
    }
}

private struct TodoRow: View {
    let model: TodoListModel
    let todo: Todo

    var body: some View {
        if model.edit?.target == .todo(todo.id) {
            EditLine(model: model, target: .todo(todo.id), label: Copy.taskTitleField) { icon }
                // Else the line under the row starts at its first text, which is Save.
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        } else {
            HStack(spacing: 0) {
                HStack {
                    icon
                    Text(todo.title)
                        .strikethrough(TodoRowStyle.isStruckThrough(done: todo.done))
                        .accessibilityIdentifier("todo-title-\(todo.id)")
                }
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture {
                    Task { await model.complete(todo.id) }
                }
                IconButton(symbol: "pencil", label: Copy.editTask(todo.title)) {
                    model.startEdit(.todo(todo.id))
                }
                .accessibilityIdentifier("edit-todo-\(todo.id)")
            }
        }
    }

    private var icon: some View {
        let symbol = TodoRowStyle.symbolName(done: todo.done)
        return Image(systemName: symbol)
            .accessibilityIdentifier("todo-icon-\(todo.id)")
            .accessibilityValue(symbol)
    }
}
