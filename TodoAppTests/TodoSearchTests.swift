import XCTest
@testable import TodoApp

final class TodoSearchTests: XCTestCase {
    private let milk = Todo(id: 1, title: "Buy milk", done: false)
    private let mom = Todo(id: 2, title: "Call mom", done: false)

    func testAC61FilterIsAPureFunctionOverTodos() {
        let input = [milk, mom]
        XCTAssertEqual(TodoSearch.filter(input, query: "milk"), [milk])
        XCTAssertEqual(TodoSearch.filter(input, query: "milk"), [milk])
        XCTAssertEqual(input, [milk, mom])
    }

    func testAC42MatchIsCaseInsensitiveSubstring() {
        XCTAssertEqual(TodoSearch.filter([milk, mom], query: "milk"), [milk])
        XCTAssertEqual(TodoSearch.filter([milk, mom], query: "MILK"), [milk])
        XCTAssertEqual(TodoSearch.filter([milk, mom], query: "uy mi"), [milk])
    }

    func testAC43TrimsOuterSpacesAndKeepsInnerSpaces() {
        XCTAssertEqual(TodoSearch.filter([milk, mom], query: "  milk  "), [milk])
        XCTAssertEqual(TodoSearch.filter([milk, mom], query: "buy  milk"), [])
    }

    func testAC43TrimsTabsAndNewlines() {
        XCTAssertEqual(TodoSearch.filter([milk, mom], query: "\tmilk\n"), [milk])
    }

    func testAC44MatchIsNotAccentInsensitive() {
        XCTAssertEqual(TodoSearch.filter([Todo(id: 1, title: "Café", done: false)], query: "cafe"), [])
    }

    func testAC44MatchRunsOnStoredTitleWithLineBreak() {
        let t = Todo(id: 1, title: "Buy\nmilk", done: false)
        XCTAssertEqual(TodoSearch.filter([t], query: "buy milk"), [])
        XCTAssertEqual(TodoSearch.filter([t], query: "milk"), [t])
    }

    func testAC45DoneTasksAreSearched() {
        let done = Todo(id: 1, title: "Buy milk", done: true)
        let result = TodoSearch.filter([done, mom], query: "milk")
        XCTAssertEqual(result, [done])
        XCTAssertTrue(result[0].done)
    }

    func testAC47FilterKeepsInputOrder() {
        let bread = Todo(id: 3, title: "Buy bread", done: false)
        XCTAssertEqual(TodoSearch.filter([milk, mom, bread], query: "buy").map(\.id), [1, 3])
    }

    func testAC49EmptyQueryReturnsAll() {
        XCTAssertEqual(TodoSearch.filter([milk, mom], query: ""), [milk, mom])
    }

    func testAC50WhitespaceOnlyQueryReturnsAll() {
        XCTAssertEqual(TodoSearch.filter([milk, mom], query: "   "), [milk, mom])
    }

    func testAC48ContentIsNoMatchWhenNothingMatches() {
        XCTAssertEqual(TodoSearch.content([milk, mom], query: "xyz"), .noMatch)
        XCTAssertEqual(TodoSearch.content([milk, mom], query: "milk"), .todos([milk]))
    }

    func testAC51EmptyStateWinsOverNoMatch() {
        XCTAssertEqual(TodoSearch.content([], query: "milk"), .empty)
        XCTAssertEqual(TodoSearch.content([], query: "   "), .empty)
        XCTAssertEqual(TodoSearch.content([], query: ""), .empty)
    }
}
