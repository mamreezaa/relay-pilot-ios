import XCTest
@testable import TodoApp

final class APIClientTests: XCTestCase {
    private let base = URL(string: "http://127.0.0.1:5555")!

    func testAC21ListRequestIsGETTodosOnBaseURL() {
        let request = APIClient(baseURL: base, transport: StubTransport(status: 200, body: "[]")).listTodosRequest()
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:5555/todos")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
    }

    func testAC22FetchTodosDecodesTasksInAPIOrder() async throws {
        // AC2: this fixture is the merged backend's GET /todos contract (relay-pilot-backend S4); merge order itself is a QA process check.
        let stub = StubTransport(status: 200, body: #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]"#)
        let todos = try await APIClient(baseURL: base, transport: stub).fetchTodos()
        XCTAssertEqual(todos, [Todo(id: 1, title: "Buy milk", done: false), Todo(id: 2, title: "Call mom", done: true)])
        XCTAssertEqual(stub.requests.count, 1)
    }

    func testAC22FetchTodosIgnoresUnknownFields() async throws {
        let stub = StubTransport(status: 200, body: #"[{"id":1,"title":"A","done":false,"extra":7}]"#)
        let todos = try await APIClient(baseURL: base, transport: stub).fetchTodos()
        XCTAssertEqual(todos, [Todo(id: 1, title: "A", done: false)])
    }

    func testAC24FetchTodosDecodesEmptyArray() async throws {
        let stub = StubTransport(status: 200, body: "[]")
        let todos = try await APIClient(baseURL: base, transport: stub).fetchTodos()
        XCTAssertEqual(todos, [])
    }

    func testAC32FetchTodosMapsTransportErrorsToServerUnreachable() async {
        for code in [URLError.Code.cannotConnectToHost, .timedOut, .notConnectedToInternet] {
            let client = APIClient(baseURL: base, transport: StubTransport(error: URLError(code)))
            await assertServerUnreachable(client, "\(code)")
        }
    }

    func testAC32FetchTodosMapsUnexpectedResponsesToServerUnreachable() async {
        let cases: [(Int, String)] = [(500, "{}"), (404, #"{"error":"not found"}"#), (204, ""), (200, "not json"), (200, #"{"id":1}"#)]
        for (status, body) in cases {
            let client = APIClient(baseURL: base, transport: StubTransport(status: status, body: body))
            await assertServerUnreachable(client, "\(status) \(body)")
        }
    }

    func testAC32FetchTodosMapsNonHTTPResponseToServerUnreachable() async {
        let stub = StubTransport { request in
            (Data("[]".utf8), URLResponse(url: request.url!, mimeType: nil, expectedContentLength: 2, textEncodingName: nil))
        }
        await assertServerUnreachable(APIClient(baseURL: base, transport: stub), "non-HTTP")
    }

    func testAC94GroupsRequestIsGETGroupsOnBaseURL() {
        let request = APIClient(baseURL: base, transport: StubTransport(status: 200, body: "[]")).listGroupsRequest()
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:5555/groups")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
    }

    func testAC94FetchGroupsDecodesGroupsInAPIOrder() async throws {
        let stub = StubTransport(status: 200, body: "[]", groupsBody: #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]"#)
        let client = APIClient(baseURL: base, transport: stub)
        let groups = try await client.fetchGroups()
        XCTAssertEqual(groups, [TodoGroup(id: 1, name: "Groceries"), TodoGroup(id: 2, name: "Work")])

        let none = try await APIClient(baseURL: base, transport: StubTransport(status: 200, body: "[]")).fetchGroups()
        XCTAssertEqual(none, [])
    }

    func testAC94TaskGroupIdDecodesNumberNullAndMissing() async throws {
        let body = #"[{"id":1,"title":"A","done":false,"groupId":1},{"id":2,"title":"B","done":false,"groupId":null},{"id":3,"title":"C","done":false}]"#
        let todos = try await APIClient(baseURL: base, transport: StubTransport(status: 200, body: body)).fetchTodos()
        XCTAssertEqual(todos.map(\.groupId), [1, nil, nil])
    }

    func testAC95FetchGroupsMapsFailuresToServerUnreachable() async {
        var transports: [(String, StubTransport)] = []
        for code in [URLError.Code.cannotConnectToHost, .timedOut] {
            transports.append(("\(code)", StubTransport(error: URLError(code))))
        }
        let cases: [(Int, String)] = [(500, "{}"), (404, #"{"error":"not found"}"#), (200, "not json"), (200, #"{"id":1}"#)]
        for (status, body) in cases {
            transports.append(("\(status) \(body)", StubTransport(status: 200, body: "[]", groupsStatus: status, groupsBody: body)))
        }
        for (label, stub) in transports {
            do {
                _ = try await APIClient(baseURL: base, transport: stub).fetchGroups()
                XCTFail("expected throw for \(label)")
            } catch {
                XCTAssertEqual(error as? APIError, .serverUnreachable, label)
            }
        }
    }

    func testAC25CreateRequestIsPOSTTodosWithJSONTitle() {
        let request = APIClient(baseURL: base, transport: StubTransport(status: 201, body: "{}")).createTodoRequest(title: "Buy milk")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:5555/todos")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(String(data: request.httpBody!, encoding: .utf8), #"{"title":"Buy milk"}"#)
    }

    func testAC25CreateRequestEncodesSpecialCharactersAsJSON() throws {
        let title = #"a/b "c" \ 👍"#
        let request = APIClient(baseURL: base, transport: StubTransport(status: 201, body: "{}")).createTodoRequest(title: title)
        let object = try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: String]
        XCTAssertEqual(object, ["title": title])
        XCTAssertFalse(String(data: request.httpBody!, encoding: .utf8)!.contains(#"\/"#))
    }

    func testAC25CreateTodoDecodes201Task() async throws {
        let stub = StubTransport(status: 201, body: #"{"id":2,"title":"Buy milk","done":false}"#)
        let todo = try await APIClient(baseURL: base, transport: stub).createTodo(title: "Buy milk")
        XCTAssertEqual(todo, Todo(id: 2, title: "Buy milk", done: false))
        XCTAssertEqual(stub.requests.count, 1)
        XCTAssertEqual(stub.requests.first?.httpMethod, "POST")
    }

    func testAC28CreateTodoMaps400ToRejectedWithAPIMessage() async {
        let stub = StubTransport(status: 400, body: #"{"error":"title must be 1-200 characters"}"#)
        do {
            _ = try await APIClient(baseURL: base, transport: stub).createTodo(title: "")
            XCTFail("expected throw")
        } catch {
            XCTAssertEqual(error as? APIError, .rejected("title must be 1-200 characters"))
        }
    }

    func testAC28CreateTodo400WithoutErrorMessageIsServerUnreachable() async {
        for body in ["not json", "{}", #"{"error":42}"#] {
            let client = APIClient(baseURL: base, transport: StubTransport(status: 400, body: body))
            do {
                _ = try await client.createTodo(title: "x")
                XCTFail("expected throw for \(body)")
            } catch {
                XCTAssertEqual(error as? APIError, .serverUnreachable, body)
            }
        }
    }

    func testAC29CompleteRequestIsPOSTTodosIdComplete() {
        let request = APIClient(baseURL: base, transport: StubTransport(status: 200, body: "{}")).completeTodoRequest(id: 1)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:5555/todos/1/complete")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
        XCTAssertNil(request.httpBody)
    }

    func testAC29CompleteTodoDecodes200Task() async throws {
        let stub = StubTransport(status: 200, body: #"{"id":1,"title":"Buy milk","done":true}"#)
        let todo = try await APIClient(baseURL: base, transport: stub).completeTodo(id: 1)
        XCTAssertEqual(todo, Todo(id: 1, title: "Buy milk", done: true))
        XCTAssertEqual(stub.requests.count, 1)
        XCTAssertEqual(stub.requests.first?.httpMethod, "POST")
        XCTAssertEqual(stub.requests.first?.url?.path, "/todos/1/complete")
    }

    func testAC33CompleteTodoMapsFailuresToServerUnreachable() async {
        let transports: [(String, StubTransport)] = [
            ("cannotConnectToHost", StubTransport(error: URLError(.cannotConnectToHost))),
            ("timedOut", StubTransport(error: URLError(.timedOut))),
            ("500", StubTransport(status: 500, body: "{}")),
            ("200 not json", StubTransport(status: 200, body: "not json")),
            ("404", StubTransport(status: 404, body: #"{"error":"not found"}"#)),
            ("400", StubTransport(status: 400, body: #"{"error":"x"}"#)),
            ("id mismatch", StubTransport(status: 200, body: #"{"id":2,"title":"B","done":true}"#)),
        ]
        for (label, stub) in transports {
            do {
                _ = try await APIClient(baseURL: base, transport: stub).completeTodo(id: 1)
                XCTFail("expected throw for \(label)")
            } catch {
                XCTAssertEqual(error as? APIError, .serverUnreachable, label)
            }
        }
    }

    func testAC33CreateTodoMapsFailuresToServerUnreachable() async {
        let transports: [(String, StubTransport)] = [
            ("cannotConnectToHost", StubTransport(error: URLError(.cannotConnectToHost))),
            ("timedOut", StubTransport(error: URLError(.timedOut))),
            ("500", StubTransport(status: 500, body: "{}")),
            ("201 not json", StubTransport(status: 201, body: "not json")),
            ("404", StubTransport(status: 404, body: #"{"error":"not found"}"#)),
        ]
        for (label, stub) in transports {
            do {
                _ = try await APIClient(baseURL: base, transport: stub).createTodo(title: "x")
                XCTFail("expected throw for \(label)")
            } catch {
                XCTAssertEqual(error as? APIError, .serverUnreachable, label)
            }
        }
    }

    func testAC62CreateGroupRequestIsPOSTGroupsWithJSONName() {
        let request = APIClient(baseURL: base, transport: StubTransport(status: 201, body: "{}")).createGroupRequest(name: "Work")
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:5555/groups")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
        XCTAssertEqual(String(data: request.httpBody!, encoding: .utf8), #"{"name":"Work"}"#)
    }

    func testAC96CreateGroupDecodes201Group() async throws {
        let stub = StubTransport(status: 201, body: #"{"id":1,"name":"Groceries"}"#)
        let group = try await APIClient(baseURL: base, transport: stub).createGroup(name: "Groceries")
        XCTAssertEqual(group, TodoGroup(id: 1, name: "Groceries"))
        XCTAssertEqual(stub.requests.count, 1)
    }

    func testAC97CreateGroupMaps400And409ToRejectedWithAPIMessage() async {
        for (status, message) in [(409, "group already exists"), (400, "group name must be 1-50 characters")] {
            let stub = StubTransport(status: status, body: #"{"error":"\#(message)"}"#)
            do {
                _ = try await APIClient(baseURL: base, transport: stub).createGroup(name: "Groceries")
                XCTFail("expected throw for \(status)")
            } catch {
                XCTAssertEqual(error as? APIError, .rejected(message), "\(status)")
            }
        }
    }

    func testAC98CreateGroupMapsOtherFailuresToServerUnreachable() async {
        var transports: [(String, StubTransport)] = []
        for code in [URLError.Code.cannotConnectToHost, .timedOut] {
            transports.append(("\(code)", StubTransport(error: URLError(code))))
        }
        var cases: [(Int, String)] = [
            (500, "{}"), (404, #"{"error":"not found"}"#), (200, #"{"id":1,"name":"Groceries"}"#), (201, "not json"),
        ]
        for status in [400, 409] {
            for body in ["not json", "{}", #"{"error":42}"#] { cases.append((status, body)) }
        }
        for (status, body) in cases {
            transports.append(("\(status) \(body)", StubTransport(status: status, body: body)))
        }
        for (label, stub) in transports {
            do {
                _ = try await APIClient(baseURL: base, transport: stub).createGroup(name: "Groceries")
                XCTFail("expected throw for \(label)")
            } catch {
                XCTAssertEqual(error as? APIError, .serverUnreachable, label)
            }
        }
    }

    func testAC99CreateTodoBodyCarriesGroupIdOnlyWhenGiven() throws {
        let client = APIClient(baseURL: base, transport: StubTransport(status: 201, body: "{}"))
        let grouped = client.createTodoRequest(title: "Buy milk", groupId: 1)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: grouped.httpBody!) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["title", "groupId"])
        XCTAssertEqual(object["title"] as? String, "Buy milk")
        XCTAssertEqual(object["groupId"] as? Int, 1)

        let ungrouped = client.createTodoRequest(title: "Buy milk")
        XCTAssertEqual(String(data: ungrouped.httpBody!, encoding: .utf8), #"{"title":"Buy milk"}"#)
    }

    func testAC100CreateTodoMapsGroupNotFoundToRejected() async {
        let cases: [(Int, String, APIError)] = [
            (400, #"{"error":"group not found"}"#, .rejected("group not found")),
            (409, #"{"error":"group already exists"}"#, .serverUnreachable),
        ]
        for (status, body, expected) in cases {
            let stub = StubTransport(status: status, body: body)
            do {
                _ = try await APIClient(baseURL: base, transport: stub).createTodo(title: "Buy milk", groupId: 1)
                XCTFail("expected throw for \(status)")
            } catch {
                XCTAssertEqual(error as? APIError, expected, "\(status)")
            }
            XCTAssertEqual(stub.requests.first?.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["groupId"] as? Int, 1)
        }
    }

    private func assertServerUnreachable(_ client: APIClient, _ label: String, file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await client.fetchTodos()
            XCTFail("expected throw for \(label)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? APIError, .serverUnreachable, label, file: file, line: line)
        }
    }
}
