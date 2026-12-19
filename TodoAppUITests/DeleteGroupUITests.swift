import XCTest

@MainActor
final class DeleteGroupUITests: XCTestCase {
    private static let threeTasks = "Its 3 tasks will be deleted too. This can't be undone."

    func testAC195QuestionIsASystemAlertWithItsTwoButtons() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)
        let question = openQuestion(app, "Groceries")

        XCTAssertEqual(app.alerts.count, 1)
        XCTAssertEqual(question.staticTexts.allElementsBoundByIndex.map(\.label),
                       [#"Delete "Groceries"?"#, Self.threeTasks])
        XCTAssertEqual(question.buttons.allElementsBoundByIndex.map(\.label).sorted(), ["Cancel", "Delete group"])
        let cancel = question.buttons["Cancel"].frame, delete = question.buttons["Delete group"].frame
        XCTAssertTrue(cancel.maxX <= delete.minX || cancel.maxY <= delete.minY, "Cancel is not first: \(cancel), \(delete)")

        pause(seconds: 1) // the alert fades in
        XCTAssertTrue(hasRedPixel(app, in: delete), "'Delete group' is not red")
        XCTAssertFalse(hasRedPixel(app, in: cancel), "'Cancel' is red")
        keepScreenshot(app, named: "qa-AC195")
    }

    func testAC169EmptyGroupGoesWithoutAQuestion() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        app.buttons["Delete Home"].tap()
        XCTAssertTrue(heading(app, 2).waitForNonExistence(timeout: 10), "Home stays")
        XCTAssertFalse(app.alerts.firstMatch.exists, "an empty group needs no question")
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Groceries", "Buy milk", "Buy bread", "Eggs"])
        XCTAssertEqual(server.requestCount("DELETE", "/groups/2"), 1)
        XCTAssertEqual(deleteCount(server), 1)
        keepScreenshot(app, named: "qa-AC169")
    }

    func testAC170GroupWithTasksGoesAfterTheQuestion() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        let question = openQuestion(app, "Groceries")
        XCTAssertTrue(question.staticTexts[Self.threeTasks].exists, "the text is missing")
        XCTAssertEqual(question.buttons.allElementsBoundByIndex.map(\.label).sorted(), ["Cancel", "Delete group"])
        for id in 1...4 {
            XCTAssertTrue(element(app, "todo-title-\(id)").exists, "task \(id) went before the answer")
        }
        XCTAssertEqual(deleteCount(server), 0, "deleted before the answer")

        confirmGroceriesDelete(app, question)
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Home"])
        keepScreenshot(app, named: "qa-AC170")
    }

    func testAC171OneTaskIsSingular() throws {
        let (server, url) = try startServer()
        let app = launchList(server, url, groups: #"[{"id":1,"name":"Work"}]"#,
                             todos: #"[{"id":1,"title":"Email boss","done":false,"groupId":1}]"#)

        let question = openQuestion(app, "Work")
        XCTAssertTrue(question.staticTexts["Its 1 task will be deleted too. This can't be undone."].exists)
        pause(seconds: 1) // the alert fades in
        keepScreenshot(app, named: "qa-AC171")
    }

    func testAC172NumberIncludesTasksHiddenByTheSearch() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)
        type(app, "milk", into: "search-field")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5), "the search hides nothing")
        XCTAssertEqual(textsTopToBottom(app), ["Groceries", "Buy milk"])
        dismissKeyboard(app)

        let question = openQuestion(app, "Groceries")
        XCTAssertTrue(question.staticTexts[Self.threeTasks].exists, "the number leaves out hidden tasks")
        pause(seconds: 1) // the alert fades in
        keepScreenshot(app, named: "qa-AC172")

        confirmGroceriesDelete(app, question)
        clearText(element(app, "search-field"))
        XCTAssertTrue(element(app, "todo-title-4").waitForExistence(timeout: 5), "the search was not cleared")
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Home"])
        XCTAssertEqual(server.requestCount("GET", "/todos"), 1)
    }

    func testAC173CancelChangesNothing() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)
        let before = textsTopToBottom(app)
        XCTAssertEqual(before, ["Call mom", "Groceries", "Buy milk", "Buy bread", "Eggs", "Home"])

        let question = openQuestion(app, "Groceries")
        question.buttons["Cancel"].tap()
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "the question stays")
        pause(seconds: 1) // a delete would be sent and answered by now
        XCTAssertEqual(textsTopToBottom(app), before)
        XCTAssertEqual(deleteCount(server), 0)
        keepScreenshot(app, named: "qa-AC173")
    }

    func testAC174DeletedGroupLeavesThePicker() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos", .init(
            status: 201, body: #"{"id":5,"title":"Rice","done":false,"groupId":null}"#))
        var app = launchGroceries(server, url)

        pickGroup(app, "Groceries")
        confirmGroceriesDelete(app, openQuestion(app, "Groceries"))
        XCTAssertEqual(pickedGroup(app), "No group")
        XCTAssertEqual(pickerOptions(app), ["No group", "Home"])
        type(app, "Rice", into: "new-task-field")
        app.buttons["add-button"].tap()
        XCTAssertTrue(element(app, "todo-title-5").waitForExistence(timeout: 10), "Rice did not appear")
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Rice", "Home"])
        XCTAssertEqual(postBodies(server, "/todos"), [#"{"title":"Rice"}"#])
        dismissKeyboard(app)
        keepScreenshot(app, named: "qa-AC174")
        app.terminate()

        app = launchGroceries(server, url)
        pickGroup(app, "Home")
        confirmGroceriesDelete(app, openQuestion(app, "Groceries"))
        XCTAssertEqual(pickedGroup(app), "Home", "another group's delete changed the choice")
    }

    func testAC181NameOfADeletedGroupIsFreeAgain() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/groups", .init(status: 201, body: #"{"id":3,"name":"groceries"}"#))
        let app = launchGroceries(server, url)
        confirmGroceriesDelete(app, openQuestion(app, "Groceries"))

        type(app, "groceries", into: "new-group-field")
        app.buttons["create-group-button"].tap()
        XCTAssertTrue(heading(app, 3).waitForExistence(timeout: 10), "the new group did not appear")
        XCTAssertFalse(element(app, "group-error").exists, "an error shows")
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Home", "groceries"])
        XCTAssertEqual(element(app, "group-empty-3").label, "No tasks in this group.")
        XCTAssertEqual(postBodies(server, "/groups"), [#"{"name":"groceries"}"#])
        dismissKeyboard(app)
        keepScreenshot(app, named: "qa-AC181")
    }

    func testAC197GroupDeleteLoadsNothingAgain() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        confirmGroceriesDelete(app, openQuestion(app, "Groceries"))
        XCTAssertEqual(textsTopToBottom(app), ["Call mom", "Home"])
        pause(seconds: 1) // a second load would be sent by now
        XCTAssertEqual(server.requestCount("DELETE", "/groups/1"), 1)
        XCTAssertEqual(deleteCount(server), 1, "the tasks go with their group")
        XCTAssertEqual(server.requestCount("GET", "/groups"), 1)
        XCTAssertEqual(server.requestCount("GET", "/todos"), 1)
        keepScreenshot(app, named: "qa-AC197")
    }

    func testAC201FailureWhileTheQuestionIsOpenReplacesTheScreen() throws {
        let delay: TimeInterval = 10 // long enough to open the question before the answer
        let (server, url) = try startServer()
        server.stub("POST", "/todos/4/complete", .init(status: 500, body: "{}", delay: delay))
        let app = launchGroceries(server, url)

        element(app, "todo-title-4").tap()
        let question = openQuestion(app, "Groceries")
        XCTAssertTrue(element(app, "server-down").waitForExistence(timeout: delay + 5), "server-down missing")
        XCTAssertTrue(question.waitForNonExistence(timeout: 5), "the question stays")
        XCTAssertEqual(app.alerts.count, 0)
        XCTAssertEqual(app.staticTexts.allElementsBoundByIndex.map(\.label), ["Can't reach the server"])
        XCTAssertEqual(server.requestCount("POST", "/todos/4/complete"), 1)
        XCTAssertEqual(deleteCount(server), 0)
        keepScreenshot(app, named: "AC201 failure while the question is open")
    }

    // MARK: - Helpers

    /// Red stands out by at least 100 from the two other channels. The exact red is up to iOS.
    private func hasRedPixel(_ app: XCUIApplication, in area: CGRect) -> Bool {
        colors(app, in: area).contains { $0[0] - max($0[1], $0[2]) >= 100 }
    }
}
