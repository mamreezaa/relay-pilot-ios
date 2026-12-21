import SwiftUI

struct TodoListView: View {
    @Bindable var model: TodoListModel

    /// Grows with the text style of the magnifier, so that the gap after it stays in proportion.
    @ScaledMetric(relativeTo: .subheadline) private var searchIconSpace = Theme.Sizes.searchIconSpace

    var body: some View {
        ZStack {
            Theme.Colors.screen.color
                .ignoresSafeArea()
            content
        }
        .modifier(GroupQuestionAlert(model: model))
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
                if let progress = model.progress {
                    ProgressLine(progress: progress)
                        .padding(.horizontal, Theme.Sizes.screenMargin)
                        .padding(.bottom, Theme.Sizes.titleGap - Theme.Sizes.controlGap) // the stack adds its gap
                }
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
                            rows(ungrouped)
                            ForEach(sections) { section in
                                // A row, not a section header: a header would stick to the top.
                                GroupHeading(model: model, group: section.group)
                                    .padding(.top, isFirst(section, in: sections, after: ungrouped) ? 0 : Theme.Sizes.cardGap)
                                    .screenRow()
                                    .id(EditTarget.group(section.group.id))
                                if section.todos.isEmpty {
                                    emptyText(section.group)
                                        .cardRow(isFirst: true, isLast: true)
                                }
                                rows(section.todos)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .environment(\.defaultMinListRowHeight, 0)
                        // Not a padding in the rows: a tap beside a card would then complete its task.
                        .contentMargins(.horizontal, Theme.Sizes.screenMargin, for: .scrollContent)
                        // With the stack's gap this is 16 above the first card.
                        .contentMargins(.top, Theme.Sizes.listMargin - Theme.Sizes.controlGap, for: .scrollContent)
                        .contentMargins(.bottom, Theme.Sizes.listEnd, for: .scrollContent)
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
            // The title and the line stay in place also when the stack needs more height than there is:
            // without the minimum of 0 this frame would grow with the stack, and the screen would centre it.
            .frame(minHeight: 0, maxHeight: .infinity, alignment: .top)
        }
    }

    private var title: some View {
        Text(Copy.appTitle)
            .font(Theme.Fonts.title.font)
            .tracking(Theme.Fonts.titleTracking)
            .foregroundStyle(Theme.Colors.text.color)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("app-title")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Theme.Sizes.screenMargin)
            .padding(.bottom, Theme.Sizes.titleGap - Theme.Sizes.controlGap) // the stack adds its gap
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: Theme.Sizes.controlGap) {
            HStack(spacing: Theme.Sizes.controlGap) {
                BoxTextField(placeholder: Copy.newTaskPlaceholder, text: $model.draft)
                    .accessibilityIdentifier("new-task-field")
                    .frame(minWidth: Theme.Sizes.fieldMinWidth) // stays usable next to a wide picker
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
                    .frame(minWidth: Theme.Sizes.fieldMinWidth) // stays usable next to the longer label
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
                         background: Theme.Colors.searchField,
                         leadingInset: Theme.Sizes.fieldPadding + searchIconSpace,
                         autocorrection: .no, capitalization: .none)
                .accessibilityIdentifier("search-field")
                .overlay(alignment: .leading) {
                    Image(systemName: "magnifyingglass")
                        .font(Theme.Fonts.note.font)
                        .foregroundStyle(Theme.Colors.searchIcon.color)
                        .padding(.leading, Theme.Sizes.fieldPadding)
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
            .padding(.leading, Theme.Sizes.fieldPadding)
    }

    /// The text that stands in for the list.
    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.Fonts.note.font)
            .foregroundStyle(Theme.Colors.secondaryText.color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Sizes.screenMargin)
    }

    /// The tasks of one card.
    private func rows(_ todos: [Todo]) -> some View {
        ForEach(todos) { todo in
            TodoRow(model: model, todo: todo)
                .cardRow(isFirst: todo.id == todos.first?.id, isLast: todo.id == todos.last?.id)
                .id(EditTarget.todo(todo.id))
        }
    }

    private func emptyText(_ group: TodoGroup) -> some View {
        Text(Copy.emptyGroup)
            .accessibilityIdentifier("group-empty-\(group.id)")
            .font(Theme.Fonts.note.font)
            .foregroundStyle(Theme.Colors.secondaryText.color)
            .padding(.horizontal, Theme.Sizes.cardPadding)
            .padding(.vertical, Theme.Sizes.emptyPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func isFirst(_ section: GroupSection, in sections: [GroupSection], after ungrouped: [Todo]) -> Bool {
        ungrouped.isEmpty && section.id == sections.first?.id
    }
}

private struct GroupHeading: View {
    let model: TodoListModel
    let group: TodoGroup

    var body: some View {
        if model.edit?.target == .group(group.id) {
            EditLine(model: model, target: .group(group.id), label: Copy.groupNameField, padding: EdgeInsets(
                top: 0, leading: 0, bottom: Theme.Sizes.groupEditMargin, trailing: Theme.Sizes.buttonMargin
            )) {}
        } else {
            HStack(spacing: 0) {
                Text(group.name)
                    .font(Theme.Fonts.heading.font)
                    .foregroundStyle(Theme.Colors.secondaryText.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("group-heading-\(group.id)")
                    .padding(.vertical, Theme.Sizes.headingPadding)
                IconButton(symbol: "pencil", label: Copy.renameGroup(group.name)) {
                    model.startEdit(.group(group.id))
                }
                .accessibilityIdentifier("rename-group-\(group.id)")
                IconButton(symbol: "trash", label: Copy.delete(group.name)) {
                    Task { await model.requestGroupDelete(group.id) }
                }
                .accessibilityIdentifier("delete-group-\(group.id)")
            }
            .padding(.leading, Theme.Sizes.cardPadding)
            .padding(.trailing, Theme.Sizes.buttonMargin)
        }
    }
}

private struct TodoRow: View {
    let model: TodoListModel
    let todo: Todo

    /// The icon grows with the title.
    @ScaledMetric(relativeTo: .body) private var iconSize = Theme.Sizes.icon

    var body: some View {
        if model.edit?.target == .todo(todo.id) {
            EditLine(model: model, target: .todo(todo.id), label: Copy.taskTitleField, padding: EdgeInsets(
                top: Theme.Sizes.editPadding, leading: Theme.Sizes.cardPadding,
                bottom: Theme.Sizes.editPadding, trailing: Theme.Sizes.buttonMargin
            )) { icon }
        } else {
            HStack(spacing: 0) {
                HStack(spacing: Theme.Sizes.iconGap) {
                    icon
                    Text(todo.title)
                        .font(Theme.Fonts.body.font)
                        .foregroundStyle(TodoRowStyle.titleColor(done: todo.done).color)
                        .strikethrough(TodoRowStyle.isStruckThrough(done: todo.done))
                        .accessibilityIdentifier("todo-title-\(todo.id)")
                }
                .padding(.vertical, Theme.Sizes.rowPadding)
                .padding(.trailing, Theme.Sizes.titleMargin)
                .frame(maxWidth: .infinity, minHeight: Theme.Sizes.rowHeight, alignment: .leading)
                .contentShape(Rectangle())
                .onTapGesture(perform: complete)
                IconButton(symbol: "pencil", label: Copy.editTask(todo.title)) {
                    model.startEdit(.todo(todo.id))
                }
                .accessibilityIdentifier("edit-todo-\(todo.id)")
                IconButton(symbol: "trash", label: Copy.delete(todo.title)) {
                    Task { await model.deleteTodo(todo.id) }
                }
                .accessibilityIdentifier("delete-todo-\(todo.id)")
            }
            .padding(.leading, Theme.Sizes.cardPadding)
            .padding(.trailing, Theme.Sizes.buttonMargin)
            // The padding around the buttons completes too. The tap area lies behind the buttons and not around them:
            // around them, the buttons would also take the taps beside them.
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: complete)
            }
        }
    }

    private func complete() {
        Task { await model.complete(todo.id) }
    }

    private var icon: some View {
        let symbol = TodoRowStyle.symbolName(done: todo.done)
        return Image(systemName: symbol)
            .resizable()
            .scaledToFit()
            .frame(width: iconSize, height: iconSize)
            .foregroundStyle(TodoRowStyle.iconColor(done: todo.done).color)
            .accessibilityIdentifier("todo-icon-\(todo.id)")
            .accessibilityValue(symbol)
    }
}
