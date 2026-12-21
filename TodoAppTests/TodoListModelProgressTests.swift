import XCTest
@testable import TodoApp

@MainActor
final class TodoListModelProgressTests: DeleteTestCase {
    private func assertProgress(_ m: TodoListModel, _ done: Int, of total: Int, _ message: String = "",
                                file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(m.progress?.done, done, "done \(message)", file: file, line: line)
        XCTAssertEqual(m.progress?.total, total, "total \(message)", file: file, line: line)
    }

    private func completed(_ todo: Todo) -> Todo {
        var todo = todo
        todo.done = true
        return todo
    }

    func testAC238SearchDoesNotChangeTheProgress() async throws {
        let (m, _) = try await loaded()
        assertProgress(m, 1, of: 4)
        m.searchText = "milk"
        XCTAssertEqual(m.listContent, .todos([milk]))
        assertProgress(m, 1, of: 4, "with one match")
        m.searchText = "zzz"
        XCTAssertEqual(m.listContent, .noMatch)
        assertProgress(m, 1, of: 4, "with no match")
    }

    // MARK: Only after the answer

    func testAC250ProgressChangesOnlyAfterTheAnswerToAComplete() async throws {
        let (m, gate) = try await gated()
        let complete = Task { await m.complete(1) }
        try await waitUntilHeld("/todos/1/complete", at: gate)
        assertProgress(m, 1, of: 4, "while the request is held")
        gate.release(path: "/todos/1/complete", status: 200, body: try json(completed(milk)))
        await complete.value
        assertProgress(m, 2, of: 4)
    }

    func testAC250ProgressChangesOnlyAfterTheAnswerToAnAdd() async throws {
        let (m, gate) = try await gated()
        m.draft = "Pay rent"
        let add = Task { await m.add() }
        try await waitUntilHeld("/todos", at: gate)
        assertProgress(m, 1, of: 4, "while the request is held")
        gate.release(path: "/todos", status: 201, body: try json(Todo(id: 5, title: "Pay rent", done: false)))
        await add.value
        assertProgress(m, 1, of: 5)
    }

    func testAC250ProgressChangesOnlyAfterTheAnswerToADelete() async throws {
        let (m, gate) = try await gated()
        let delete = Task { await m.deleteTodo(3) }
        try await waitUntilHeld("/todos/3", at: gate)
        assertProgress(m, 1, of: 4, "while the request is held")
        gate.release(path: "/todos/3", status: 200, body: try json(eggs))
        await delete.value
        assertProgress(m, 0, of: 3)
    }

    func testAC250ProgressChangesOnlyAfterTheAnswerToAGroupDelete() async throws {
        let (m, gate) = try await gated()
        await m.requestGroupDelete(1)
        let question = try XCTUnwrap(m.groupQuestion)
        assertProgress(m, 1, of: 4, "while the question is open")
        let delete = Task { await m.confirmGroupDelete(question) }
        try await waitUntilHeld("/groups/1", at: gate)
        assertProgress(m, 1, of: 4, "while the request is held")
        gate.release(path: "/groups/1", status: 200, body: try json(groceries))
        await delete.value
        assertProgress(m, 0, of: 1)
    }

    func testAC250AnswersInTheOtherOrderCountTheListAsItIs() async throws {
        let (m, gate) = try await gated()
        let complete = Task { await m.complete(1) }
        try await waitUntilHeld("/todos/1/complete", at: gate)
        let delete = Task { await m.deleteTodo(4) }
        try await waitUntilHeld("/todos/4", at: gate)
        assertProgress(m, 1, of: 4, "while both requests are held")

        gate.release(path: "/todos/4", status: 200, body: try json(mom))
        await delete.value
        assertProgress(m, 1, of: 3, "after the delete")
        gate.release(path: "/todos/1/complete", status: 200, body: try json(completed(milk)))
        await complete.value
        assertProgress(m, 2, of: 3, "after the complete")
    }

    // MARK: Only on the loaded screen

    func testAC251NoProgressWhileLoadingOrWhenTheServerIsDown() async throws {
        let stub = StubTransport(replies: [
            "GET /todos": .json(200, try json([milk, bread, eggs, mom])),
            "GET /groups": .json(200, try json([groceries, home])),
            "POST /todos/1/complete": .json(500, "{}"),
        ])
        let m = TodoListModel(client: APIClient(baseURL: URL(string: "http://127.0.0.1:5555")!, transport: stub))
        XCTAssertEqual(m.state, .loading)
        XCTAssertNil(m.progress)
        await m.loadOnLaunch()
        assertProgress(m, 1, of: 4)
        await m.complete(1)
        XCTAssertEqual(m.state, .serverDown)
        XCTAssertNil(m.progress)
    }

    func testAC251RejectedAddKeepsTheProgress() async throws {
        let (m, _) = try await loaded(replies: ["POST /todos": .json(400, #"{"error":"title must be 1-200 characters"}"#)])
        m.draft = String(repeating: "a", count: 201)
        await m.add()
        XCTAssertEqual(m.addError, "title must be 1-200 characters")
        assertProgress(m, 1, of: 4)
    }

    func testAC244NoProgressWithEmptyGroupsOnly() async throws {
        let (m, _) = try await loaded(replies: ["GET /todos": .json(200, "[]")])
        XCTAssertEqual(m.state, .loaded([]))
        XCTAssertEqual(m.groups, [groceries, home])
        XCTAssertNil(m.progress)
    }
}
