import XCTest

@MainActor
final class EditModeUITests: XCTestCase {
    private static let groceries = #"[{"id":1,"name":"Groceries"}]"#
    private static let milkInGroceries = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#
    private static let milkAndMom = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":false}]"#

    /// 44 points, less the rounding of the frames that XCUITest reports.
    private static let tapSize: CGFloat = 43.99

    // MARK: - AC109

    func testAC109EveryTaskAndHeadingHasOnePencil() throws {
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: Self.groceries, todos: #"""
            [{"id":1,"title":"Call mom","done":false,"groupId":null},
             {"id":2,"title":"Buy milk","done":false,"groupId":1},
             {"id":3,"title":"Eggs","done":true,"groupId":1}]
            """#)

        let pencils = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit ' OR label BEGINSWITH 'Rename '"))
        XCTAssertEqual(pencils.allElementsBoundByIndex.map(\.label).sorted(),
                       ["Edit Buy milk", "Edit Call mom", "Edit Eggs", "Rename Groceries"])
        XCTAssertEqual(heading(app, 1).label, "Groceries")
        for (id, title) in [(1, "Call mom"), (2, "Buy milk"), (3, "Eggs")] {
            XCTAssertEqual(element(app, "edit-todo-\(id)").label, "Edit \(title)")
            assertPencil(app, "edit-todo-\(id)", isRightOf: element(app, "todo-title-\(id)"))
        }
        assertPencil(app, "rename-group-1", isRightOf: heading(app, 1))
        keepScreenshot(app, named: "qa-AC109")
    }

    func testAC109LongTextsLeaveThePencilsTappable() throws {
        let longTitle = String(repeating: "W", count: 200)
        let longName = String(repeating: "W", count: 50)
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: #"[{"id":1,"name":"\#(longName)"}]"#,
                                   todos: #"[{"id":1,"title":"\#(longTitle)","done":false,"groupId":1}]"#)

        assertUsable(app, ["edit-todo-1", "rename-group-1"])
        keepScreenshot(app, named: "AC109 long texts with pencils")

        XCTAssertEqual(openEdit(app, "Edit \(longTitle)").value as? String, longTitle)
        assertUsable(app, ["edit-field", "edit-cancel", "edit-save"])
        keepScreenshot(app, named: "AC109 long title in edit mode")

        element(app, "edit-cancel").tap()
        XCTAssertEqual(openEdit(app, "Rename \(longName)").value as? String, longName)
        assertUsable(app, ["edit-field", "edit-cancel", "edit-save"])
        keepScreenshot(app, named: "AC109 long name in edit mode")
    }

    // MARK: - AC110

    func testAC110PencilOpensAFocusedFieldWithTheTextSelected() throws {
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: Self.groceries, todos: Self.milkInGroceries)

        var field = openEdit(app, "Edit Buy milk")
        XCTAssertEqual(field.label, "Task title")
        XCTAssertEqual(field.value as? String, "Buy milk")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "field did not take the focus")
        XCTAssertEqual(app.buttons["edit-save"].label, "Save")
        XCTAssertEqual(app.buttons["edit-cancel"].label, "Cancel")
        XCTAssertFalse(element(app, "todo-title-1").exists, "the field must replace the title")
        XCTAssertFalse(element(app, "edit-todo-1").exists, "the field must replace the pencil")
        let order = ["todo-icon-1", "edit-field", "edit-cancel", "edit-save"].map { element(app, $0).frame.minX }
        XCTAssertEqual(order, order.sorted(), "wrong control order")
        pause(seconds: 1) // the keyboard slides in
        keepScreenshot(app, named: "qa-AC110")

        // No tap and no delete: the field has the focus and its text is selected.
        app.typeText("Oat milk")
        XCTAssertEqual(field.value as? String, "Oat milk")

        field = openEdit(app, "Rename Groceries")
        XCTAssertEqual(field.label, "Group name")
        XCTAssertEqual(field.value as? String, "Groceries")
        XCTAssertFalse(heading(app, 1).exists, "the field must replace the heading")
        XCTAssertTrue(app.buttons["edit-save"].exists)
        XCTAssertTrue(app.buttons["edit-cancel"].exists)
        keepScreenshot(app, named: "AC110 group name in edit mode")
        app.typeText("Food")
        XCTAssertEqual(field.value as? String, "Food")
        XCTAssertEqual(patchCount(server), 0)
    }

    func testAC110ReopeningTheSameItemTakesTheFocusAgain() throws {
        let (server, url) = try startServer()
        server.stub("PATCH", "/todos/1", .init(
            status: 200, body: #"{"id":1,"title":"Oat milk","done":false,"groupId":1}"#))
        let app = launchForEditing(server, url, groups: Self.groceries, todos: Self.milkInGroceries)

        // No tap and no delete before typing: each reopened field has the focus and its text is selected.
        _ = openEdit(app, "Edit Buy milk")
        element(app, "edit-cancel").tap()
        var field = openEdit(app, "Edit Buy milk")
        app.typeText("Oat milk")
        XCTAssertEqual(field.value as? String, "Oat milk", "reopened after Cancel")

        app.buttons["edit-save"].tap()
        field = openEdit(app, "Edit Oat milk")
        app.typeText("Soy milk")
        XCTAssertEqual(field.value as? String, "Soy milk", "reopened after a save")
        keepScreenshot(app, named: "AC110 task reopened after a save")
        element(app, "edit-cancel").tap()

        _ = openEdit(app, "Rename Groceries")
        element(app, "edit-cancel").tap()
        field = openEdit(app, "Rename Groceries")
        app.typeText("Food")
        XCTAssertEqual(field.value as? String, "Food", "group reopened after Cancel")
        keepScreenshot(app, named: "AC110 group reopened after Cancel")
        XCTAssertEqual(requestBodies(server, "PATCH", "/todos/1"), [#"{"title":"Oat milk"}"#])
        XCTAssertEqual(patchCount(server), 1)
    }

    func testAC110SwitchingFromAGroupToATaskTakesTheFocus() throws {
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: Self.groceries, todos: #"""
            [{"id":1,"title":"Buy milk","done":false,"groupId":1},
             {"id":2,"title":"Call mom","done":false,"groupId":null}]
            """#)

        // One task below the heading that closes, one above it.
        for (title, place) in [("Buy milk", "in Groceries"), ("Call mom", "in No group")] {
            _ = openEdit(app, "Rename Groceries")
            let field = openEdit(app, "Edit \(title)")
            XCTAssertEqual(field.label, "Task title", place)
            // No tap and no delete: the field has the focus and its text is selected.
            app.typeText("Oat milk")
            XCTAssertEqual(field.value as? String, "Oat milk", place)
            keepScreenshot(app, named: "AC110 from a group to a task \(place)")
            element(app, "edit-cancel").tap()
        }
        XCTAssertEqual(patchCount(server), 0)
    }

    func testAC110EditingTheLastTaskStaysAboveTheKeyboard() throws {
        let todos = (1...30).map { #"{"id":\#($0),"title":"Task \#($0)","done":false}"# }
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: "[]", todos: "[\(todos.joined(separator: ","))]")

        let pencil = element(app, "edit-todo-30")
        for _ in 0..<10 where !(pencil.exists && pencil.isHittable) {
            element(app, "todo-list").swipeUp()
        }
        XCTAssertEqual(openEdit(app, "Edit Task 30").value as? String, "Task 30")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "no keyboard")
        pause(seconds: 1) // the keyboard slides in
        assertUsable(app, ["edit-field", "edit-cancel", "edit-save"])
        assertAboveTheKeyboard(app, ["edit-field", "edit-cancel", "edit-save"])
        keepScreenshot(app, named: "AC110 last task above the keyboard")

        server.stub("PATCH", "/todos/30", .init(status: 400, body: #"{"error":"title must be 1-200 characters"}"#))
        replaceEditText(app, with: "Oat milk")
        app.buttons["edit-save"].tap()
        XCTAssertTrue(element(app, "edit-error").waitForExistence(timeout: 10), "no message")
        pause(seconds: 1) // the list scrolls
        assertAboveTheKeyboard(app, ["edit-field", "edit-cancel", "edit-save", "edit-error"])
        keepScreenshot(app, named: "AC110 last task with a message above the keyboard")
    }

    // MARK: - AC140

    func testAC140PencilEditsAndRowCompletes() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos/1/complete", .init(status: 200, body:
            #"{"id":1,"title":"Buy milk","done":true,"groupId":1}"#))
        let app = launchForEditing(server, url, groups: Self.groceries, todos: Self.milkInGroceries)

        _ = openEdit(app, "Edit Buy milk")
        element(app, "todo-icon-1").tap()
        pause(seconds: 1)
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 0)
        XCTAssertTrue(element(app, "edit-field").exists, "tapping the icon must not end the edit")
        keepScreenshot(app, named: "AC140 icon tapped in edit mode")

        element(app, "edit-cancel").tap()
        let title = element(app, "todo-title-1")
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Cancel did not close the field")
        title.tap()
        let done = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == 'checkmark.circle.fill'"), object: element(app, "todo-icon-1"))
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 10), .completed, "row did not take the done look")
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 1)
        keepScreenshot(app, named: "qa-AC140")
    }

    // MARK: - AC142

    func testAC142DuringASaveNothingElseResponds() throws {
        // Spec example uses 5 s; 15 s leaves room for all the taps and checks.
        let delay: TimeInterval = 15
        let (server, url) = try startServer()
        server.stub("PATCH", "/todos/1", .init(
            status: 200, body: #"{"id":1,"title":"Oat milk","done":false}"#, delay: delay))
        let app = launchForEditing(server, url, groups: "[]", todos: Self.milkAndMom)

        let field = openEdit(app, "Edit Buy milk")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "no keyboard")
        replaceEditText(app, with: "Oat milk")
        let saveTapped = Date()
        app.buttons["edit-save"].tap()

        app.buttons["edit-cancel"].tap()
        app.buttons["edit-todo-2"].tap()
        app.typeText("x")
        XCTAssertEqual(field.value as? String, "Oat milk", "the shown text must not change")
        XCTAssertEqual(app.textFields.matching(identifier: "edit-field").count, 1)
        XCTAssertTrue(element(app, "todo-title-2").exists, "'Call mom' must not be in edit mode")
        XCTAssertFalse(staticText(app, "Oat milk").exists, "the new title must wait for the answer")
        for identifier in ["edit-save", "edit-cancel", "edit-todo-2"] {
            XCTAssertTrue(app.buttons[identifier].isEnabled, "\(identifier) must not be greyed out")
        }
        pause(seconds: 2) // the test's typing hides the on-screen keyboard for a moment
        assertAboveTheKeyboard(app, ["edit-field", "edit-cancel", "edit-save"])
        keepScreenshot(app, named: "qa-AC142")
        XCTAssertLessThan(Date().timeIntervalSince(saveTapped), delay, "the answer came before the checks ended")

        XCTAssertTrue(staticText(app, "Oat milk").waitForExistence(timeout: delay + 5), "new title missing")
        XCTAssertFalse(element(app, "edit-field").exists)
        XCTAssertEqual(patchCount(server), 1)
        XCTAssertEqual(requestBodies(server, "PATCH", "/todos/1"), [#"{"title":"Oat milk"}"#])
    }

    // MARK: - AC166

    func testAC166NoOutOfScopeControlsWithPencils() throws {
        let (server, url) = try startServer()
        let app = launchForEditing(server, url, groups: Self.groceries, todos: Self.milkInGroceries)
        let expected = ["Add", "Create group", "Delete Buy milk", "Delete Groceries", "Edit Buy milk",
                        "Group, No group", "Rename Groceries"]
        XCTAssertEqual(app.buttons.allElementsBoundByIndex.map(\.label).sorted(), expected)

        for target in [element(app, "todo-title-1"), heading(app, 1)] {
            target.swipeLeft()
            target.swipeRight()
        }
        pause(seconds: 1)
        XCTAssertEqual(app.buttons.allElementsBoundByIndex.map(\.label).sorted(), expected)
        XCTAssertTrue(server.recordedRequests.filter { $0.method != "GET" }.isEmpty, "swiping must send nothing")
        keepScreenshot(app, named: "qa-AC166")
    }

    // MARK: - Helpers

    /// The pencil is a 44 x 44 tap area beside the text, not over it.
    private func assertPencil(_ app: XCUIApplication, _ identifier: String, isRightOf text: XCUIElement) {
        let pencil = app.buttons[identifier].frame
        XCTAssertGreaterThanOrEqual(pencil.minX, text.frame.maxX, identifier)
        XCTAssertGreaterThanOrEqual(pencil.width, Self.tapSize, identifier)
        XCTAssertGreaterThanOrEqual(pencil.height, Self.tapSize, identifier)
    }

    private func assertAboveTheKeyboard(_ app: XCUIApplication, _ identifiers: [String]) {
        // The keys alone are `app.keyboards`; the bar with suggestions above them covers the list too.
        let bar = element(app, "SystemInputAssistantView").firstMatch
        let top = bar.exists ? bar.frame.minY : app.keyboards.firstMatch.frame.minY
        XCTAssertLessThan(top, app.windows.firstMatch.frame.maxY, "the keyboard is not on the screen")
        for identifier in identifiers {
            // 0.01: the rounding of the reported frames.
            XCTAssertLessThanOrEqual(element(app, identifier).frame.maxY, top + 0.01,
                                     "\(identifier) is behind the keyboard")
        }
    }

    /// Each control can be tapped, is at least 44 high and lies inside the window.
    private func assertUsable(_ app: XCUIApplication, _ identifiers: [String]) {
        let window = app.windows.firstMatch.frame
        for identifier in identifiers {
            let control = element(app, identifier)
            XCTAssertTrue(control.waitForExistence(timeout: 5), "\(identifier) missing")
            XCTAssertTrue(control.isHittable, "\(identifier) not hittable")
            XCTAssertTrue(window.contains(control.frame), "\(identifier) leaves the window: \(control.frame)")
            XCTAssertGreaterThanOrEqual(control.frame.height, Self.tapSize, identifier)
        }
    }
}
