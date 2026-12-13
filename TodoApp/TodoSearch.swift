import Foundation

enum TodoListContent: Equatable {
    case empty
    case noMatch
    case todos([Todo])
}

enum TodoSearch {
    static func filter(_ todos: [Todo], query: String) -> [Todo] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return todos }
        return todos.filter { $0.title.range(of: q, options: .caseInsensitive) != nil }
    }

    static func content(_ todos: [Todo], query: String) -> TodoListContent {
        if todos.isEmpty { return .empty }
        let filtered = filter(todos, query: query)
        return filtered.isEmpty ? .noMatch : .todos(filtered)
    }
}
