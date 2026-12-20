import XCTest
@testable import TodoApp

/// Base class of the delete tests: the default lists of spec #21 and a launched model that shows them.
@MainActor
class DeleteTestCase: XCTestCase {
    let milk = Todo(id: 1, title: "Buy milk", done: false, groupId: 1)
    let bread = Todo(id: 2, title: "Buy bread", done: false, groupId: 1)
    let eggs = Todo(id: 3, title: "Eggs", done: true, groupId: 1)
    let mom = Todo(id: 4, title: "Call mom", done: false)
    let groceries = TodoGroup(id: 1, name: "Groceries")
    let home = TodoGroup(id: 2, name: "Home")

    /// Answers to a DELETE that must all show server-down. The last body decodes as a task and as a group.
    let failures: [Reply] = [
        .json(404, #"{"error":"not found"}"#),
        .json(500, "{}"),
        .failure(.networkConnectionLost),
        .failure(.timedOut),
        .json(200, "not json"),
        .json(200, #"{"id":9,"title":"Buy milk","done":false,"groupId":1,"name":"Groceries"}"#),
    ]

    /// `replies` are keyed "METHOD path", as in `StubTransport(replies:)`.
    func loaded(replies: [String: Reply] = [:]) async throws -> (TodoListModel, StubTransport) {
        let lists = try ["GET /todos": Reply.json(200, json([milk, bread, eggs, mom])), "GET /groups": .json(200, json([groceries, home]))]
        let stub = StubTransport(replies: lists.merging(replies) { $1 })
        return (await launched(stub), stub)
    }

    /// The same launched model, with every POST, PATCH and DELETE held.
    func gated() async throws -> (TodoListModel, GatedTransport) {
        let gate = try GatedTransport(listBody: json([milk, bread, eggs, mom]), groupsBody: json([groceries, home]))
        return (await launched(gate), gate)
    }

    private func launched(_ transport: any HTTPTransport) async -> TodoListModel {
        let m = TodoListModel(client: APIClient(baseURL: URL(string: "http://127.0.0.1:5555")!, transport: transport))
        await m.loadOnLaunch()
        return m
    }

    func json(_ value: some Encodable) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    /// Returns once the gate holds a request with this path, so `release` finds it. A test can wait several times.
    func waitUntilHeld(_ path: String, at gate: GatedTransport, file: StaticString = #filePath, line: UInt = #line) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !gate.isHolding(path: path) {
            guard ContinuousClock.now < deadline else {
                return XCTFail("no request to \(path) arrived", file: file, line: line)
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }

    /// Runs calls that must send nothing while the gate holds requests. They run in a `Task`, because a broken guard
    /// would leave them waiting for an answer: the test then fails after the timeout instead of hanging.
    func assertSendsNothing(to gate: GatedTransport, _ message: String = "", file: StaticString = #filePath, line: UInt = #line,
                            _ calls: @escaping @MainActor () async -> Void) async {
        let before = sent(gate.requests)
        let returned = XCTestExpectation(description: "the calls returned")
        Task {
            await calls()
            returned.fulfill()
        }
        let result = await XCTWaiter().fulfillment(of: [returned], timeout: 5)
        XCTAssertEqual(result, .completed, "the calls wait for an answer \(message)", file: file, line: line)
        XCTAssertEqual(sent(gate.requests), before, message, file: file, line: line)
    }

    /// Every request after the launch as "METHOD path", in the order sent.
    func sent(_ requests: [URLRequest]) -> [String] {
        requests.filter { $0.httpMethod != "GET" }.map { "\($0.httpMethod ?? "") \($0.url?.path ?? "")" }
    }
}
