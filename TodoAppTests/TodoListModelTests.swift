import XCTest
@testable import TodoApp

@MainActor
final class TodoListModelTests: XCTestCase {
    private let base = URL(string: "http://127.0.0.1:5555")!
    private let twoTasks = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]"#

    private func model(_ stub: any HTTPTransport) -> TodoListModel {
        TodoListModel(client: APIClient(baseURL: base, transport: stub))
    }

    func testAC23StateIsLoadingUntilFetchCompletes() {
        XCTAssertEqual(model(StubTransport(status: 200, body: "[]")).state, .loading)
    }

    func testAC23LoadOnLaunchFetchesExactlyOnce() async {
        let stub = StubTransport(status: 200, body: twoTasks)
        let m = model(stub)
        await m.loadOnLaunch()
        await m.loadOnLaunch()
        XCTAssertEqual(sentSorted(stub.requests), ["GET /groups", "GET /todos"])
    }

    // MARK: Groups at launch

    func testAC94LaunchRequestsEachListOnceAndKeepsGroups() async {
        let tasks = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1},{"id":2,"title":"Call mom","done":true}]"#
        let stub = StubTransport(status: 200, body: tasks, groupsBody: #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#)
        let m = model(stub)
        await m.loadOnLaunch()
        await m.loadOnLaunch()
        XCTAssertEqual(sentSorted(stub.requests), ["GET /groups", "GET /todos"])
        XCTAssertEqual(m.groups, [TodoGroup(id: 1, name: "Groceries"), TodoGroup(id: 2, name: "Work")])
        XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Buy milk", done: false, groupId: 1), Todo(id: 2, title: "Call mom", done: true)]))
    }

    /// Starts `loadOnLaunch` with `held` GETs gated; returns once every held request has arrived.
    private func launchHolding(_ held: Set<String>, todos: String = "[]") async -> (TodoListModel, GatedTransport, Task<Void, Never>) {
        let arrived = expectation(description: "held GETs arrived")
        arrived.expectedFulfillmentCount = held.count
        let gate = GatedTransport(listBody: todos, heldGETPaths: held) { arrived.fulfill() }
        let m = model(gate)
        let task = Task { await m.loadOnLaunch() }
        await fulfillment(of: [arrived], timeout: 5)
        return (m, gate, task)
    }

    /// Polls `condition` until true or `timeout` passes; on timeout fails the test at the caller's line and returns false.
    private func waitUntil(_ description: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line,
                           _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline {
                XCTFail("timed out waiting for \(description)", file: file, line: line)
                return false
            }
            await Task.yield()
        }
        return true
    }

    /// Frees every held request so the load task can finish and no continuation is leaked.
    private func releaseAll(_ gate: GatedTransport, _ paths: [String]) {
        for path in paths { gate.release(path: path, status: 500, body: "{}") }
    }

    func testAC94StaysLoadingUntilBothListsArrive() async {
        let tasks = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#
        let groups = #"[{"id":1,"name":"Groceries"}]"#
        for held in ["/groups", "/todos"] {
            let (m, gate, task) = await launchHolding([held], todos: tasks)
            guard await waitUntil("both requests to be sent", { gate.requests.count >= 2 }) else {
                releaseAll(gate, [held])
                await task.value
                return
            }
            // "Sent" is not "processed": give the model time to handle the response that is not held.
            try? await Task.sleep(for: .milliseconds(100))
            XCTAssertEqual(m.state, .loading, held)
            XCTAssertEqual(m.groups, [], held)
            gate.release(path: held, status: 200, body: held == "/groups" ? groups : tasks)
            await task.value
            XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Buy milk", done: false, groupId: 1)]), held)
            // GatedTransport answers GET /groups with [] when it is not held.
            XCTAssertEqual(m.groups, held == "/groups" ? [TodoGroup(id: 1, name: "Groceries")] : [], held)
        }
    }

    func testAC95EitherLaunchFailureIsServerDown() async {
        let stubs = [
            StubTransport(status: 200, body: "[]", groupsStatus: 500, groupsBody: "{}"),
            StubTransport(status: 500, body: "{}"),
        ]
        for stub in stubs {
            let m = model(stub)
            await m.loadOnLaunch()
            XCTAssertEqual(m.state, .serverDown)
            XCTAssertNil(m.listContent)
            XCTAssertEqual(sentSorted(stub.requests), ["GET /groups", "GET /todos"])
        }
    }

    func testAC95FailureShowsServerDownWhileOtherRequestIsPending() async {
        for (failing, pending) in [("/todos", "/groups"), ("/groups", "/todos")] {
            let (m, gate, task) = await launchHolding(["/todos", "/groups"])
            gate.release(path: failing, status: 500, body: "{}")
            guard await waitUntil("server-down state (\(failing) failed)", { m.state == .serverDown }) else {
                releaseAll(gate, [pending])
                await task.value
                return
            }
            XCTAssertEqual(m.state, .serverDown, failing)
            gate.release(path: pending, status: 200, body: "[]")
            await task.value
            XCTAssertEqual(m.state, .serverDown, failing)
            XCTAssertEqual(sentSorted(gate.requests), ["GET /groups", "GET /todos"], failing)
        }
    }

    func testAC22LoadOnLaunchShowsTasksInAPIOrder() async {
        let m = model(StubTransport(status: 200, body: twoTasks))
        await m.loadOnLaunch()
        XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Buy milk", done: false), Todo(id: 2, title: "Call mom", done: true)]))
    }

    func testAC24LoadOnLaunchWithNoTasksIsLoadedEmpty() async {
        let m = model(StubTransport(status: 200, body: "[]"))
        await m.loadOnLaunch()
        XCTAssertEqual(m.state, .loaded([]))
    }

    func testAC32LoadOnLaunchFailureIsServerDown() async {
        let down = model(StubTransport(error: URLError(.cannotConnectToHost)))
        await down.loadOnLaunch()
        XCTAssertEqual(down.state, .serverDown)

        let bad = model(StubTransport(status: 500, body: ""))
        await bad.loadOnLaunch()
        XCTAssertEqual(bad.state, .serverDown)
    }

    // MARK: Add

    private let callMom = #"[{"id":1,"title":"Call mom","done":false}"#.appending("]")
    private let milk = #"{"id":2,"title":"Buy milk","done":false}"#
    private let tooLong = #"{"error":"title must be 1-200 characters"}"#
    private let mom = Todo(id: 1, title: "Call mom", done: false)
    private let milkTodo = Todo(id: 2, title: "Buy milk", done: false)

    /// The `GET /groups` answer every inline handler shares: no groups.
    private nonisolated static func emptyGroups(_ request: URLRequest) -> (Data, URLResponse)? {
        guard request.httpMethod == "GET", request.url?.path == "/groups" else { return nil }
        return (Data("[]".utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    private func loadedModel(postStatus: Int, postBody: String) async -> (TodoListModel, StubTransport) {
        let list = callMom
        let stub = StubTransport { request in
            if let groups = Self.emptyGroups(request) { return groups }
            if request.httpMethod == "POST" {
                return (Data(postBody.utf8), HTTPURLResponse(url: request.url!, statusCode: postStatus, httpVersion: nil, headerFields: nil)!)
            }
            return (Data(list.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let m = model(stub)
        await m.loadOnLaunch()
        return (m, stub)
    }

    /// Every recorded request as "METHOD /path", sorted, so exact lists can be compared.
    private func sentSorted(_ requests: [URLRequest]) -> [String] {
        requests.map { "\($0.httpMethod ?? "?") \($0.url?.path ?? "?")" }.sorted()
    }

    private func posts(_ stub: StubTransport) -> [URLRequest] {
        stub.requests.filter { $0.httpMethod == "POST" }
    }

    func testAC25AddAppendsCreatedTaskAtBottomAndClearsDraft() async {
        let (m, stub) = await loadedModel(postStatus: 201, postBody: milk)
        m.draft = "Buy milk"
        await m.add()
        XCTAssertEqual(m.state, .loaded([mom, milkTodo]))
        XCTAssertEqual(m.draft, "")
        XCTAssertNil(m.addError)
        XCTAssertEqual(posts(stub).count, 1)
    }

    func testAC26AddWithEmptyOrWhitespaceDraftSendsNothing() async {
        for draft in ["", "   "] {
            let (m, stub) = await loadedModel(postStatus: 201, postBody: milk)
            m.draft = draft
            await m.add()
            XCTAssertEqual(posts(stub).count, 0)
            XCTAssertEqual(m.state, .loaded([mom]))
            XCTAssertNil(m.addError)
            XCTAssertEqual(m.draft, draft)
        }
    }

    func testAC26AddBeforeListLoadsOrWhenServerDownSendsNothing() async {
        let loadingStub = StubTransport(status: 201, body: milk)
        let loading = model(loadingStub)
        loading.draft = "Buy milk"
        await loading.add()
        XCTAssertEqual(loadingStub.requests.count, 0)
        XCTAssertEqual(loading.state, .loading)

        let downStub = StubTransport(status: 500, body: "")
        let down = model(downStub)
        await down.loadOnLaunch()
        down.draft = "Buy milk"
        await down.add()
        XCTAssertEqual(sentSorted(downStub.requests), ["GET /groups", "GET /todos"])
        XCTAssertEqual(down.state, .serverDown)
    }

    func testAC27AddSendsTrimmedTitle() async throws {
        let (m, stub) = await loadedModel(postStatus: 201, postBody: milk)
        m.draft = "  Buy milk  "
        await m.add()
        let body = try XCTUnwrap(posts(stub).first?.httpBody)
        XCTAssertEqual(String(decoding: body, as: UTF8.self), #"{"title":"Buy milk"}"#)
    }

    func testAC27AddIsNotOptimistic() async {
        let arrived = expectation(description: "POST arrived")
        let gate = GatedTransport(listBody: callMom) { arrived.fulfill() }
        let m = model(gate)
        await m.loadOnLaunch()
        m.draft = "  Buy milk  "
        let task = Task { await m.add() }
        await fulfillment(of: [arrived], timeout: 5)
        XCTAssertEqual(m.state, .loaded([mom]))
        XCTAssertEqual(m.draft, "  Buy milk  ")
        gate.release(status: 201, body: milk)
        await task.value
        XCTAssertEqual(m.state, .loaded([mom, milkTodo]))
    }

    func testAC28Add400ShowsMessageKeepsDraftAndList() async {
        let (m, _) = await loadedModel(postStatus: 400, postBody: tooLong)
        let long = String(repeating: "a", count: 201)
        m.draft = long
        await m.add()
        XCTAssertEqual(m.addError, "title must be 1-200 characters")
        XCTAssertEqual(m.draft, long)
        XCTAssertEqual(m.state, .loaded([mom]))
    }

    func testAC28EditingDraftHidesMessage() async {
        let (m, _) = await loadedModel(postStatus: 400, postBody: tooLong)
        let long = String(repeating: "a", count: 201)
        m.draft = long
        await m.add()
        m.draft = long
        XCTAssertEqual(m.addError, "title must be 1-200 characters")
        m.draft = String(repeating: "a", count: 200)
        XCTAssertNil(m.addError)
    }

    func testAC28SuccessfulAddHidesPreviousMessage() async {
        let count = NSLock()
        nonisolated(unsafe) var n = 0
        let list = callMom, created = milk, bad = tooLong
        let stub = StubTransport { request in
            if let groups = Self.emptyGroups(request) { return groups }
            let status: Int, body: String
            if request.httpMethod == "POST" {
                let k = count.withLock { n += 1; return n }
                (status, body) = k == 1 ? (400, bad) : (201, created)
            } else {
                (status, body) = (200, list)
            }
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        let m = model(stub)
        await m.loadOnLaunch()
        m.draft = "Buy milk"
        await m.add()
        XCTAssertEqual(m.addError, "title must be 1-200 characters")
        await m.add()
        XCTAssertNil(m.addError)
        XCTAssertEqual(m.state, .loaded([mom, milkTodo]))
        XCTAssertEqual(m.draft, "")
    }

    // MARK: Complete, repeat taps, failures

    private let done1 = #"{"id":1,"title":"Buy milk","done":true}"#

    /// Loads `list` via GET; every POST goes through `postHandler`.
    private func scripted(list: String, post: @escaping @Sendable (URLRequest) throws -> (Data, URLResponse)) async -> (TodoListModel, StubTransport) {
        let stub = StubTransport { request in
            if let groups = Self.emptyGroups(request) { return groups }
            if request.httpMethod == "POST" { return try post(request) }
            return (Data(list.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let m = model(stub)
        await m.loadOnLaunch()
        return (m, stub)
    }

    private func gated(list: String, posts n: Int) async -> (TodoListModel, GatedTransport, XCTestExpectation) {
        let arrived = expectation(description: "POSTs arrived")
        arrived.expectedFulfillmentCount = n
        let gate = GatedTransport(listBody: list) { arrived.fulfill() }
        let m = model(gate)
        await m.loadOnLaunch()
        return (m, gate, arrived)
    }

    private func gatedPosts(_ gate: GatedTransport) -> [String] {
        gate.requests.filter { $0.httpMethod == "POST" }.map { $0.url!.path }
    }

    func testAC29CompleteMarksRowDoneInPlace() async {
        let body = done1
        let (m, stub) = await scripted(list: twoTasks) { r in reply(r, 200, body) }
        await m.complete(1)
        XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Buy milk", done: true), Todo(id: 2, title: "Call mom", done: true)]))
        XCTAssertEqual(sentSorted(stub.requests), ["GET /groups", "GET /todos", "POST /todos/1/complete"])
        XCTAssertEqual(posts(stub).map { $0.url!.path }, ["/todos/1/complete"])
    }

    func testAC29CompleteIsNotOptimistic() async {
        let (m, gate, arrived) = await gated(list: twoTasks, posts: 1)
        let task = Task { await m.complete(1) }
        await fulfillment(of: [arrived], timeout: 5)
        XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Buy milk", done: false), Todo(id: 2, title: "Call mom", done: true)]))
        XCTAssertEqual(m.completingIDs, [1])
        gate.release(path: "/todos/1/complete", status: 200, body: done1)
        await task.value
        XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Buy milk", done: true), Todo(id: 2, title: "Call mom", done: true)]))
        XCTAssertTrue(m.completingIDs.isEmpty)
    }

    func testAC30CompletingDoneRowSendsNothing() async {
        let body = done1
        let (m, stub) = await scripted(list: twoTasks) { r in reply(r, 200, body) }
        let before = m.state
        await m.complete(2)
        XCTAssertEqual(posts(stub).count, 0)
        XCTAssertEqual(m.state, before)
    }

    func testAC30CompleteWhenNotLoadedSendsNothing() async {
        let loadingStub = StubTransport(status: 200, body: done1)
        let loading = model(loadingStub)
        await loading.complete(1)
        XCTAssertEqual(loadingStub.requests.count, 0)
        XCTAssertEqual(loading.state, .loading)

        let downStub = StubTransport(status: 500, body: "")
        let down = model(downStub)
        await down.loadOnLaunch()
        await down.complete(1)
        XCTAssertEqual(sentSorted(downStub.requests), ["GET /groups", "GET /todos"])
        XCTAssertEqual(down.state, .serverDown)

        let body = done1
        let (m, stub) = await scripted(list: twoTasks) { r in reply(r, 200, body) }
        await m.complete(99)
        XCTAssertEqual(posts(stub).count, 0)
    }

    func testAC31RepeatCompleteWhileInFlightSendsOnce() async {
        let (m, gate, arrived) = await gated(list: twoTasks, posts: 1)
        let first = Task { await m.complete(1) }
        await fulfillment(of: [arrived], timeout: 5)
        await m.complete(1)
        await m.complete(1)
        XCTAssertEqual(gatedPosts(gate), ["/todos/1/complete"])
        gate.release(path: "/todos/1/complete", status: 200, body: done1)
        await first.value
        XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "Buy milk", done: true), Todo(id: 2, title: "Call mom", done: true)]))
        XCTAssertEqual(gatedPosts(gate).count, 1)
    }

    func testAC31RepeatAddWhileInFlightSendsOnce() async {
        let (m, gate, arrived) = await gated(list: callMom, posts: 1)
        m.draft = "Buy milk"
        let first = Task { await m.add() }
        await fulfillment(of: [arrived], timeout: 5)
        await m.add()
        await m.add()
        XCTAssertEqual(gatedPosts(gate).count, 1)
        gate.release(path: "/todos", status: 201, body: milk)
        await first.value
        XCTAssertEqual(m.state, .loaded([mom, milkTodo]))
        XCTAssertFalse(m.isAdding)
    }

    func testAC31OtherRowCanCompleteWhileOneIsInFlight() async {
        let list = #"[{"id":1,"title":"A","done":false},{"id":3,"title":"C","done":false}]"#
        let (m, gate, arrived) = await gated(list: list, posts: 2)
        let t1 = Task { await m.complete(1) }
        let t3 = Task { await m.complete(3) }
        await fulfillment(of: [arrived], timeout: 5)
        XCTAssertEqual(Set(gatedPosts(gate)), ["/todos/1/complete", "/todos/3/complete"])
        XCTAssertEqual(gatedPosts(gate).count, 2)
        XCTAssertEqual(m.completingIDs, [1, 3])
        gate.release(path: "/todos/3/complete", status: 200, body: #"{"id":3,"title":"C","done":true}"#)
        gate.release(path: "/todos/1/complete", status: 200, body: #"{"id":1,"title":"A","done":true}"#)
        await t1.value
        await t3.value
        XCTAssertEqual(m.state, .loaded([Todo(id: 1, title: "A", done: true), Todo(id: 3, title: "C", done: true)]))
    }

    func testAC31AddWorksAgainAfterRejectedAdd() async {
        let count = NSLock()
        nonisolated(unsafe) var n = 0
        let bad = tooLong, created = milk
        let (m, stub) = await scripted(list: callMom) { r in
            let k = count.withLock { n += 1; return n }
            return k == 1 ? reply(r, 400, bad) : reply(r, 201, created)
        }
        m.draft = "Buy milk"
        await m.add()
        XCTAssertFalse(m.isAdding)
        XCTAssertEqual(m.state, .loaded([mom]))
        await m.add()
        XCTAssertFalse(m.isAdding)
        XCTAssertEqual(posts(stub).count, 2)
        XCTAssertEqual(m.state, .loaded([mom, milkTodo]))
    }

    func testAC33AddFailureIsServerDown() async {
        let failures: [@Sendable (URLRequest) throws -> (Data, URLResponse)] = [
            { _ in throw URLError(.cannotConnectToHost) },
            { _ in throw URLError(.timedOut) },
            { r in reply(r, 500, "") },
            { r in reply(r, 201, "not json") },
        ]
        for failure in failures {
            let (m, _) = await scripted(list: callMom, post: failure)
            m.draft = "Buy milk"
            await m.add()
            XCTAssertEqual(m.state, .serverDown)
            XCTAssertFalse(m.isAdding)
        }
    }

    func testAC33CompleteFailureIsServerDown() async {
        let failures: [@Sendable (URLRequest) throws -> (Data, URLResponse)] = [
            { _ in throw URLError(.cannotConnectToHost) },
            { _ in throw URLError(.timedOut) },
            { r in reply(r, 500, "") },
            { r in reply(r, 200, "not json") },
            { r in reply(r, 404, #"{"error":"not found"}"#) },
        ]
        for failure in failures {
            let (m, _) = await scripted(list: twoTasks, post: failure)
            await m.complete(1)
            XCTAssertEqual(m.state, .serverDown)
            XCTAssertTrue(m.completingIDs.isEmpty)
        }
    }

    func testAC33LateSuccessDoesNotHideServerDown() async {
        let (m, gate, arrived) = await gated(list: twoTasks, posts: 2)
        m.draft = "Buy milk"
        let c = Task { await m.complete(1) }
        let a = Task { await m.add() }
        await fulfillment(of: [arrived], timeout: 5)
        gate.release(path: "/todos", status: 500, body: "")
        await a.value
        XCTAssertEqual(m.state, .serverDown)
        gate.release(path: "/todos/1/complete", status: 200, body: done1)
        await c.value
        XCTAssertEqual(m.state, .serverDown)
    }

    // MARK: Search text

    private let searchList = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":false}]"#

    func testAC57ChangingSearchTextSendsNoRequest() async {
        let stub = StubTransport(status: 200, body: twoTasks)
        let m = model(stub)
        await m.loadOnLaunch()
        let milkTodo = Todo(id: 1, title: "Buy milk", done: false)
        let both = [milkTodo, Todo(id: 2, title: "Call mom", done: true)]
        m.searchText = "milk"
        XCTAssertEqual(m.listContent, .todos([milkTodo]))
        m.searchText = "xyz"
        XCTAssertEqual(m.listContent, .noMatch)
        m.searchText = ""
        XCTAssertEqual(m.listContent, .todos(both))
        XCTAssertEqual(sentSorted(stub.requests), ["GET /groups", "GET /todos"])
    }

    func testAC58ListContentIsNilUnlessLoaded() async {
        let loading = model(StubTransport(status: 200, body: "[]"))
        XCTAssertNil(loading.listContent)

        let down = model(StubTransport(error: URLError(.cannotConnectToHost)))
        await down.loadOnLaunch()
        down.searchText = "milk"
        XCTAssertEqual(down.state, .serverDown)
        XCTAssertNil(down.listContent)
    }

    func testAC53SearchTextStartsEmpty() {
        XCTAssertEqual(model(StubTransport(status: 200, body: "[]")).searchText, "")
    }

    func testAC56AddDuringSearchKeepsSearchTextAndHidesNonMatch() async {
        let list = searchList
        let (m, _) = await scripted(list: list) { r in reply(r, 201, #"{"id":3,"title":"Call dad","done":false}"#) }
        m.searchText = "milk"
        m.draft = "Call dad"
        await m.add()
        XCTAssertEqual(m.searchText, "milk")
        XCTAssertEqual(m.listContent, .todos([Todo(id: 1, title: "Buy milk", done: false)]))
        guard case .loaded(let todos) = m.state else { return XCTFail("not loaded") }
        XCTAssertEqual(todos.count, 3)
        m.searchText = ""
        guard case .todos(let all) = m.listContent else { return XCTFail("no todos") }
        XCTAssertEqual(all.map(\.id), [1, 2, 3])
    }

    func testAC56RejectedAddKeepsSearchText() async {
        let list = searchList, bad = tooLong
        let (m, _) = await scripted(list: list) { r in reply(r, 400, bad) }
        m.searchText = "milk"
        m.draft = "Call dad"
        await m.add()
        XCTAssertEqual(m.searchText, "milk")
        XCTAssertNotNil(m.addError)
    }

    func testAC47CompleteDuringSearchKeepsSearchTextAndRow() async {
        let list = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":false},{"id":3,"title":"Buy bread","done":false}]"#
        let body = done1
        let (m, _) = await scripted(list: list) { r in reply(r, 200, body) }
        m.searchText = "buy"
        await m.complete(1)
        XCTAssertEqual(m.searchText, "buy")
        XCTAssertEqual(m.listContent, .todos([Todo(id: 1, title: "Buy milk", done: true), Todo(id: 3, title: "Buy bread", done: false)]))
    }

    func testAC73CompleteKeepsTaskInItsGroup() async {
        let list = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1},{"id":3,"title":"Buy bread","done":false,"groupId":1}]"#
        let stub = StubTransport { request in
            if request.httpMethod == "GET", request.url?.path == "/groups" {
                return reply(request, 200, #"[{"id":1,"name":"Groceries"}]"#)
            }
            if request.httpMethod == "POST" {
                return reply(request, 200, #"{"id":1,"title":"Buy milk","done":true,"groupId":1}"#)
            }
            return reply(request, 200, list)
        }
        let m = model(stub)
        await m.loadOnLaunch()
        await m.complete(1)
        let groceries = TodoGroup(id: 1, name: "Groceries")
        XCTAssertEqual(m.groupedContent, .grouped(ungrouped: [], sections: [
            GroupSection(group: groceries, todos: [
                Todo(id: 1, title: "Buy milk", done: true, groupId: 1),
                Todo(id: 3, title: "Buy bread", done: false, groupId: 1),
            ]),
        ]))
        XCTAssertEqual(sentSorted(stub.requests), ["GET /groups", "GET /todos", "POST /todos/1/complete"])
    }

    func testAC95GroupedContentIsNilUnlessLoaded() async {
        let loading = model(StubTransport(status: 200, body: "[]"))
        XCTAssertNil(loading.groupedContent)

        let down = model(StubTransport(error: URLError(.cannotConnectToHost)))
        await down.loadOnLaunch()
        XCTAssertEqual(down.state, .serverDown)
        XCTAssertNil(down.groupedContent)
    }
}

private func reply(_ request: URLRequest, _ status: Int, _ body: String) -> (Data, URLResponse) {
    (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
}
