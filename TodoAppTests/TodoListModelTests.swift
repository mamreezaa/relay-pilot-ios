import XCTest
@testable import TodoApp

@MainActor
final class TodoListModelTests: XCTestCase {
    private let base = URL(string: "http://127.0.0.1:5555")!
    private let twoTasks = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]"#

    private func model(_ stub: StubTransport) -> TodoListModel {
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
}
