import Foundation

enum TodoListContent: Equatable {
    case empty
    case noMatch
    case todos([Todo])
}

enum TodoSearch {
    static func isActive(_ query: String) -> Bool {
        !trimmed(query).isEmpty
    }

    private static func trimmed(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func filter(_ todos: [Todo], query: String) -> [Todo] {
        guard isActive(query) else { return todos }
        let q = trimmed(query)
        return todos.filter { $0.title.range(of: q, options: .caseInsensitive) != nil }
    }

    static func content(_ todos: [Todo], query: String) -> TodoListContent {
        if todos.isEmpty { return .empty }
        let filtered = filter(todos, query: query)
        return filtered.isEmpty ? .noMatch : .todos(filtered)
    }
}
