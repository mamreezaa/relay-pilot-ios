import XCTest

@MainActor
final class DeleteLookUITests: XCTestCase {
    private static let groceries = #"[{"id":1,"name":"Groceries"}]"#
    private static let milkInGroceries = #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#
    private static let iconColor = [0x5F, 0x5F, 0x66]

    private func buttonLabels(_ app: XCUIApplication) -> [String] {
        app.buttons.allElementsBoundByIndex.map(\.label).sorted()
    }

    /// Swipes the first task and the first heading left and right.
    private func swipeRowAndHeading(_ app: XCUIApplication) {
        for target in [element(app, "todo-title-1"), heading(app, 1)] {
            target.swipeLeft()
            target.swipeRight()
        }
        pause(seconds: 1)
    }

    func testAC167EveryTaskAndHeadingHasOneTrashButtonAfterItsPencil() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        let trashButtons = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete '"))
        XCTAssertEqual(trashButtons.allElementsBoundByIndex.map(\.label).sorted(),
                       ["Delete Buy bread", "Delete Buy milk", "Delete Call mom", "Delete Eggs",
                        "Delete Groceries", "Delete Home"])
        for (pencilLabel, trashID) in [
            ("Edit Buy milk", "delete-todo-1"), ("Edit Buy bread", "delete-todo-2"), ("Edit Eggs", "delete-todo-3"),
            ("Edit Call mom", "delete-todo-4"), ("Rename Groceries", "delete-group-1"), ("Rename Home", "delete-group-2"),
        ] {
            let pencil = app.buttons[pencilLabel].frame, trash = app.buttons[trashID]
            let text = pencilLabel.split(separator: " ", maxSplits: 1)[1]
            XCTAssertEqual(trash.label, "Delete \(text)")
            XCTAssertEqual(trash.frame.minX, pencil.maxX, accuracy: 1, "\(trashID) starts where the pencil ends")
            XCTAssertEqual(trash.frame.midY, pencil.midY, accuracy: 1, "\(trashID) is on the pencil's line")
        }
        keepScreenshot(app, named: "qa-AC167")
    }

    func testAC206TrashTakesTheRightEdgeAndThePencilIsLeftOfIt() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)
        keepScreenshot(app, named: "qa-AC206")

        for (pencilID, trashID) in [("edit-todo-1", "delete-todo-1"), ("rename-group-1", "delete-group-1")] {
            let pencil = app.buttons[pencilID].frame, trash = app.buttons[trashID].frame
            XCTAssertEqual(trash.width, 44, accuracy: 1, trashID)
            XCTAssertEqual(trash.height, 44, accuracy: 1, trashID)
            XCTAssertEqual(trash.maxX, app.frame.maxX - 20, accuracy: 1, trashID)
            XCTAssertEqual(pencil.maxX, trash.minX, accuracy: 1, pencilID)
            for (identifier, frame) in [(pencilID, pencil), (trashID, trash)] {
                let hasIconColor = colors(app, in: frame).contains { pixel in
                    zip(pixel, Self.iconColor).allSatisfy { abs($0 - $1) <= 3 }
                }
                XCTAssertTrue(hasIconColor, "no pixel of \(identifier) is #5F5F66")
            }
        }

        // Rows are 48 high, the heading 44, with 8 between the card above and the heading.
        let milk = element(app, "todo-title-1").frame.midY
        XCTAssertEqual(element(app, "todo-title-2").frame.midY - milk, 48, accuracy: 1, "row height")
        let cardAboveEnd = element(app, "todo-title-4").frame.midY + 24
        XCTAssertEqual(milk - 24 - cardAboveEnd, 8 + 44, accuracy: 1, "heading height")
    }

    func testAC207LongTextsAndLargeTextLeaveTheTrashUsable() throws {
        let title = String(repeating: "W", count: 200), name = String(repeating: "W", count: 50)
        let todo = #"{"id":1,"title":"\#(title)","done":false,"groupId":1}"#
        let (server, url) = try startServer()
        server.stub("DELETE", "/todos/1", .init(status: 200, body: todo))

        let sizes: [(UIContentSizeCategory?, String)] = [
            (nil, "AC207 default text size"), (.accessibilityLarge, "qa-AC207"),
        ]
        for (index, (textSize, screenshot)) in sizes.enumerated() {
            let app = launchList(server, url, groups: #"[{"id":1,"name":"\#(name)"}]"#, todos: "[\(todo)]", textSize: textSize)
            assertTrashUsable(app, "delete-group-1", pencil: "rename-group-1", text: heading(app, 1))
            if textSize != nil { keepScreenshot(app, named: "AC207 heading at the large text size") }
            let trash = app.buttons["delete-todo-1"]
            // At the large size the row is higher than the screen, and its buttons are in its middle.
            for _ in 0..<5 where !trash.isHittable { element(app, "todo-list").swipeUp(velocity: .slow) }
            assertTrashUsable(app, "delete-todo-1", pencil: "edit-todo-1", text: element(app, "todo-title-1"))
            keepScreenshot(app, named: screenshot)

            trash.tap()
            XCTAssertTrue(element(app, "todo-title-1").waitForNonExistence(timeout: 10), "\(screenshot): the task stays")
            XCTAssertEqual(server.requestCount("DELETE", "/todos/1"), index + 1, screenshot)
            app.terminate()
        }
    }

    func testAC194OnlyTheTrashDeletesAndItNeverCompletes() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        let before = buttonLabels(app)
        swipeRowAndHeading(app)
        XCTAssertEqual(buttonLabels(app), before, "swiping must not show a button")
        XCTAssertEqual(deleteCount(server), 0, "swiping must not delete")
        keepScreenshot(app, named: "qa-AC194")

        app.buttons["Delete Buy milk"].tap()
        XCTAssertTrue(element(app, "todo-title-1").waitForNonExistence(timeout: 10), "the task stays")
        XCTAssertEqual(server.requestCount("DELETE", "/todos/1"), 1)
        XCTAssertEqual(deleteCount(server), 1)
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 0)
    }

    func testAC212NoOutOfScopeControls() throws {
        let (server, url) = try startServer()
        server.stub("DELETE", "/todos/1", .init(
            status: 200, body: #"{"id":1,"title":"Buy milk","done":false,"groupId":1}"#))
        let app = launchList(server, url, groups: Self.groceries, todos: Self.milkInGroceries)

        let expected = ["Add", "Create group", "Delete Buy milk", "Delete Groceries", "Edit Buy milk",
                        "Group, No group", "Rename Groceries"]
        XCTAssertEqual(buttonLabels(app), expected)
        swipeRowAndHeading(app)
        XCTAssertEqual(buttonLabels(app), expected, "after swiping")
        keepScreenshot(app, named: "AC212 before the delete")

        app.buttons["Delete Buy milk"].tap()
        XCTAssertTrue(element(app, "todo-title-1").waitForNonExistence(timeout: 10), "the task stays")
        XCTAssertEqual(buttonLabels(app), ["Add", "Create group", "Delete Groceries", "Group, No group", "Rename Groceries"])
        keepScreenshot(app, named: "qa-AC212")
    }

    /// The trash button can be tapped, lies inside the window, and is right of the text and the pencil.
    private func assertTrashUsable(_ app: XCUIApplication, _ identifier: String, pencil: String, text: XCUIElement) {
        let trash = app.buttons[identifier]
        XCTAssertTrue(trash.isHittable, "\(identifier) cannot be tapped")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(trash.frame), "\(identifier) leaves the window: \(trash.frame)")
        // 0.01: the rounding of the reported frames.
        XCTAssertGreaterThanOrEqual(trash.frame.minX, app.buttons[pencil].frame.maxX - 0.01, "\(identifier) over the pencil")
        XCTAssertGreaterThanOrEqual(trash.frame.minX, text.frame.maxX, "\(identifier) over the text")
    }
}
