import SwiftUI

struct TodoListView: View {
    @Bindable var model: TodoListModel

    /// The room for the magnifier in front of the search text. It grows with the text, as the magnifier does.
    @ScaledMetric(relativeTo: .body) private var searchInset: CGFloat = 36

    var body: some View {
        ZStack {
            Theme.Colors.screen.color
                .ignoresSafeArea()
            content
        }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading:
            ProgressView()
                .accessibilityIdentifier("loading")
        case .serverDown:
            Text(Copy.serverDown)
                .font(Theme.Fonts.body.font)
                .foregroundStyle(Theme.Colors.text.color)
                .accessibilityIdentifier("server-down")
        case .loaded:
            VStack(spacing: Theme.Sizes.controlGap) {
                title
                controls
                switch model.groupedContent {
                case .empty:
                    note(Copy.emptyState)
                        .accessibilityIdentifier("empty-state")
                        .frame(maxHeight: .infinity)
                case .noMatch:
                    note(Copy.noMatch)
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

    private var title: some View {
        Text(Copy.appTitle)
            .font(Theme.Fonts.title.font)
            .tracking(-0.68)
            .foregroundStyle(Theme.Colors.text.color)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("app-title")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Sizes.screenMargin)
            .padding(.bottom, 12 - Theme.Sizes.controlGap) // the stack adds its gap
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Theme.Sizes.controlGap) {
            HStack(spacing: Theme.Sizes.controlGap) {
                BoxTextField(placeholder: Copy.newTaskPlaceholder, text: $model.draft)
                    .accessibilityIdentifier("new-task-field")
                    .frame(minWidth: 100) // stays usable next to a wide picker
                GroupPicker(groups: model.groups, selection: $model.selectedGroupID)
                    .accessibilityIdentifier("group-picker")
                    .layoutPriority(1) // gets what the label of Add and the field's minimum leave
                Button(Copy.addButton) {
                    Task { await model.add() }
                }
                .buttonStyle(FilledButtonStyle())
                .accessibilityIdentifier("add-button")
                .layoutPriority(2) // at large text sizes the field gives way, not the label
            }
            if let addError = model.addError {
                message(addError)
                    .accessibilityIdentifier("add-error")
            }
            HStack(spacing: Theme.Sizes.controlGap) {
                BoxTextField(placeholder: Copy.newGroupPlaceholder, text: $model.newGroupName, autocorrection: .no)
                    .accessibilityIdentifier("new-group-field")
                    .frame(minWidth: 100) // stays usable next to the longer label
                Button(Copy.createGroupButton) {
                    Task { await model.createGroup() }
                }
                .buttonStyle(OutlinedButtonStyle())
                .accessibilityIdentifier("create-group-button")
                .layoutPriority(1) // at large text sizes the field gives way, not the label
            }
            if let groupError = model.groupError {
                message(groupError)
                    .accessibilityIdentifier("group-error")
            }
            BoxTextField(placeholder: Copy.searchPlaceholder, text: $model.searchText,
                         background: Theme.Colors.searchField, leadingInset: searchInset,
                         autocorrection: .no, capitalization: .none)
                .accessibilityIdentifier("search-field")
                .overlay(alignment: .leading) {
                    Image(systemName: "magnifyingglass")
                        .font(Theme.Fonts.note.font)
                        .foregroundStyle(Theme.Colors.searchIcon.color)
                        .padding(.leading, BoxTextField.textInset)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
        }
        .padding(.horizontal, Theme.Sizes.screenMargin)
    }

    /// An error under its row, in line with the text of the field above it.
    private func message(_ text: String) -> some View {
        Text(text)
            .font(Theme.Fonts.message.font)
            .foregroundStyle(Theme.Colors.error.color)
            .padding(.leading, BoxTextField.textInset)
    }

    /// The text that stands in for the list.
    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.Fonts.note.font)
            .foregroundStyle(Theme.Colors.secondaryText.color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Sizes.screenMargin)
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
