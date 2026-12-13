import XCTest

@MainActor
final class SearchFlowUITests: XCTestCase {
    private static let twoOpen = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":false}]"#
    private static let threeOpen = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":false},{"id":3,"title":"Buy bread","done":false}]"#

    private func typeQuery(_ app: XCUIApplication, _ text: String) {
        let field = element(app, "search-field")
        XCTAssertTrue(field.waitForExistence(timeout: 10), "search field missing")
        field.tap()
        field.typeText(text)
        XCTAssertEqual(field.value as? String, text)
    }

    private func waitForValue(_ element: XCUIElement, _ expected: String, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "value == %@", expected)
        let exp = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [exp], timeout: timeout) == .completed
    }

    func testAC47FilteredRowsKeepAPIOrderAndCompleteWorks() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.threeOpen))
        server.stub("POST", "/todos/1/complete", .init(status: 200, body: #"{"id":1,"title":"Buy milk","done":true}"#))
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 10))
        typeQuery(app, "buy")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-1").exists)
        XCTAssertTrue(element(app, "todo-title-3").exists)
        XCTAssertLessThan(element(app, "todo-title-1").frame.minY, element(app, "todo-title-3").frame.minY)
        element(app, "todo-title-1").tap()
        XCTAssertTrue(waitForValue(element(app, "todo-icon-1"), "checkmark.circle.fill"))
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 1)
        XCTAssertLessThan(element(app, "todo-title-1").frame.minY, element(app, "todo-title-3").frame.minY)
        keepScreenshot(app, named: "AC47 filtered order and complete")
    }

    func testAC53QueryIsNotKeptAcrossRelaunch() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoOpen))
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 10))
        typeQuery(app, "milk")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-1").exists)
        app.terminate()
        app.launch()
        let field = element(app, "search-field")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, "Search tasks")
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 5))
        keepScreenshot(app, named: "AC53 query not kept across relaunch")
    }

    func testAC56AddDuringSearchKeepsQueryAndHidesNonMatch() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoOpen))
        server.stub("POST", "/todos", .init(status: 201, body: #"{"id":3,"title":"Call dad","done":false}"#))
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 10))
        typeQuery(app, "milk")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        let newField = element(app, "new-task-field")
        newField.tap()
        newField.typeText("Call dad")
        XCTAssertEqual(newField.value as? String, "Call dad")
        element(app, "add-button").tap()
        let posted = NSPredicate { _, _ in server.requestCount("POST", "/todos") == 1 }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: posted, object: nil)], timeout: 5), .completed)
        XCTAssertEqual(server.requestCount("POST", "/todos"), 1)
        XCTAssertTrue(waitForValue(element(app, "search-field"), "milk"))
        XCTAssertTrue(element(app, "todo-title-1").exists)
        XCTAssertTrue(element(app, "todo-title-3").waitForNonExistence(timeout: 5))
        XCTAssertFalse(element(app, "todo-title-2").exists)
        clearText(element(app, "search-field"))
        XCTAssertTrue(element(app, "todo-title-3").waitForExistence(timeout: 5))
        XCTAssertTrue(element(app, "todo-title-1").exists)
        XCTAssertTrue(element(app, "todo-title-2").exists)
        keepScreenshot(app, named: "AC56 add during search")
    }

    func testAC57SearchingSendsNoRequest() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoOpen))
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 10))
        typeQuery(app, "milk")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5))
        clearText(element(app, "search-field"))
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 5))
        element(app, "search-field").typeText("xyz")
        XCTAssertTrue(element(app, "no-match").waitForExistence(timeout: 5))
        clearText(element(app, "search-field"))
        XCTAssertTrue(element(app, "todo-title-2").waitForExistence(timeout: 5))
        XCTAssertEqual(server.recordedRequests.count, 1)
        XCTAssertEqual(server.recordedRequests.first?.method, "GET")
        XCTAssertEqual(server.recordedRequests.first?.path, "/todos")
        keepScreenshot(app, named: "AC57 searching sends no request")
    }
}
