import XCTest

@MainActor
final class DeleteUITests: XCTestCase {
    private static let mom = #"{"id":4,"title":"Call mom","done":false,"groupId":null}"#
    private static let home = #"{"id":2,"name":"Home"}"#
    /// Only a broken guard would ask for it. With this answer the test then names that request instead of a server-down screen.
    private static let completedMilk = StubServer.Response(
        status: 200, body: #"{"id":1,"title":"Buy milk","done":true,"groupId":1}"#)

    func testAC168OneTapDeletesAnOpenAndADoneTask() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        for (title, id) in [("Buy milk", 1), ("Eggs", 3)] {
            app.buttons["Delete \(title)"].tap()
            XCTAssertTrue(element(app, "todo-title-\(id)").waitForNonExistence(timeout: 10), "\(title) stays")
            XCTAssertFalse(app.alerts.firstMatch.exists, "\(title) needs no question")
        }
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Groceries", "Buy bread", "Home"])
        XCTAssertEqual(changes(server), ["DELETE /todos/1", "DELETE /todos/3"])
        keepScreenshot(app, named: "qa-AC168")
    }

    func testAC175ItemBeingEditedHasNoPencilAndNoTrash() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        _ = openEdit(app, "Edit Buy milk")
        assertButtons(app, missing: ["Edit Buy milk", "Delete Buy milk"], present: ["Delete Buy bread", "Delete Groceries"])
        keepScreenshot(app, named: "qa-AC175")

        _ = openEdit(app, "Rename Groceries")
        assertButtons(app, missing: ["Rename Groceries", "Delete Groceries"], present: ["Delete Buy milk"])
        keepScreenshot(app, named: "AC175 group being renamed")
    }

    func testAC176DeletingSomethingElseKeepsTheEdit() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url, softwareKeyboard: true)

        let field = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "Oat milk")
        app.buttons["Delete Call mom"].tap()
        XCTAssertTrue(element(app, "todo-title-4").waitForNonExistence(timeout: 10), "Call mom stays")
        XCTAssertEqual(field.value as? String, "Oat milk", "after deleting a task")

        // 'Home' is behind the keyboard. Return in the search field hides it; in the edit field it would save.
        element(app, "search-field").tap()
        dismissKeyboard(app)
        app.buttons["Delete Home"].tap()
        XCTAssertTrue(heading(app, 2).waitForNonExistence(timeout: 10), "Home stays")
        XCTAssertEqual(field.value as? String, "Oat milk", "after deleting a group")

        let question = openQuestion(app, "Groceries")
        question.buttons["Cancel"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "the question stays")
        XCTAssertEqual(field.value as? String, "Oat milk", "after Cancel")
        XCTAssertEqual(changes(server), ["DELETE /todos/4", "DELETE /groups/2"])
        keepScreenshot(app, named: "qa-AC176")
    }

    func testAC177DeletingTheGroupOfTheEditedTaskEndsTheEdit() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        let field = openEdit(app, "Edit Buy milk")
        replaceEditText(app, with: "Oat milk")
        XCTAssertEqual(field.value as? String, "Oat milk")
        confirmGroceriesDelete(app, openQuestion(app, "Groceries"))
        XCTAssertFalse(field.exists, "the edit is still open")
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Home"])
        keepScreenshot(app, named: "qa-AC177")

        XCTAssertEqual(openEdit(app, "Edit Call mom").value as? String, "Call mom")
    }

    func testAC178GroupStaysWhenItsLastTaskIsDeleted() throws {
        let task = #"{"id":1,"title":"Email boss","done":false,"groupId":1}"#
        let (server, url) = try startServer()
        server.stub("DELETE", "/todos/1", .init(status: 200, body: task))
        let app = launchList(server, url, groups: #"[{"id":1,"name":"Work"}]"#, todos: "[\(task)]")

        app.buttons["Delete Email boss"].tap()
        let empty = element(app, "group-empty-1")
        XCTAssertTrue(empty.waitForExistence(timeout: 10), "the text of an empty group is missing")
        XCTAssertEqual(empty.label, "No tasks in this group.")
        XCTAssertEqual(textsTopToBottom(app), ["Work"])
        XCTAssertGreaterThanOrEqual(empty.frame.minY, heading(app, 1).frame.maxY, "the text must be under the heading")
        keepScreenshot(app, named: "qa-AC178")
    }

    func testAC179EmptyStateShowsWhenNothingIsLeft() throws {
        let (server, url) = try startServer()
        for (groups, todos, trashLabel, path, screenshot) in [
            ("[\(Self.home)]", "[]", "Delete Home", "/groups/2", "qa-AC179"),
            ("[]", "[\(Self.mom)]", "Delete Call mom", "/todos/4", "AC179 after the last task"),
        ] {
            server.stub("GET", "/groups", .init(status: 200, body: groups))
            server.stub("GET", "/todos", .init(status: 200, body: todos))
            server.stub("DELETE", path, .init(status: 200, body: path == "/groups/2" ? Self.home : Self.mom))
            let app = launchApp(apiBaseURL: url)

            let trash = app.buttons[trashLabel]
            XCTAssertTrue(trash.waitForExistence(timeout: 10), "no \(trashLabel)")
            trash.tap()
            let empty = element(app, "empty-state")
            XCTAssertTrue(empty.waitForExistence(timeout: 10), "no empty state after \(trashLabel)")
            XCTAssertEqual(empty.label, "Nothing to do. Add your first task.")
            keepScreenshot(app, named: screenshot)
            app.terminate()
        }
    }

    func testAC180NoMatchShowsWhenNoRemainingTaskMatches() throws {
        let (server, url) = try startServer()
        var app = launchGroceries(server, url)
        searchMilk(app)
        app.buttons["Delete Buy milk"].tap()
        assertNoMatch(app)
        keepScreenshot(app, named: "qa-AC180")
        app.terminate()

        app = launchGroceries(server, url)
        searchMilk(app)
        confirmGroceriesDelete(app, openQuestion(app, "Groceries"))
        assertNoMatch(app)
        keepScreenshot(app, named: "AC180 after a group delete")
        clearText(element(app, "search-field"))
        XCTAssertTrue(element(app, "todo-title-4").waitForExistence(timeout: 5), "the search was not cleared")
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Home"])
    }

    func testAC196ItemStaysUntilTheAnswerAndRepeatedTapsSendOneRequest() throws {
        // Spec example uses 5 s; the taps and checks take 4 s here, 10 s leaves room on a slower machine.
        let delay: TimeInterval = 10
        let (server, url) = try startServer()
        server.stub("POST", "/todos/1/complete", Self.completedMilk)
        let app = launchGroceries(server, url)
        server.stub("DELETE", "/todos/1", .init(
            status: 200, body: #"{"id":1,"title":"Buy milk","done":false,"groupId":1}"#, delay: delay))

        let firstTap = Date()
        for _ in 1...3 { app.buttons["Delete Buy milk"].tap() }
        element(app, "todo-title-1").tap()
        app.buttons["Edit Buy milk"].tap()
        XCTAssertEqual(changes(server), ["DELETE /todos/1"])
        XCTAssertFalse(element(app, "edit-field").exists, "the pencil opened a field")
        XCTAssertTrue(element(app, "todo-title-1").exists, "the task must wait for the answer")
        assertNothingShowsTheWait(app, ["edit-todo-1", "delete-todo-1"])
        pause(seconds: 1) // the pencil's press effect fades out first
        keepScreenshot(app, named: "qa-AC196")
        XCTAssertLessThan(Date().timeIntervalSince(firstTap), delay, "the answer came before the checks ended")

        XCTAssertTrue(element(app, "todo-title-1").waitForNonExistence(timeout: delay + 5), "the task stays")
        pause(seconds: 1) // a second request would be sent by now
        XCTAssertEqual(changes(server), ["DELETE /todos/1"])
    }

    func testAC198TasksOfAGroupBeingDeletedDoNotRespond() throws {
        let delay: TimeInterval = 15
        let (server, url) = try startServer()
        server.stub("POST", "/todos/1/complete", Self.completedMilk)
        let app = launchGroceries(server, url)
        server.stub("DELETE", "/groups/1", .init(status: 200, body: #"{"id":1,"name":"Groceries"}"#, delay: delay))

        let question = openQuestion(app, "Groceries")
        let confirmed = Date()
        question.buttons["Delete group"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "the question stays")
        for identifier in ["todo-title-1", "edit-todo-1", "delete-todo-1", "rename-group-1"] {
            element(app, identifier).tap()
            XCTAssertFalse(element(app, "edit-field").exists, "\(identifier) opened a field")
        }
        XCTAssertEqual(changes(server), ["DELETE /groups/1"])

        app.buttons["Delete Call mom"].tap()
        XCTAssertTrue(element(app, "todo-title-4").waitForNonExistence(timeout: 5), "Call mom stays")
        XCTAssertEqual(textsTopToBottom(app), ["Groceries", "Buy milk", "Buy bread", "Eggs", "Home"])
        assertNothingShowsTheWait(app, ["edit-todo-1", "delete-todo-1", "rename-group-1", "delete-group-1"])
        keepScreenshot(app, named: "qa-AC198")
        XCTAssertLessThan(Date().timeIntervalSince(confirmed), delay, "the answer came before the checks ended")

        XCTAssertTrue(heading(app, 1).waitForNonExistence(timeout: delay + 5), "Groceries stays")
        XCTAssertEqual(textsTopToBottom(app), ["Home"])
        XCTAssertEqual(changes(server), ["DELETE /groups/1", "DELETE /todos/4"])
    }

    func testAC201FailedDeleteReplacesTheScreen() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)
        server.stub("DELETE", "/todos/1", .init(status: 404, body: #"{"error":"not found"}"#))

        app.buttons["Delete Buy milk"].tap()
        XCTAssertTrue(element(app, "server-down").waitForExistence(timeout: 10), "server-down missing")
        XCTAssertEqual(app.staticTexts.allElementsBoundByIndex.map(\.label), ["Can't reach the server"])
        XCTAssertFalse(element(app, "todo-list").exists)
        XCTAssertEqual(app.textFields.count, 0)
        XCTAssertEqual(app.buttons.count, 0)
        keepScreenshot(app, named: "qa-AC201")
    }

    // MARK: - Helpers

    /// Every request that is not a GET as "METHOD path", oldest first.
    private func changes(_ server: StubServer) -> [String] {
        server.recordedRequests.filter { $0.method != "GET" }.map { "\($0.method) \($0.path)" }
    }

    private func assertButtons(_ app: XCUIApplication, missing: [String], present: [String]) {
        for label in missing { XCTAssertFalse(app.buttons[label].exists, "\(label) exists") }
        for label in present { XCTAssertTrue(app.buttons[label].exists, "\(label) is missing") }
    }

    /// No spinner shows, and the buttons are not greyed out.
    private func assertNothingShowsTheWait(_ app: XCUIApplication, _ buttons: [String]) {
        XCTAssertEqual(app.activityIndicators.count, 0, "a spinner shows")
        for identifier in buttons {
            XCTAssertTrue(app.buttons[identifier].isEnabled, "\(identifier) must not be greyed out")
        }
    }

    private func searchMilk(_ app: XCUIApplication) {
        type(app, "milk", into: "search-field")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5), "the search hides nothing")
        dismissKeyboard(app)
    }

    private func assertNoMatch(_ app: XCUIApplication) {
        let noMatch = element(app, "no-match")
        XCTAssertTrue(noMatch.waitForExistence(timeout: 10), "the no-match text is missing")
        XCTAssertEqual(noMatch.label, "No tasks match your search.")
    }
}
