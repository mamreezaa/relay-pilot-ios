import XCTest
@testable import TodoApp

@MainActor
final class TodoListModelDeleteTests: DeleteTestCase {
    func testAC168DeletingOpenAndDoneTasksSendsOneRequestEach() async throws {
        let (m, stub) = try await loaded(replies: [
            "DELETE /todos/1": .json(200, json(milk)), "DELETE /todos/3": .json(200, json(eggs)),
        ])
        await m.deleteTodo(1)
        await m.deleteTodo(3)
        XCTAssertEqual(m.state, .loaded([bread, mom]))
        XCTAssertEqual(sent(stub.requests), ["DELETE /todos/1", "DELETE /todos/3"])
    }

    func testAC176DeletingAnotherTaskKeepsTheOpenEdit() async throws {
        let (m, _) = try await loaded(replies: ["DELETE /todos/4": .json(200, json(mom))])
        m.startEdit(.todo(1))
        m.editText = "Oat milk"
        await m.deleteTodo(4)
        XCTAssertEqual(m.state, .loaded([milk, bread, eggs]))
        XCTAssertEqual(m.edit, ItemEdit(target: .todo(1), text: "Oat milk", error: nil))
    }

    /// The row in edit shows no trash; the model does not rely on that.
    func testAC177DeletingTheEditedTaskEndsTheEdit() async throws {
        let (m, _) = try await loaded(replies: ["DELETE /todos/1": .json(200, json(milk))])
        m.startEdit(.todo(1))
        await m.deleteTodo(1)
        XCTAssertNil(m.edit)
        XCTAssertFalse(m.editWantsFocus)
    }

    // MARK: While a request runs

    func testAC196TaskStaysUntilTheAnswerAndRepeatedTapsSendOneRequest() async throws {
        let (m, gate) = try await gated()
        let delete = Task { await m.deleteTodo(1) }
        try await waitUntilHeld("/todos/1", at: gate)
        await assertSendsNothing(to: gate) {
            await m.deleteTodo(1)
            await m.complete(1)
            m.startEdit(.todo(1))
        }
        XCTAssertNil(m.edit)
        XCTAssertEqual(m.state, .loaded([milk, bread, eggs, mom]))
        XCTAssertEqual(m.deletingTodoIDs, [1])
        gate.release(path: "/todos/1", status: 200, body: try json(milk))
        await delete.value
        XCTAssertEqual(m.state, .loaded([bread, eggs, mom]))
        XCTAssertEqual(m.deletingTodoIDs, [])
        XCTAssertEqual(sent(gate.requests), ["DELETE /todos/1"])
    }

    func testAC196TwoDeletesAnsweredInTheOtherOrderKeepTheRestInOrder() async throws {
        let (m, gate) = try await gated()
        let first = Task { await m.deleteTodo(1) }
        let second = Task { await m.deleteTodo(3) }
        try await waitUntilHeld("/todos/1", at: gate)
        try await waitUntilHeld("/todos/3", at: gate)
        gate.release(path: "/todos/3", status: 200, body: try json(eggs))
        await second.value
        XCTAssertEqual(m.state, .loaded([milk, bread, mom]))
        gate.release(path: "/todos/1", status: 200, body: try json(milk))
        await first.value
        XCTAssertEqual(m.state, .loaded([bread, mom]))
    }

    func testAC199TrashDoesNothingWhileACompleteOrSaveIsInFlight() async throws {
        let cases: [(String, String, @MainActor (TodoListModel) async -> Void)] = [
            ("POST", "/todos/1/complete", { await $0.complete(1) }),
            ("PATCH", "/todos/1", {
                $0.startEdit(.todo(1))
                $0.editText = "Oat milk"
                await $0.saveEdit()
            }),
        ]
        for (method, path, action) in cases {
            let (m, gate) = try await gated()
            let running = Task { await action(m) }
            try await waitUntilHeld(path, at: gate)
            await assertSendsNothing(to: gate, path) { await m.deleteTodo(1) }

            let other = Task { await m.deleteTodo(4) }
            try await waitUntilHeld("/todos/4", at: gate)
            gate.release(path: "/todos/4", status: 200, body: try json(mom))
            await other.value
            gate.release(path: path, status: 200, body: try json(milk))
            await running.value

            let delete = Task { await m.deleteTodo(1) }
            try await waitUntilHeld("/todos/1", at: gate)
            gate.release(path: "/todos/1", status: 200, body: try json(milk))
            await delete.value
            XCTAssertEqual(m.state, .loaded([bread, eggs]), path)
            XCTAssertEqual(sent(gate.requests), ["\(method) \(path)", "DELETE /todos/4", "DELETE /todos/1"])
        }
    }

    // MARK: Server down

    func testAC201FailedTaskDeleteShowsServerDown() async throws {
        for failure in failures {
            let (m, stub) = try await loaded(replies: ["DELETE /todos/1": failure])
            await m.deleteTodo(1)
            XCTAssertEqual(m.state, .serverDown, "\(failure)")
            XCTAssertEqual(sent(stub.requests), ["DELETE /todos/1"], "\(failure)")
        }
    }

    func testAC201LateDeleteAnswerKeepsServerDown() async throws {
        let (m, gate) = try await gated()
        let delete = Task { await m.deleteTodo(1) }
        let complete = Task { await m.complete(2) }
        try await waitUntilHeld("/todos/1", at: gate)
        try await waitUntilHeld("/todos/2/complete", at: gate)
        gate.release(path: "/todos/2/complete", status: 500, body: "{}")
        await complete.value
        XCTAssertEqual(m.state, .serverDown)
        gate.release(path: "/todos/1", status: 200, body: try json(milk))
        await delete.value
        XCTAssertEqual(m.state, .serverDown)
    }
}
