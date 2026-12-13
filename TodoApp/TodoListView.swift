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
                TextField(Copy.searchPlaceholder, text: $model.searchText)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("search-field")
                    .padding(.horizontal)
                switch model.listContent {
                case .empty:
                    Text(Copy.emptyState)
                        .accessibilityIdentifier("empty-state")
                        .frame(maxHeight: .infinity)
                case .noMatch:
                    Text(Copy.noMatch)
                        .accessibilityIdentifier("no-match")
                        .frame(maxHeight: .infinity)
                case .todos(let shown):
                    List(shown) { todo in
                        TodoRow(todo: todo) {
                            Task { await model.complete(todo.id) }
                        }
                    }
                    .accessibilityIdentifier("todo-list")
                case nil:
                    EmptyView()
                }
            }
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
