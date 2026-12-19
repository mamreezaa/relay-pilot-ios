import XCTest
@testable import TodoApp

@MainActor
final class TodoListModelDeleteGroupTests: DeleteTestCase {
    private let groceriesQuestion = GroupQuestion(groupID: 1, name: "Groceries", taskCount: 3)

    /// A launched model whose stub accepts the delete of both groups.
    private func deletable(replies: [String: Reply] = [:]) async throws -> (TodoListModel, StubTransport) {
        let deletes = try ["DELETE /groups/1": Reply.json(200, json(groceries)), "DELETE /groups/2": .json(200, json(home))]
        return try await loaded(replies: deletes.merging(replies) { $1 })
    }

    private func deleteGroceries(_ m: TodoListModel) async {
        await m.requestGroupDelete(1)
        await m.confirmGroupDelete(groceriesQuestion)
    }

    /// Confirms the delete of 'Groceries' and returns once the gate holds its request.
    private func heldDelete(_ m: TodoListModel, _ gate: GatedTransport) async throws -> Task<Void, Never> {
        let delete = Task { await deleteGroceries(m) }
        try await waitUntilHeld("/groups/1", at: gate)
        return delete
    }

    // MARK: The question

    func testAC169EmptyGroupIsDeletedWithoutAQuestion() async throws {
        let (m, stub) = try await deletable()
        await m.requestGroupDelete(2)
        XCTAssertNil(m.groupQuestion)
        XCTAssertEqual(m.groups, [groceries])
        XCTAssertEqual(m.state, .loaded([milk, bread, eggs, mom]))
        XCTAssertEqual(sent(stub.requests), ["DELETE /groups/2"])
    }

    func testAC170GroupGoesWithAllItsTasksOnlyAfterConfirming() async throws {
        let (m, stub) = try await deletable()
        await m.requestGroupDelete(1)
        let question = try XCTUnwrap(m.groupQuestion)
        XCTAssertEqual(question, groceriesQuestion)
        XCTAssertEqual(m.state, .loaded([milk, bread, eggs, mom]))
        XCTAssertEqual(sent(stub.requests), [])

        m.cancelGroupDelete() // The alert closes before the action of its button runs.
        await m.confirmGroupDelete(question)
        XCTAssertNil(m.groupQuestion)
        XCTAssertEqual(m.groups, [home])
        XCTAssertEqual(m.state, .loaded([mom]))
        XCTAssertEqual(sent(stub.requests), ["DELETE /groups/1"])
    }

    func testAC170ConfirmingTwiceSendsOneRequest() async throws {
        let (m, gate) = try await gated()
        let delete = try await heldDelete(m, gate)
        XCTAssertNil(m.groupQuestion)
        await assertSendsNothing(to: gate) { [groceriesQuestion] in await m.confirmGroupDelete(groceriesQuestion) }
        XCTAssertEqual(m.groups, [groceries, home])
        gate.release(path: "/groups/1", status: 200, body: try json(groceries))
        await delete.value
        XCTAssertEqual(m.groups, [home])
        XCTAssertEqual(sent(gate.requests), ["DELETE /groups/1"])
    }

    func testAC195QuestionCopyForSeveralTasks() {
        XCTAssertEqual(Copy.delete("Groceries"), "Delete Groceries")
        XCTAssertEqual(Copy.deleteGroupTitle("Groceries"), #"Delete "Groceries"?"#)
        XCTAssertEqual(Copy.deleteGroupText(taskCount: 3), "Its 3 tasks will be deleted too. This can't be undone.")
        XCTAssertEqual(Copy.cancelButton, "Cancel")
        XCTAssertEqual(Copy.deleteGroupButton, "Delete group")
    }

    func testAC171QuestionCopyForOneTask() {
        XCTAssertEqual(Copy.deleteGroupText(taskCount: 1), "Its 1 task will be deleted too. This can't be undone.")
    }

    func testAC172NumberIncludesTasksHiddenByASearch() async throws {
        let (m, stub) = try await deletable()
        m.searchText = "milk"
        XCTAssertEqual(m.listContent, .todos([milk]))
        await m.requestGroupDelete(1)
        XCTAssertEqual(m.groupQuestion?.taskCount, 3)
        await m.confirmGroupDelete(groceriesQuestion)
        m.searchText = ""
        XCTAssertEqual(m.listContent, .todos([mom]))
        XCTAssertEqual(stub.requests.filter { $0.httpMethod == "GET" && $0.url?.path == "/todos" }.count, 1)
    }

    func testAC173CancelChangesNothing() async throws {
        let (m, stub) = try await deletable()
        await m.requestGroupDelete(1)
        m.cancelGroupDelete()
        XCTAssertNil(m.groupQuestion)
        XCTAssertEqual(m.state, .loaded([milk, bread, eggs, mom]))
        XCTAssertEqual(m.groups, [groceries, home])
        XCTAssertEqual(sent(stub.requests), [])
    }

    // MARK: After the delete

    func testAC174DeletedGroupResetsOnlyItsOwnChoice() async throws {
        for (picked, after) in [(1, nil), (2, 2)] as [(Int, Int?)] {
            let (m, _) = try await deletable()
            m.selectedGroupID = picked
            await deleteGroceries(m)
            XCTAssertEqual(m.groups, [home])
            XCTAssertEqual(m.selectedGroupID, after, "picked \(picked)")
        }
    }

    func testAC176OtherGroupDeleteAndCancelKeepTheOpenEdit() async throws {
        let (m, _) = try await deletable()
        let open = ItemEdit(target: .todo(1), text: "Oat milk", error: nil)
        m.startEdit(.todo(1))
        m.editText = "Oat milk"
        await m.requestGroupDelete(2)
        XCTAssertEqual(m.groups, [groceries])
        XCTAssertEqual(m.edit, open)
        await m.requestGroupDelete(1)
        m.cancelGroupDelete()
        XCTAssertEqual(m.edit, open)
    }

    func testAC177DeletingTheGroupOfTheEditedTaskEndsTheEdit() async throws {
        for target in [EditTarget.todo(1), .group(1)] {
            let (m, _) = try await deletable()
            m.startEdit(target)
            m.editText = "Oat milk"
            await deleteGroceries(m)
            XCTAssertNil(m.edit, "\(target)")
            XCTAssertFalse(m.editWantsFocus, "\(target)")
            m.startEdit(.todo(4))
            XCTAssertEqual(m.editText, "Call mom")
        }
    }

    func testAC181NameOfADeletedGroupIsFreeAgain() async throws {
        let (m, stub) = try await deletable(replies: ["POST /groups": .json(201, #"{"id":3,"name":"groceries"}"#)])
        await deleteGroceries(m)
        m.newGroupName = "groceries"
        await m.createGroup()
        XCTAssertNil(m.groupError)
        XCTAssertEqual(m.groups, [home, TodoGroup(id: 3, name: "groceries")])
        XCTAssertEqual(sent(stub.requests), ["DELETE /groups/1", "POST /groups"])
    }

    func testAC197GroupDeleteLoadsNothingAgain() async throws {
        let (m, stub) = try await deletable()
        await deleteGroceries(m)
        XCTAssertEqual(stub.requests.map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")" }.sorted(),
                       ["DELETE /groups/1", "GET /groups", "GET /todos"])
    }

    // MARK: While a request runs

    func testAC198TasksOfAGroupBeingDeletedDoNotRespondOthersDo() async throws {
        let (m, gate) = try await gated()
        let delete = try await heldDelete(m, gate)
        await assertSendsNothing(to: gate) {
            await m.complete(1)
            m.startEdit(.todo(1))
            await m.deleteTodo(1)
            m.startEdit(.group(1))
            await m.requestGroupDelete(1)
        }
        XCTAssertNil(m.edit)
        XCTAssertNil(m.groupQuestion)

        let other = Task { await m.deleteTodo(4) }
        try await waitUntilHeld("/todos/4", at: gate)
        gate.release(path: "/todos/4", status: 200, body: try json(mom))
        await other.value
        XCTAssertEqual(m.state, .loaded([milk, bread, eggs]))
        XCTAssertEqual(m.groups, [groceries, home])

        gate.release(path: "/groups/1", status: 200, body: try json(groceries))
        await delete.value
        XCTAssertEqual(m.state, .loaded([]))
        XCTAssertEqual(sent(gate.requests), ["DELETE /groups/1", "DELETE /todos/4"])
    }

    func testAC198OpenEditInAGroupBeingDeletedWaitsForTheAnswer() async throws {
        let (m, gate) = try await gated()
        m.startEdit(.todo(1))
        m.editText = "Oat milk"
        let delete = try await heldDelete(m, gate)
        await assertSendsNothing(to: gate) {
            await m.saveEdit()
            m.cancelEdit()
        }
        XCTAssertEqual(m.edit, ItemEdit(target: .todo(1), text: "Oat milk", error: nil))
        gate.release(path: "/groups/1", status: 200, body: try json(groceries))
        await delete.value
        XCTAssertNil(m.edit)
    }

    func testAC199GroupTrashDoesNothingWhileOneOfItsTasksIsBusy() async throws {
        let food = TodoGroup(id: 1, name: "Food")
        let save: @MainActor (TodoListModel, EditTarget, String) async -> Void = { m, target, text in
            m.startEdit(target)
            m.editText = text
            await m.saveEdit()
        }
        let cases: [(String, String, GroupQuestion, @MainActor (TodoListModel) async -> Void)] = [
            ("/todos/1/complete", try json(milk), groceriesQuestion, { await $0.complete(1) }),
            ("/todos/1", try json(milk), groceriesQuestion, { await save($0, .todo(1), "Oat milk") }),
            ("/todos/1", try json(milk), GroupQuestion(groupID: 1, name: "Groceries", taskCount: 2), { await $0.deleteTodo(1) }),
            ("/groups/1", try json(food), GroupQuestion(groupID: 1, name: "Food", taskCount: 3), { await save($0, .group(1), "Food") }),
        ]
        for (path, answer, question, action) in cases {
            let (m, gate) = try await gated()
            let running = Task { await action(m) }
            try await waitUntilHeld(path, at: gate)
            let request = sent(gate.requests).joined()
            await assertSendsNothing(to: gate, request) { await m.requestGroupDelete(1) }
            XCTAssertNil(m.groupQuestion, request)
            gate.release(path: path, status: 200, body: answer)
            await running.value
            await m.requestGroupDelete(1)
            XCTAssertEqual(m.groupQuestion, question, request)
        }
    }

    func testAC200LateAddIntoADeletedGroupIsNotShown() async throws {
        let cases: [(Int, String, String, String?)] = [
            (201, #"{"id":5,"title":"Rice","done":false,"groupId":1}"#, "", nil),
            (400, #"{"error":"group not found"}"#, "Rice", "group not found"),
        ]
        for (status, answer, draft, error) in cases {
            let (m, gate) = try await gated()
            m.selectedGroupID = 1
            m.draft = "Rice"
            let add = Task { await m.add() }
            try await waitUntilHeld("/todos", at: gate)
            let delete = try await heldDelete(m, gate)
            gate.release(path: "/groups/1", status: 200, body: try json(groceries))
            await delete.value
            gate.release(path: "/todos", status: status, body: answer)
            await add.value
            XCTAssertEqual(m.state, .loaded([mom]), "\(status)")
            XCTAssertEqual(m.draft, draft, "\(status)")
            XCTAssertEqual(m.addError, error, "\(status)")
        }
    }

    // MARK: Server down

    func testAC201FailedGroupDeleteShowsServerDown() async throws {
        for failure in failures {
            let (m, stub) = try await loaded(replies: ["DELETE /groups/1": failure])
            await deleteGroceries(m)
            XCTAssertEqual(m.state, .serverDown, "\(failure)")
            XCTAssertEqual(sent(stub.requests), ["DELETE /groups/1"], "\(failure)")
        }
    }

    func testAC201FailureWhileTheQuestionIsOpenClosesIt() async throws {
        let (m, gate) = try await gated()
        let complete = Task { await m.complete(4) }
        try await waitUntilHeld("/todos/4/complete", at: gate)
        await m.requestGroupDelete(1)
        XCTAssertEqual(m.groupQuestion, groceriesQuestion)
        gate.release(path: "/todos/4/complete", status: 500, body: "{}")
        await complete.value
        XCTAssertEqual(m.state, .serverDown)
        XCTAssertNil(m.groupQuestion)
        await assertSendsNothing(to: gate) { [groceriesQuestion] in await m.confirmGroupDelete(groceriesQuestion) }
    }

    func testAC201LateGroupDeleteAnswerKeepsServerDown() async throws {
        let (m, gate) = try await gated()
        let delete = try await heldDelete(m, gate)
        let complete = Task { await m.complete(4) }
        try await waitUntilHeld("/todos/4/complete", at: gate)
        gate.release(path: "/todos/4/complete", status: 500, body: "{}")
        await complete.value
        XCTAssertEqual(m.state, .serverDown)
        gate.release(path: "/groups/1", status: 200, body: try json(groceries))
        await delete.value
        XCTAssertEqual(m.state, .serverDown)
    }
}
