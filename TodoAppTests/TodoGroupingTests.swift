import XCTest
@testable import TodoApp

final class TodoGroupingTests: XCTestCase {
    private let groceries = TodoGroup(id: 1, name: "Groceries")
    private let work = TodoGroup(id: 2, name: "Work")

    private func content(_ todos: [Todo], _ groups: [TodoGroup], _ query: String = "") -> GroupedListContent {
        TodoGrouping.content(TodoSearch.content(todos, query: query), groups: groups, query: query)
    }

    func testAC70UngroupedFirstThenGroupsOldestFirst() {
        let milk = Todo(id: 1, title: "Buy milk", done: false, groupId: 1)
        let mom = Todo(id: 2, title: "Call mom", done: false)
        XCTAssertEqual(content([milk, mom], [groceries, work]), .grouped(ungrouped: [mom], sections: [
            GroupSection(group: groceries, todos: [milk]),
            GroupSection(group: work, todos: []),
        ]))
        // Sections follow the order given (neither id nor name order).
        XCTAssertEqual(content([milk, mom], [work, groceries]), .grouped(ungrouped: [mom], sections: [
            GroupSection(group: work, todos: []),
            GroupSection(group: groceries, todos: [milk]),
        ]))
    }

    func testAC71TaskWithUnknownGroupIsUngrouped() {
        let milk = Todo(id: 1, title: "Buy milk", done: false, groupId: 9)
        XCTAssertEqual(content([milk], [groceries]), .grouped(ungrouped: [milk], sections: [
            GroupSection(group: groceries, todos: []),
        ]))
    }

    func testAC73TasksInGroupKeepAPIOrder() {
        let todos = [
            Todo(id: 1, title: "A", done: true, groupId: 1),
            Todo(id: 2, title: "B", done: false, groupId: 2),
            Todo(id: 3, title: "C", done: false, groupId: 1),
        ]
        guard case .grouped(let ungrouped, let sections) = content(todos, [groceries, work]) else { return XCTFail("not grouped") }
        XCTAssertEqual(ungrouped, [])
        XCTAssertEqual(sections[0].todos.map(\.id), [1, 3])
        XCTAssertEqual(sections[1].todos.map(\.id), [2])
    }

    func testAC75EmptyOnlyWithoutTasksAndGroups() {
        for query in ["", "milk", "   "] {
            XCTAssertEqual(content([], [], query), .empty, query)
        }
        XCTAssertEqual(content([], [work]), .grouped(ungrouped: [], sections: [GroupSection(group: work, todos: [])]))
    }

    func testAC76SearchHidesGroupsWithoutMatch() {
        let milk = Todo(id: 1, title: "Buy milk", done: false, groupId: 1)
        let boss = Todo(id: 2, title: "Email boss", done: false, groupId: 2)
        XCTAssertEqual(content([milk, boss], [groceries, work], "milk"), .grouped(ungrouped: [], sections: [
            GroupSection(group: groceries, todos: [milk]),
        ]))
        let mom = Todo(id: 3, title: "Call mom", done: false)
        XCTAssertEqual(content([milk, boss, mom], [groceries, work], "mom"), .grouped(ungrouped: [mom], sections: []))
    }

    func testAC77NoMatchHidesEveryGroup() {
        let milk = Todo(id: 1, title: "Buy milk", done: false, groupId: 1)
        let boss = Todo(id: 2, title: "Email boss", done: false, groupId: 2)
        XCTAssertEqual(content([milk, boss], [groceries, work], "xyz"), .noMatch)
        XCTAssertEqual(content([], [work], "milk"), .noMatch)
    }

    func testAC78GroupNamesAreNotSearchedAndWhitespaceShowsAll() {
        let milk = Todo(id: 1, title: "Buy milk", done: false, groupId: 1)
        let groups = [groceries, work]
        XCTAssertEqual(content([milk], groups, "groceries"), .noMatch)
        XCTAssertEqual(content([milk], groups, "   "), content([milk], groups, ""))
    }
}
