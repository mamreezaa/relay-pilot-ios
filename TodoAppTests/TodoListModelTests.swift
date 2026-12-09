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
        XCTAssertEqual(stub.requests.count, 1)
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

    private func loadedModel(postStatus: Int, postBody: String) async -> (TodoListModel, StubTransport) {
        let list = callMom
        let stub = StubTransport { request in
            if request.httpMethod == "POST" {
                return (Data(postBody.utf8), HTTPURLResponse(url: request.url!, statusCode: postStatus, httpVersion: nil, headerFields: nil)!)
            }
            return (Data(list.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let m = model(stub)
        await m.loadOnLaunch()
        return (m, stub)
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
        XCTAssertEqual(downStub.requests.count, 1)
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
}
