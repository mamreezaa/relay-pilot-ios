import XCTest
@testable import TodoApp

@MainActor
final class TodoListModelGroupTests: XCTestCase {
    private let base = URL(string: "http://127.0.0.1:5555")!
    private let groceries = TodoGroup(id: 1, name: "Groceries")
    private let work = TodoGroup(id: 2, name: "Work")
    private let groceriesJSON = #"{"id":1,"name":"Groceries"}"#
    private let workJSON = #"{"id":2,"name":"Work"}"#
    private let lengthError = "Group name must be 1-50 characters"
    private let takenError = "A group with this name already exists"

    private func model(_ transport: any HTTPTransport) -> TodoListModel {
        TodoListModel(client: APIClient(baseURL: base, transport: transport))
    }

    /// A launched model. POSTs get `replies` in order; one POST too many fails like a lost connection.
    private func loaded(todos: String = "[]", groups: String = "[]", replies: [Reply] = []) async -> (TodoListModel, StubTransport) {
        let queue = ReplyQueue(replies)
        let stub = StubTransport { request in
            if request.httpMethod == "POST" { return try queue.next(for: request) }
            return try Reply.json(200, request.url?.path == "/groups" ? groups : todos).response(to: request)
        }
        let m = model(stub)
        await m.loadOnLaunch()
        return (m, stub)
    }

    /// A launched model with no groups whose POSTs are held; the expectation is met once `posts` have arrived.
    private func gated(todos: String = "[]", posts: Int) async -> (TodoListModel, GatedTransport, XCTestExpectation) {
        let arrived = expectation(description: "POSTs arrived")
        arrived.expectedFulfillmentCount = posts
        let gate = GatedTransport(listBody: todos) { arrived.fulfill() }
        let m = model(gate)
        await m.loadOnLaunch()
        return (m, gate, arrived)
    }

    /// Every POST as "path body", in the order sent.
    private func posts(_ requests: [URLRequest]) -> [String] {
        requests.filter { $0.httpMethod == "POST" }
            .map { "\($0.url?.path ?? "?") \(String(decoding: $0.httpBody ?? Data(), as: UTF8.self))" }
    }

    private func postObjects(_ stub: StubTransport) throws -> [NSDictionary] {
        try stub.requests.filter { $0.httpMethod == "POST" }.map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap($0.httpBody)) as? NSDictionary)
        }
    }

    // MARK: Create a group

    func testAC62CreateGroupAppendsTrimmedGroupAndClearsField() async {
        let (m, stub) = await loaded(groups: "[\(groceriesJSON)]", replies: [.json(201, workJSON)])
        m.newGroupName = "  Work  "
        await m.createGroup()
        XCTAssertEqual(m.groups, [groceries, work])
        XCTAssertEqual(m.newGroupName, "")
        XCTAssertNil(m.groupError)
        XCTAssertEqual(posts(stub.requests), [#"/groups {"name":"Work"}"#])
    }

    func testAC63FiftyOneEmojiCreateNothingAndFiftyCreateAGroup() async {
        let fifty = String(repeating: "👍", count: 50)
        let (m, stub) = await loaded(replies: [.json(201, #"{"id":1,"name":"\#(fifty)"}"#)])
        m.newGroupName = fifty + "👍"
        await m.createGroup()
        XCTAssertEqual(m.groupError, lengthError)
        XCTAssertEqual(m.groups, [])
        XCTAssertEqual(posts(stub.requests), [])

        m.newGroupName = fifty
        await m.createGroup()
        XCTAssertNil(m.groupError)
        XCTAssertEqual(m.groups, [TodoGroup(id: 1, name: fifty)])
        XCTAssertEqual(posts(stub.requests), [#"/groups {"name":"\#(fifty)"}"#])
    }

    func testAC64EmptyOrWhitespaceNameSendsNothing() async {
        let (m, stub) = await loaded(groups: "[\(groceriesJSON)]", replies: [.json(201, workJSON)])
        for name in ["", "   "] {
            m.newGroupName = name
            await m.createGroup()
            XCTAssertNil(m.groupError, name.debugDescription)
            XCTAssertEqual(m.newGroupName, name)
            XCTAssertEqual(m.groups, [groceries], name.debugDescription)
        }
        XCTAssertEqual(posts(stub.requests), [])
    }

    func testAC65TooLongNameShowsErrorKeepsTextAndEditingHidesIt() async {
        let (m, _) = await loaded()
        let long = String(repeating: "a", count: 51)
        m.newGroupName = long
        await m.createGroup()
        XCTAssertEqual(m.groupError, lengthError)
        XCTAssertEqual(m.newGroupName, long)
        m.newGroupName = long
        XCTAssertEqual(m.groupError, lengthError)
        m.newGroupName = String(repeating: "a", count: 50)
        XCTAssertNil(m.groupError)
    }

    func testAC66DuplicateNameShowsErrorAndKeepsText() async {
        let (m, _) = await loaded(groups: "[\(groceriesJSON)]")
        m.newGroupName = " groceries "
        await m.createGroup()
        XCTAssertEqual(m.groupError, takenError)
        XCTAssertEqual(m.newGroupName, " groceries ")
        XCTAssertEqual(m.groups, [groceries])

        let (accents, stub) = await loaded(groups: #"[{"id":1,"name":"Cafe"}]"#, replies: [.json(201, #"{"id":2,"name":"Café"}"#)])
        accents.newGroupName = "Café"
        await accents.createGroup()
        XCTAssertNil(accents.groupError)
        XCTAssertEqual(accents.groups, [TodoGroup(id: 1, name: "Cafe"), TodoGroup(id: 2, name: "Café")])
        XCTAssertEqual(posts(stub.requests), [#"/groups {"name":"Café"}"#])
    }

    func testAC67LocalCheckFailuresSendNoPost() async {
        let (m, stub) = await loaded(groups: "[\(groceriesJSON)]", replies: [.json(201, workJSON), .json(201, workJSON)])
        m.newGroupName = "groceries"
        await m.createGroup()
        XCTAssertEqual(m.groupError, takenError)
        m.newGroupName = String(repeating: "a", count: 51)
        await m.createGroup()
        XCTAssertEqual(m.groupError, lengthError)
        XCTAssertEqual(posts(stub.requests), [])
    }

    func testAC66DuplicateOfAGroupCreatedInThisSessionIsRejected() async {
        let (m, stub) = await loaded(replies: [.json(201, groceriesJSON), .json(201, #"{"id":2,"name":"groceries"}"#)])
        m.newGroupName = "Groceries"
        await m.createGroup()
        m.newGroupName = "groceries"
        await m.createGroup()
        XCTAssertEqual(m.groupError, takenError)
        XCTAssertEqual(m.groups, [groceries])
        XCTAssertEqual(posts(stub.requests), [#"/groups {"name":"Groceries"}"#])
    }

    func testAC75CreatingFirstGroupReplacesEmptyState() async {
        let (m, _) = await loaded(replies: [.json(201, workJSON)])
        XCTAssertEqual(m.groupedContent, .empty)
        m.newGroupName = "Work"
        await m.createGroup()
        XCTAssertEqual(m.groupedContent, .grouped(ungrouped: [], sections: [GroupSection(group: work, todos: [])]))
    }

    func testAC96CreateGroupIsNotOptimisticAndRepeatTapsSendOnce() async {
        let (m, gate, arrived) = await gated(posts: 1)
        m.newGroupName = "Groceries"
        let first = Task { await m.createGroup() }
        await fulfillment(of: [arrived], timeout: 5)
        XCTAssertEqual(m.groups, [])
        XCTAssertEqual(m.newGroupName, "Groceries")
        XCTAssertTrue(m.isCreatingGroup)
        await m.createGroup()
        await m.createGroup()
        gate.release(path: "/groups", status: 201, body: groceriesJSON)
        await first.value
        XCTAssertEqual(m.groups, [groceries])
        XCTAssertFalse(m.isCreatingGroup)
        XCTAssertEqual(posts(gate.requests), [#"/groups {"name":"Groceries"}"#])
    }

    func testAC96AddAndCreateGroupInFlightTogetherBothLand() async {
        let replies = ["/todos": #"{"id":1,"title":"Buy milk","done":false}"#, "/groups": groceriesJSON]
        for order in [["/todos", "/groups"], ["/groups", "/todos"]] {
            let (m, gate, arrived) = await gated(posts: 2)
            m.draft = "Buy milk"
            m.newGroupName = "Groceries"
            let tasks = ["/todos": Task { await m.add() }, "/groups": Task { await m.createGroup() }]
            await fulfillment(of: [arrived], timeout: 5)
            for path in order {
                gate.release(path: path, status: 201, body: replies[path]!)
                await tasks[path]!.value
            }
            XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Buy milk", done: false)]), "\(order)")
            XCTAssertEqual(m.groups, [groceries], "\(order)")
        }
    }

    func testAC97ServerRejectionShowsAPIMessageAndKeepsText() async {
        let (m, _) = await loaded(replies: [
            .json(409, #"{"error":"group already exists"}"#),
            .json(400, #"{"error":"group name must be 1-50 characters"}"#),
            .json(201, groceriesJSON),
        ])
        m.newGroupName = "Groceries"
        await m.createGroup()
        XCTAssertEqual(m.groupError, "group already exists")
        XCTAssertEqual(m.newGroupName, "Groceries")
        XCTAssertEqual(m.groups, [])
        XCTAssertEqual(m.state, .loaded([]))
        XCTAssertNil(m.addError)
        m.newGroupName = "Grocerie"
        XCTAssertNil(m.groupError)

        m.newGroupName = "Groceries"
        await m.createGroup()
        XCTAssertEqual(m.groupError, "group name must be 1-50 characters")
        await m.createGroup()
        XCTAssertNil(m.groupError)
        XCTAssertEqual(m.groups, [groceries])
    }

    func testAC98OtherFailuresShowServerDown() async {
        let failures: [(String, Reply)] = [
            ("500", .json(500, "{}")),
            ("timeout", .failure(.timedOut)),
            ("201 not json", .json(201, "not json")),
            ("409 not json", .json(409, "not json")),
        ]
        for (label, failure) in failures {
            let (m, _) = await loaded(replies: [failure])
            m.newGroupName = "Groceries"
            await m.createGroup()
            XCTAssertEqual(m.state, .serverDown, label)
            XCTAssertNil(m.groupError, label)
            XCTAssertFalse(m.isCreatingGroup, label)
        }
    }

    func testAC98LateGroupSuccessDoesNotHideServerDown() async {
        let (m, gate, arrived) = await gated(todos: #"[{"id":1,"title":"Buy milk","done":false}]"#, posts: 2)
        m.newGroupName = "Groceries"
        let create = Task { await m.createGroup() }
        let complete = Task { await m.complete(1) }
        await fulfillment(of: [arrived], timeout: 5)
        gate.release(path: "/todos/1/complete", status: 500, body: "{}")
        await complete.value
        XCTAssertEqual(m.state, .serverDown)
        gate.release(path: "/groups", status: 201, body: groceriesJSON)
        await create.value
        XCTAssertEqual(m.state, .serverDown)
        XCTAssertEqual(m.groups, [])
    }

    func testAC98CreateGroupBeforeLoadOrWhenDownSendsNothing() async {
        let loadingStub = StubTransport(status: 201, body: groceriesJSON)
        let loading = model(loadingStub)
        loading.newGroupName = "Groceries"
        await loading.createGroup()
        XCTAssertEqual(loadingStub.requests.count, 0)
        XCTAssertEqual(loading.state, .loading)

        let downStub = StubTransport(status: 500, body: "")
        let down = model(downStub)
        await down.loadOnLaunch()
        down.newGroupName = "Groceries"
        await down.createGroup()
        XCTAssertEqual(posts(downStub.requests), [])
        XCTAssertEqual(down.state, .serverDown)
    }

    // MARK: Add to the picked group

    func testAC68PickerStartsOnNoGroupAndCreatingDoesNotChangeIt() async {
        let (m, _) = await loaded(replies: [.json(201, groceriesJSON), .json(201, workJSON), .json(201, #"{"id":3,"name":"Home"}"#)])
        XCTAssertNil(m.selectedGroupID)
        for name in ["Groceries", "Work"] {
            m.newGroupName = name
            await m.createGroup()
            XCTAssertNil(m.selectedGroupID, name)
        }
        m.selectedGroupID = 2
        m.newGroupName = "Home"
        await m.createGroup()
        XCTAssertEqual(m.groups.map(\.name), ["Groceries", "Work", "Home"])
        XCTAssertEqual(m.selectedGroupID, 2)
    }

    func testAC69AddKeepsThePickedGroup() async throws {
        let (m, stub) = await loaded(groups: "[\(groceriesJSON)]", replies: [
            .json(201, #"{"id":1,"title":"Buy milk","done":false,"groupId":1}"#),
            .json(201, #"{"id":2,"title":"Buy eggs","done":false,"groupId":1}"#),
        ])
        m.selectedGroupID = 1
        for title in ["Buy milk", "Buy eggs"] {
            m.draft = title
            await m.add()
            XCTAssertEqual(m.selectedGroupID, 1, title)
        }
        XCTAssertEqual(m.state, .loaded([
            Todo(id: 1, title: "Buy milk", done: false, groupId: 1),
            Todo(id: 2, title: "Buy eggs", done: false, groupId: 1),
        ]))
        XCTAssertEqual(try postObjects(stub), [["title": "Buy milk", "groupId": 1], ["title": "Buy eggs", "groupId": 1]])
    }

    func testAC79AddAndCreateDuringSearchKeepQueryAndHideNonMatches() async {
        let milk = Todo(id: 1, title: "Buy milk", done: false, groupId: 1)
        let email = Todo(id: 2, title: "Email boss", done: false, groupId: 2)
        let dad = Todo(id: 3, title: "Call dad", done: false, groupId: 1)
        let (m, stub) = await loaded(
            todos: #"[{"id":1,"title":"Buy milk","done":false,"groupId":1},{"id":2,"title":"Email boss","done":false,"groupId":2}]"#,
            groups: "[\(groceriesJSON),\(workJSON)]",
            replies: [.json(201, #"{"id":3,"title":"Call dad","done":false,"groupId":1}"#), .json(201, #"{"id":3,"name":"Home"}"#)]
        )
        m.searchText = "milk"
        m.selectedGroupID = 1
        m.draft = "Call dad"
        await m.add()
        m.newGroupName = "Home"
        await m.createGroup()
        XCTAssertEqual(posts(stub.requests).count, 2)
        XCTAssertEqual(m.searchText, "milk")
        XCTAssertEqual(m.groupedContent, .grouped(ungrouped: [], sections: [GroupSection(group: groceries, todos: [milk])]))
        m.searchText = ""
        XCTAssertEqual(m.groupedContent, .grouped(ungrouped: [], sections: [
            GroupSection(group: groceries, todos: [milk, dad]),
            GroupSection(group: work, todos: [email]),
            GroupSection(group: TodoGroup(id: 3, name: "Home"), todos: []),
        ]))
    }

    func testAC99AddSendsGroupIdOnlyWhenPicked() async throws {
        let (picked, pickedStub) = await loaded(groups: "[\(groceriesJSON)]",
                                                replies: [.json(201, #"{"id":1,"title":"Buy milk","done":false,"groupId":1}"#)])
        picked.selectedGroupID = 1
        picked.draft = "Buy milk"
        await picked.add()
        XCTAssertEqual(try postObjects(pickedStub), [["title": "Buy milk", "groupId": 1]])

        let (none, noneStub) = await loaded(groups: "[\(groceriesJSON)]",
                                            replies: [.json(201, #"{"id":1,"title":"Buy milk","done":false,"groupId":null}"#)])
        none.draft = "Buy milk"
        await none.add()
        XCTAssertEqual(posts(noneStub.requests), [#"/todos {"title":"Buy milk"}"#])
    }

    func testAC100GroupNotFoundShowsUnderTaskFieldAndKeepsText() async {
        let (m, _) = await loaded(
            todos: #"[{"id":1,"title":"Call mom","done":false,"groupId":null}]"#,
            groups: "[\(groceriesJSON)]",
            replies: [.json(400, #"{"error":"group not found"}"#), .json(201, #"{"id":2,"title":"Buy milk","done":false,"groupId":null}"#)]
        )
        let mom = Todo(id: 1, title: "Call mom", done: false)
        m.selectedGroupID = 1
        m.draft = "Buy milk"
        await m.add()
        XCTAssertEqual(m.addError, "group not found")
        XCTAssertNil(m.groupError)
        XCTAssertEqual(m.draft, "Buy milk")
        XCTAssertEqual(m.state, .loaded([mom]))
        XCTAssertEqual(m.selectedGroupID, 1)

        m.selectedGroupID = nil
        await m.add()
        XCTAssertNil(m.addError)
        XCTAssertEqual(m.state, .loaded([mom, Todo(id: 2, title: "Buy milk", done: false)]))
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

/// Hands out its replies in order.
private final class ReplyQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var replies: [Reply]

    init(_ replies: [Reply]) { self.replies = replies }

    func next(for request: URLRequest) throws -> (Data, URLResponse) {
        let reply = lock.withLock { replies.isEmpty ? .failure(.networkConnectionLost) : replies.removeFirst() }
        return try reply.response(to: request)
    }
}
