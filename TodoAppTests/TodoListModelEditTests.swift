import XCTest
@testable import TodoApp

@MainActor
final class TodoListModelEditTests: XCTestCase {
    private let base = URL(string: "http://127.0.0.1:5555")!
    private let milk = Todo(id: 1, title: "Buy milk", done: false, groupId: 1)
    private let oatMilk = Todo(id: 1, title: "Oat milk", done: false, groupId: 1)
    private let mom = Todo(id: 2, title: "Call mom", done: false)
    private let groceries = TodoGroup(id: 1, name: "Groceries")
    private let food = TodoGroup(id: 1, name: "Food")
    private let work = TodoGroup(id: 2, name: "Work")
    private let milkAndMom = """
        [{"id":1,"title":"Buy milk","done":false,"groupId":1},{"id":2,"title":"Call mom","done":false}]
        """
    private let groceriesAndWork = #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#
    private let oatMilkReply = #"{"id":1,"title":"Oat milk","done":false,"groupId":1}"#
    private let foodReply = #"{"id":1,"name":"Food"}"#
    private let lengthError = "Group name must be 1-50 characters"
    private let takenError = "A group with this name already exists"

    private func model(_ transport: any HTTPTransport) -> TodoListModel {
        TodoListModel(client: APIClient(baseURL: base, transport: transport))
    }

    /// A launched model with 'Buy milk' in 'Groceries', 'Call mom' without a group, and 'Work'.
    /// `replies` are keyed "METHOD path"; a request without a reply fails like a lost connection.
    private func loaded(todos: String? = nil, groups: String? = nil,
                        replies: [String: Reply] = [:]) async -> (TodoListModel, StubTransport) {
        let lists = ["GET /todos": Reply.json(200, todos ?? milkAndMom), "GET /groups": .json(200, groups ?? groceriesAndWork)]
        let stub = StubTransport { request in
            let key = "\(request.httpMethod ?? "") \(request.url?.path ?? "")"
            return try (replies[key] ?? lists[key] ?? .failure(.networkConnectionLost)).response(to: request)
        }
        let m = model(stub)
        await m.loadOnLaunch()
        return (m, stub)
    }

    /// The same launched model, with every POST and PATCH held; the expectation is met once `held` have arrived.
    private func gated(held: Int) async -> (TodoListModel, GatedTransport, XCTestExpectation) {
        let arrived = expectation(description: "requests arrived")
        arrived.expectedFulfillmentCount = held
        let gate = GatedTransport(listBody: milkAndMom, groupsBody: groceriesAndWork) { arrived.fulfill() }
        let m = model(gate)
        await m.loadOnLaunch()
        return (m, gate, arrived)
    }

    /// Opens the edit of `target`, types `text` over the old text and saves.
    private func edit(_ m: TodoListModel, _ target: EditTarget, to text: String) async {
        m.startEdit(target)
        m.editText = text
        await m.saveEdit()
    }

    /// Every PATCH as "path body", in the order sent.
    private func patches(_ requests: [URLRequest]) -> [String] {
        requests.filter { $0.httpMethod == "PATCH" }
            .map { "\($0.url?.path ?? "?") \(String(decoding: $0.httpBody ?? Data(), as: UTF8.self))" }
    }

    // MARK: Opening, cancelling and switching

    func testAC110StartEditHoldsTheCurrentTextAndAsksForFocusOnce() async {
        let (m, _) = await loaded()
        XCTAssertNil(m.edit)
        XCTAssertEqual(m.editText, "")
        XCTAssertFalse(m.canSaveEdit)
        XCTAssertFalse(m.editWantsFocus)

        for (target, text) in [(EditTarget.todo(1), "Buy milk"), (.group(1), "Groceries")] {
            m.startEdit(target)
            XCTAssertEqual(m.edit, ItemEdit(target: target, text: text, error: nil))
            XCTAssertEqual(m.editText, text)
            XCTAssertTrue(m.canSaveEdit, text)
            XCTAssertTrue(m.editWantsFocus, text)
            m.editDidTakeFocus()
            XCTAssertFalse(m.editWantsFocus, text)
            m.editText = "Oat milk"
            XCTAssertFalse(m.editWantsFocus, text)
        }

        m.startEdit(.todo(2))
        m.cancelEdit()
        XCTAssertFalse(m.editWantsFocus, "a closed edit wants no focus")
    }

    func testAC110StartEditIgnoresAnUnknownItem() async {
        let (m, _) = await loaded()
        m.startEdit(.todo(9))
        m.startEdit(.group(9))
        XCTAssertNil(m.edit)
        XCTAssertFalse(m.editWantsFocus)

        m.startEdit(.todo(1))
        m.startEdit(.todo(9))
        XCTAssertEqual(m.edit?.target, .todo(1))
    }

    func testAC112CancelKeepsTheOldTextAndSendsNothing() async {
        let (m, stub) = await loaded()
        m.startEdit(.todo(1))
        m.editText = "Oat milk"
        XCTAssertEqual(m.editText, "Oat milk")
        m.cancelEdit()
        XCTAssertNil(m.edit)
        XCTAssertEqual(m.editText, "")
        XCTAssertEqual(m.state, .loaded([milk, mom]))
        XCTAssertEqual(patches(stub.requests), [])
        m.editText = "x"
        XCTAssertNil(m.edit, "typing without an edit opens none")
    }

    func testAC113StartingAnotherEditDropsTheFirst() async {
        let (m, stub) = await loaded()
        m.startEdit(.todo(1))
        m.editDidTakeFocus()
        m.editText = "Oat milk"
        m.startEdit(.group(2))
        XCTAssertEqual(m.edit, ItemEdit(target: .group(2), text: "Work", error: nil))
        XCTAssertTrue(m.editWantsFocus)
        XCTAssertEqual(m.state, .loaded([milk, mom]))
        XCTAssertEqual(patches(stub.requests), [])
    }

    func testAC114EditSurvivesAddCreateGroupAndSearch() async {
        let (m, stub) = await loaded(replies: [
            "POST /todos": .json(201, #"{"id":3,"title":"Call dad","done":false}"#),
            "POST /groups": .json(201, #"{"id":3,"name":"Home"}"#),
        ])
        let open = ItemEdit(target: .todo(1), text: "Oat milk", error: nil)
        m.startEdit(.todo(1))
        m.editDidTakeFocus()
        m.editText = "Oat milk"
        m.draft = "Call dad"
        await m.add()
        XCTAssertEqual(m.edit, open)
        m.newGroupName = "Home"
        await m.createGroup()
        XCTAssertEqual(m.edit, open)
        m.searchText = "boss"
        XCTAssertEqual(m.groupedContent, .noMatch)
        XCTAssertEqual(m.edit, open)
        m.searchText = ""
        XCTAssertEqual(m.edit, open)
        XCTAssertFalse(m.editWantsFocus, "a row that comes back does not take the focus")
        XCTAssertEqual(m.state, .loaded([milk, mom, Todo(id: 3, title: "Call dad", done: false)]))
        XCTAssertEqual(m.groups.map(\.name), ["Groceries", "Work", "Home"])
        XCTAssertEqual(patches(stub.requests), [])
    }

    // MARK: Saving

    func testAC111SaveTrimsAndClosesTheField() async {
        let (m, stub) = await loaded(replies: [
            "PATCH /todos/1": .json(200, oatMilkReply),
            "PATCH /groups/1": .json(200, foodReply),
        ])
        await edit(m, .todo(1), to: "  Oat milk  ")
        XCTAssertNil(m.edit)
        XCTAssertFalse(m.editWantsFocus)
        XCTAssertFalse(m.isSavingEdit)
        XCTAssertEqual(m.state, .loaded([oatMilk, mom]))

        await edit(m, .group(1), to: " Food ")
        XCTAssertNil(m.edit)
        XCTAssertEqual(m.groups, [food, work])
        XCTAssertEqual(patches(stub.requests), [#"/todos/1 {"title":"Oat milk"}"#, #"/groups/1 {"name":"Food"}"#])
    }

    func testAC115EmptyOrSpacesCannotBeSaved() async {
        let (m, stub) = await loaded()
        for target in [EditTarget.todo(1), .group(1)] {
            m.startEdit(target)
            for text in ["", "   "] {
                m.editText = text
                XCTAssertFalse(m.canSaveEdit, "\(target) \(text.debugDescription)")
                await m.saveEdit()
                XCTAssertEqual(m.edit, ItemEdit(target: target, text: text, error: nil))
            }
        }
        XCTAssertEqual(patches(stub.requests), [])
        XCTAssertEqual(m.state, .loaded([milk, mom]))
    }

    func testAC146UnchangedTextClosesAndSendsNothing() async {
        let (m, stub) = await loaded()
        for (target, text) in [(EditTarget.todo(1), "Buy milk "), (.group(1), "Groceries ")] {
            m.startEdit(target)
            m.editText = text
            XCTAssertEqual(m.edit, ItemEdit(target: target, text: text, error: nil))
            await m.saveEdit()
            XCTAssertNil(m.edit, text)
            XCTAssertFalse(m.editWantsFocus, text)
        }
        XCTAssertEqual(m.state, .loaded([milk, mom]))
        XCTAssertEqual(m.groups, [groceries, work])
        XCTAssertEqual(patches(stub.requests), [])
    }

    func testAC122EditKeepsOrderGroupAndDone() async {
        let (m, _) = await loaded(
            todos: """
                [{"id":3,"title":"Buy bread","done":false,"groupId":1},{"id":1,"title":"Buy milk","done":false,"groupId":1},\
                {"id":2,"title":"Eggs","done":true,"groupId":1}]
                """,
            replies: [
                "PATCH /todos/1": .json(200, oatMilkReply),
                "PATCH /todos/2": .json(200, #"{"id":2,"title":"Brown eggs","done":true,"groupId":1}"#),
            ]
        )
        await edit(m, .todo(1), to: "Oat milk")
        await edit(m, .todo(2), to: "Brown eggs")
        XCTAssertEqual(m.state, .loaded([
            Todo(id: 3, title: "Buy bread", done: false, groupId: 1),
            oatMilk,
            Todo(id: 2, title: "Brown eggs", done: true, groupId: 1),
        ]))
    }

    func testAC122OnlyTheTitleIsTakenFromTheAnswer() async {
        let (m, _) = await loaded(replies: ["PATCH /todos/1": .json(200, #"{"id":1,"title":"Oat milk","done":true,"groupId":2}"#)])
        await edit(m, .todo(1), to: "oat milk")
        XCTAssertEqual(m.state, .loaded([oatMilk, mom]))
    }

    func testAC123RenameKeepsPlacePickAndTasks() async {
        let rice = Todo(id: 3, title: "Rice", done: false, groupId: 1)
        let (m, stub) = await loaded(replies: [
            "PATCH /groups/1": .json(200, foodReply),
            "POST /todos": .json(201, #"{"id":3,"title":"Rice","done":false,"groupId":1}"#),
        ])
        m.selectedGroupID = 1
        await edit(m, .group(1), to: "Food")
        XCTAssertEqual(m.groups, [food, work])
        XCTAssertEqual(m.selectedGroupID, 1)
        m.draft = "Rice"
        await m.add()
        XCTAssertEqual(m.groupedContent, .grouped(ungrouped: [mom], sections: [
            GroupSection(group: food, todos: [milk, rice]),
            GroupSection(group: work, todos: []),
        ]))
        XCTAssertEqual(stub.requests.filter { $0.httpMethod == "GET" }.count, 2, "only the two launch requests")
    }

    func testAC124SearchUsesTheNewTitleAtOnce() async {
        let (m, _) = await loaded(replies: ["PATCH /todos/1": .json(200, #"{"id":1,"title":"Buy rice","done":false,"groupId":1}"#)])
        m.searchText = "milk"
        XCTAssertEqual(m.listContent, .todos([milk]))
        await edit(m, .todo(1), to: "Buy rice")
        XCTAssertEqual(m.groupedContent, .noMatch)
        m.searchText = "rice"
        XCTAssertEqual(m.listContent, .todos([Todo(id: 1, title: "Buy rice", done: false, groupId: 1)]))
    }

    // MARK: Messages under the field

    func testAC117LongTitleIsSentAndTheAPIMessageShows() async {
        let long = String(repeating: "a", count: 201)
        let message = "title must be 1-200 characters"
        let (m, stub) = await loaded(replies: ["PATCH /todos/1": .json(400, #"{"error":"\#(message)"}"#)])
        await edit(m, .todo(1), to: long)
        XCTAssertEqual(m.edit, ItemEdit(target: .todo(1), text: long, error: message))
        XCTAssertEqual(m.state, .loaded([milk, mom]))
        XCTAssertEqual(patches(stub.requests), [#"/todos/1 {"title":"\#(long)"}"#])
    }

    func testAC118GroupNameErrorsSendNothingAndKeepTheText() async {
        let (m, stub) = await loaded()
        for (text, error) in [("Work", takenError), (" work ", takenError), (String(repeating: "a", count: 51), lengthError)] {
            await edit(m, .group(1), to: text)
            XCTAssertEqual(m.edit, ItemEdit(target: .group(1), text: text, error: error))
        }
        XCTAssertNil(m.groupError, "the New group field shows no message")
        XCTAssertEqual(m.groups, [groceries, work])
        XCTAssertEqual(patches(stub.requests), [])
    }

    func testAC119GroupMayChangeOnlyItsCaseAndAccentsDiffer() async {
        let (cased, casedStub) = await loaded(groups: #"[{"id":1,"name":"groceries"}]"#,
                                              replies: ["PATCH /groups/1": .json(200, #"{"id":1,"name":"Groceries"}"#)])
        await edit(cased, .group(1), to: "Groceries")
        XCTAssertNil(cased.edit)
        XCTAssertEqual(cased.groups, [groceries])
        XCTAssertEqual(patches(casedStub.requests), [#"/groups/1 {"name":"Groceries"}"#])

        let (accents, accentsStub) = await loaded(groups: #"[{"id":1,"name":"Cafe"},{"id":2,"name":"Work"}]"#,
                                                  replies: ["PATCH /groups/2": .json(200, #"{"id":2,"name":"Café"}"#)])
        await edit(accents, .group(2), to: "Café")
        XCTAssertNil(accents.edit)
        XCTAssertEqual(accents.groups, [TodoGroup(id: 1, name: "Cafe"), TodoGroup(id: 2, name: "Café")])
        XCTAssertEqual(patches(accentsStub.requests), [#"/groups/2 {"name":"Café"}"#])
    }

    func testAC121MessageHidesOnAnyEditAndComesBackOnSave() async {
        let (m, _) = await loaded()
        await edit(m, .group(1), to: "Work")
        XCTAssertEqual(m.edit?.error, takenError)
        m.editText = "Work"
        XCTAssertEqual(m.edit?.error, takenError, "equal text is no edit")
        m.editText = "Wor"
        XCTAssertEqual(m.edit, ItemEdit(target: .group(1), text: "Wor", error: nil))
        m.editText = "Work"
        XCTAssertEqual(m.edit, ItemEdit(target: .group(1), text: "Work", error: nil))
        await m.saveEdit()
        XCTAssertEqual(m.edit?.error, takenError)
    }

    func testAC144RejectedEditKeepsTheFieldOpenWithTheMessage() async {
        let cases: [(EditTarget, String, Int, String)] = [
            (.todo(1), "Oat milk", 400, "title must be 1-200 characters"),
            (.group(1), "Food", 409, "group already exists"),
        ]
        for (target, text, status, message) in cases {
            let reply = Reply.json(status, #"{"error":"\#(message)"}"#)
            let (m, stub) = await loaded(replies: ["PATCH /todos/1": reply, "PATCH /groups/1": reply])
            await edit(m, target, to: text)
            XCTAssertEqual(m.edit, ItemEdit(target: target, text: text, error: message))
            XCTAssertFalse(m.isSavingEdit, message)
            XCTAssertEqual(m.state, .loaded([milk, mom]), message)
            XCTAssertEqual(m.groups, [groceries, work], message)
            await m.saveEdit()
            XCTAssertEqual(patches(stub.requests).count, 2, "Save can be tried again after '\(message)'")
        }
    }

    // MARK: While a save runs

    func testAC141NewTextShowsOnlyAfter200AndRepeatedSavesSendOneRequest() async {
        let cases: [(EditTarget, String, String, String, [Todo], [TodoGroup], String)] = [
            (.todo(1), "Oat milk", "/todos/1", oatMilkReply, [oatMilk, mom], [groceries, work], #"/todos/1 {"title":"Oat milk"}"#),
            (.group(1), "Food", "/groups/1", foodReply, [milk, mom], [food, work], #"/groups/1 {"name":"Food"}"#),
        ]
        for (target, text, path, reply, todosAfter, groupsAfter, sent) in cases {
            let (m, gate, arrived) = await gated(held: 1)
            m.startEdit(target)
            m.editText = text
            let first = Task { await m.saveEdit() }
            await fulfillment(of: [arrived], timeout: 5)
            await m.saveEdit()
            await m.saveEdit()
            XCTAssertTrue(m.isSavingEdit, text)
            XCTAssertEqual(m.state, .loaded([milk, mom]), text)
            XCTAssertEqual(m.groups, [groceries, work], text)
            gate.release(path: path, status: 200, body: reply)
            await first.value
            XCTAssertFalse(m.isSavingEdit, text)
            XCTAssertNil(m.edit, text)
            XCTAssertEqual(m.state, .loaded(todosAfter), text)
            XCTAssertEqual(m.groups, groupsAfter, text)
            XCTAssertEqual(patches(gate.requests), [sent])
        }
    }

    func testAC142DuringASaveTypingCancelAndOtherPencilsDoNothing() async {
        let (m, gate, arrived) = await gated(held: 1)
        m.startEdit(.todo(1))
        m.editDidTakeFocus()
        m.editText = "Oat milk"
        let save = Task { await m.saveEdit() }
        await fulfillment(of: [arrived], timeout: 5)
        m.cancelEdit()
        m.startEdit(.todo(2))
        m.startEdit(.group(1))
        m.editText = "Oat milkx"
        XCTAssertEqual(m.edit, ItemEdit(target: .todo(1), text: "Oat milk", error: nil))
        XCTAssertFalse(m.editWantsFocus)
        XCTAssertTrue(m.canSaveEdit, "Save does not look different during a save")
        gate.release(path: "/todos/1", status: 200, body: oatMilkReply)
        await save.value
        XCTAssertNil(m.edit)
        XCTAssertEqual(m.state, .loaded([oatMilk, mom]))
    }

    /// Composed text reaches the field without `shouldChangeCharactersIn`.
    func testAC142TextComposedDuringASaveDoesNotStayInTheField() async {
        let (m, gate, arrived) = await gated(held: 1)
        let coordinator = EditField.Coordinator(model: m, target: .todo(1))
        let field = UITextField()
        m.startEdit(.todo(1))
        field.text = "Oat milk"
        coordinator.textChanged(field)
        XCTAssertEqual(m.editText, "Oat milk")

        let save = Task { await m.saveEdit() }
        await fulfillment(of: [arrived], timeout: 5)
        field.text = "Oat milkか"
        coordinator.textChanged(field)
        XCTAssertEqual(field.text, "Oat milk")
        XCTAssertEqual(m.editText, "Oat milk")

        gate.release(status: 200, body: oatMilkReply)
        await save.value
    }

    func testAC142OtherActionsStillWorkDuringASave() async {
        let dad = Todo(id: 3, title: "Call dad", done: false)
        let momDone = Todo(id: 2, title: "Call mom", done: true)
        let home = TodoGroup(id: 3, name: "Home")
        let cases: [(EditTarget, String, String, String, [Todo], [TodoGroup])] = [
            (.todo(1), "Oat milk", "/todos/1", oatMilkReply, [oatMilk, momDone, dad], [groceries, work, home]),
            (.group(1), "Food", "/groups/1", foodReply, [milk, momDone, dad], [food, work, home]),
        ]
        for (target, text, path, reply, todosAfter, groupsAfter) in cases {
            let (m, gate, arrived) = await gated(held: 4)
            m.startEdit(target)
            m.editText = text
            m.draft = "Call dad"
            m.newGroupName = "Home"
            let save = Task { await m.saveEdit() }
            let others = [Task { await m.add() }, Task { await m.createGroup() }, Task { await m.complete(2) }]
            await fulfillment(of: [arrived], timeout: 5)
            gate.release(path: "/todos", status: 201, body: #"{"id":3,"title":"Call dad","done":false}"#)
            gate.release(path: "/groups", status: 201, body: #"{"id":3,"name":"Home"}"#)
            gate.release(path: "/todos/2/complete", status: 200, body: #"{"id":2,"title":"Call mom","done":true}"#)
            for other in others { await other.value }
            m.searchText = "boss"
            XCTAssertEqual(m.groupedContent, .noMatch, text)
            XCTAssertTrue(m.isSavingEdit, text)
            XCTAssertEqual(m.state, .loaded([milk, momDone, dad]), text)
            XCTAssertEqual(m.groups, [groceries, work, home], text)

            gate.release(path: path, status: 200, body: reply)
            await save.value
            XCTAssertNil(m.edit, text)
            XCTAssertEqual(m.searchText, "boss", text)
            XCTAssertEqual(m.state, .loaded(todosAfter), text)
            XCTAssertEqual(m.groups, groupsAfter, text)
        }
    }

    func testAC143EditAndCompletionInFlightBothCountInEitherOrder() async {
        let replies = [
            "/todos/1": oatMilkReply,
            "/todos/1/complete": #"{"id":1,"title":"Buy milk","done":true,"groupId":1}"#,
        ]
        for order in [["/todos/1", "/todos/1/complete"], ["/todos/1/complete", "/todos/1"]] {
            let (m, gate, arrived) = await gated(held: 2)
            m.startEdit(.todo(1))
            m.editText = "Oat milk"
            let tasks = ["/todos/1": Task { await m.saveEdit() }, "/todos/1/complete": Task { await m.complete(1) }]
            await fulfillment(of: [arrived], timeout: 5)
            for path in order {
                gate.release(path: path, status: 200, body: replies[path]!)
                await tasks[path]!.value
            }
            XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Oat milk", done: true, groupId: 1), mom]), "\(order)")
        }
    }

    // MARK: Server down

    func testAC145OtherEditFailuresShowServerDown() async {
        let failures: [(String, Reply)] = [
            ("404", .json(404, #"{"error":"not found"}"#)),
            ("500", .json(500, "{}")),
            ("timeout", .failure(.timedOut)),
            ("200 not json", .json(200, "not json")),
        ]
        for (label, failure) in failures {
            for (target, text) in [(EditTarget.todo(1), "Oat milk"), (.group(1), "Food")] {
                let (m, stub) = await loaded(replies: ["PATCH /todos/1": failure, "PATCH /groups/1": failure])
                await edit(m, target, to: text)
                XCTAssertEqual(m.state, .serverDown, "\(label) \(text)")
                XCTAssertNil(m.edit?.error, "\(label) \(text)")
                XCTAssertFalse(m.isSavingEdit, "\(label) \(text)")
                XCTAssertEqual(patches(stub.requests).count, 1, "\(label) \(text)")
            }
        }
    }

    func testAC145LateEditSuccessDoesNotHideServerDown() async {
        let cases = [(EditTarget.todo(1), "Oat milk", "/todos/1", oatMilkReply), (.group(1), "Food", "/groups/1", foodReply)]
        for (target, text, path, reply) in cases {
            let (m, gate, arrived) = await gated(held: 2)
            m.startEdit(target)
            m.editText = text
            let save = Task { await m.saveEdit() }
            let complete = Task { await m.complete(2) }
            await fulfillment(of: [arrived], timeout: 5)
            gate.release(path: "/todos/2/complete", status: 500, body: "{}")
            await complete.value
            XCTAssertEqual(m.state, .serverDown, text)
            gate.release(path: path, status: 200, body: reply)
            await save.value
            XCTAssertEqual(m.state, .serverDown, text)
            XCTAssertEqual(m.groups, [groceries, work], text)
        }
    }

    func testAC145EditActionsDoNothingWhenTheListIsNotShown() async {
        let loading = model(StubTransport(status: 200, body: "[]"))
        loading.startEdit(.todo(1))
        XCTAssertNil(loading.edit)

        let (m, stub) = await loaded()
        m.startEdit(.todo(1))
        m.editText = "Oat milk"
        await m.complete(2)
        XCTAssertEqual(m.state, .serverDown)
        m.startEdit(.group(1))
        m.cancelEdit()
        await m.saveEdit()
        XCTAssertEqual(m.edit, ItemEdit(target: .todo(1), text: "Oat milk", error: nil))
        XCTAssertEqual(m.state, .serverDown)
        XCTAssertEqual(patches(stub.requests), [])
    }
}

private enum Reply: Sendable {
    case json(Int, String)
    case failure(URLError.Code)

    func response(to request: URLRequest) throws -> (Data, URLResponse) {
        switch self {
        case .json(let status, let body):
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        case .failure(let code):
            throw URLError(code)
        }
    }
}
