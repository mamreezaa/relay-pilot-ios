import SwiftUI

struct TodoListView: View {
    let model: TodoListModel

    var body: some View {
        switch model.state {
        case .loading:
            ProgressView()
                .accessibilityIdentifier("loading")
        case .serverDown:
            Text(Copy.serverDown)
                .accessibilityIdentifier("server-down")
        case .loaded(let todos) where todos.isEmpty:
            Text(Copy.emptyState)
                .accessibilityIdentifier("empty-state")
        case .loaded(let todos):
            List(todos) { todo in
                TodoRow(todo: todo)
            }
            .accessibilityIdentifier("todo-list")
        }
    }
}

private struct TodoRow: View {
    let todo: Todo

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
    }
}
