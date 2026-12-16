import Foundation

struct GroupSection: Equatable, Identifiable {
    let group: TodoGroup
    let todos: [Todo]
    var id: Int { group.id }
}

enum GroupedListContent: Equatable {
    case empty
    case noMatch
    case grouped(ungrouped: [Todo], sections: [GroupSection])
}

enum TodoGrouping {
    static func content(_ content: TodoListContent, groups: [TodoGroup], query: String) -> GroupedListContent {
        let searching = TodoSearch.isActive(query)
        switch content {
        case .noMatch:
            return .noMatch
        case .empty:
            if groups.isEmpty { return .empty }
            if searching { return .noMatch }
            return .grouped(ungrouped: [], sections: groups.map { GroupSection(group: $0, todos: []) })
        case .todos(let shown):
            let known = Set(groups.map(\.id))
            let ungrouped = shown.filter { $0.groupId.map(known.contains) != true }
            let sections = groups
                .map { group in GroupSection(group: group, todos: shown.filter { $0.groupId == group.id }) }
                .filter { !searching || !$0.todos.isEmpty }
            return .grouped(ungrouped: ungrouped, sections: sections)
        }
    }
}
