import XCTest

@MainActor
final class ListLookUITests: XCTestCase {
    private static let screenColor: UInt32 = 0xF2F2F5
    private static let cardColor: UInt32 = 0xFFFFFF
    private static let dividerColor: UInt32 = 0xE8E8EC
    private static let rowHeight: CGFloat = 48

    /// The card at this height starts and ends 16 from the screen edges.
    private func assertCardEdges(_ app: XCUIApplication, at y: CGFloat, _ name: String) {
        let right = app.frame.maxX
        assertColor(app, at: CGPoint(x: 15, y: y), is: Self.screenColor, "left of \(name)")
        assertColor(app, at: CGPoint(x: 17, y: y), is: Self.cardColor, "left edge of \(name)")
        assertColor(app, at: CGPoint(x: right - 17, y: y), is: Self.cardColor, "right edge of \(name)")
        assertColor(app, at: CGPoint(x: right - 15, y: y), is: Self.screenColor, "right of \(name)")
    }

    /// The four corners of the card from `top` to `bottom` are cut off, and only the corners.
    private func assertRoundCorners(_ app: XCUIApplication, top: CGFloat, bottom: CGFloat, _ name: String) {
        for y in [top + 1, bottom - 1.5] {
            for (corner, inward) in [(CGFloat(17), CGFloat(12)), (app.frame.maxX - 17.5, -12)] {
                assertColor(app, at: CGPoint(x: corner, y: y), is: Self.screenColor, "corner of \(name)")
                assertColor(app, at: CGPoint(x: corner + inward, y: y), is: Self.cardColor, "edge of \(name)")
            }
        }
    }

    func testAC157ListsHeadingsAndEmptyGroups() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: #"[{"id":1,"name":"Groceries"},{"id":2,"name":"Home"}]"#))
        server.stub("GET", "/todos", .init(status: 200, body: #"""
            [{"id":1,"title":"Call mom","done":false,"groupId":null},
             {"id":2,"title":"Buy bread","done":false,"groupId":1},
             {"id":3,"title":"Buy milk","done":false,"groupId":1},
             {"id":4,"title":"Eggs","done":true,"groupId":1}]
            """#))
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "list did not load")
        keepScreenshot(app, named: "qa-AC157")

        // The card of 'No group' holds one row, 16 below the search field.
        let mom = element(app, "todo-title-1").frame
        let momCard = (top: mom.midY - Self.rowHeight / 2, bottom: mom.midY + Self.rowHeight / 2)
        XCTAssertEqual(momCard.top - app.textFields["search-field"].frame.maxY, 16, accuracy: 1, "space above the list")
        assertCardEdges(app, at: mom.midY, "'Call mom'")
        assertRoundCorners(app, top: momCard.top, bottom: momCard.bottom, "'Call mom'")

        // Three rows in one card: 48 high, a line between them, no round corner inside.
        let titles = [2, 3, 4].map { element(app, "todo-title-\($0)").frame }.sorted { $0.minY < $1.minY }
        for (upper, lower) in zip(titles, titles.dropFirst()) {
            XCTAssertEqual(lower.midY - upper.midY, Self.rowHeight, accuracy: 1, "row height")
            let edge = lower.midY - Self.rowHeight / 2
            for x in [17, app.frame.midX, app.frame.maxX - 17.5] {
                assertColor(app, at: CGPoint(x: x, y: edge + 0.5), is: Self.dividerColor, "line between two rows")
                assertColor(app, at: CGPoint(x: x, y: edge - 1), is: Self.cardColor, "above the line")
                assertColor(app, at: CGPoint(x: x, y: edge + 2), is: Self.cardColor, "below the line")
            }
        }
        let groceriesTop = titles[0].midY - Self.rowHeight / 2
        assertRoundCorners(app, top: groceriesTop, bottom: titles[2].midY + Self.rowHeight / 2, "'Groceries'")
        assertCardEdges(app, at: titles[1].midY, "'Groceries'")

        // Icons, 16 inside the card and 12 before the title.
        for id in 1...4 {
            let icon = element(app, "todo-icon-\(id)").frame
            XCTAssertEqual(icon.minX, 32, accuracy: 1, "icon \(id)")
            XCTAssertEqual(icon.width, 22, accuracy: 1, "icon \(id)")
            XCTAssertEqual(element(app, "todo-title-\(id)").frame.minX - icon.maxX, 12, accuracy: 1, "gap \(id)")
        }
        let doneIcon = element(app, "todo-icon-4").frame
        assertColor(app, at: CGPoint(x: doneIcon.minX + 3, y: doneIcon.midY), is: 0x2F5BEA, "done icon")

        // The heading: 8 under the card above, 44 high, its pencil in line with those of the rows.
        XCTAssertEqual(groceriesTop - momCard.bottom, 8 + 44, accuracy: 1, "space for the heading")
        XCTAssertEqual(heading(app, 1).frame.midY, groceriesTop - 22, accuracy: 1, "heading")
        XCTAssertEqual(heading(app, 1).frame.minX, 32, accuracy: 1, "heading")
        for pencil in ["edit-todo-1", "edit-todo-2", "rename-group-1", "rename-group-2"] {
            XCTAssertEqual(app.buttons[pencil].frame.maxX, app.frame.maxX - 16 - 4 - 44, accuracy: 1, pencil)
        }

        // The empty group has a card of its own. Its text is alone in its row, so its frame is the whole row.
        let empty = staticText(app, "No tasks in this group.").frame
        XCTAssertEqual(empty.minY - heading(app, 2).frame.midY, 22, accuracy: 1, "heading to empty card")
        assertCardEdges(app, at: empty.midY, "the empty group")
        assertRoundCorners(app, top: empty.minY, bottom: empty.maxY, "the empty group")
    }

    func testAC157LongHeadingAndEndOfTheListHaveSpace() throws {
        let todos = (1...14).map { #"{"id":\#($0),"title":"Task \#($0)","done":false,"groupId":1}"# }
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(
            status: 200, body: #"[{"id":1,"name":"\#(String(repeating: "W", count: 50))"}]"#))
        server.stub("GET", "/todos", .init(status: 200, body: "[\(todos.joined(separator: ","))]"))
        let app = launchApp(apiBaseURL: url)
        let first = element(app, "todo-title-1")
        XCTAssertTrue(first.waitForExistence(timeout: 10), "list did not load")

        let name = heading(app, 1).frame
        XCTAssertGreaterThan(name.height, 44, "the name must be on several lines")
        XCTAssertEqual(first.frame.midY - Self.rowHeight / 2 - name.maxY, 8, accuracy: 1, "heading to card")
        XCTAssertEqual(name.minY - app.textFields["search-field"].frame.maxY, 16 + 8, accuracy: 1, "above the heading")
        keepScreenshot(app, named: "AC157 long heading")

        for _ in 0..<3 { element(app, "todo-list").swipeUp() }
        pause(seconds: 1) // the list comes to rest
        let homeIndicator: CGFloat = 34 // its height on the iPhone 17, which these tests run on
        let lastCardEnd = element(app, "todo-title-14").frame.midY + Self.rowHeight / 2
        XCTAssertEqual(app.frame.maxY - homeIndicator - lastCardEnd, 40, accuracy: 1, "space under the last card")
        keepScreenshot(app, named: "AC157 end of the list")
    }

    func testAC140WholeRowExceptThePencilCompletes() throws {
        let longTitle = String(repeating: "W", count: 60)
        let titles = [1: "Buy milk", 2: "Call mom", 3: "Eggs", 4: longTitle]
        let (server, url) = try startServer()
        let todos = titles.sorted { $0.key < $1.key }
            .map { #"{"id":\#($0.key),"title":"\#($0.value)","done":false}"# }
        server.stub("GET", "/todos", .init(status: 200, body: "[\(todos.joined(separator: ","))]"))
        for (id, title) in titles {
            server.stub("POST", "/todos/\(id)/complete", .init(
                status: 200, body: #"{"id":\#(id),"title":"\#(title)","done":true}"#))
        }
        let app = launchApp(apiBaseURL: url)
        XCTAssertTrue(element(app, "todo-title-1").waitForExistence(timeout: 10), "list did not load")

        func tap(_ x: CGFloat, _ y: CGFloat) {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
        }
        let pencils = [1, 2, 3, 4].map { app.buttons["edit-todo-\($0)"].frame }
        tap(8, pencils[0].midY)
        pause(seconds: 1)
        XCTAssertEqual(server.requestCount("POST", "/todos/1/complete"), 0, "a tap beside the card must do nothing")

        let places = [
            (id: 1, x: 20, y: pencils[0].midY - 22, name: "in the top left padding"),
            (id: 2, x: app.buttons["delete-todo-2"].frame.maxX + 2, y: pencils[1].midY, name: "right of the trash button"),
            (id: 3, x: pencils[2].minX - 4, y: pencils[2].midY, name: "left of the pencil"),
            (id: 4, x: pencils[3].midX, y: pencils[3].minY - 6, name: "above the pencil"),
        ]
        for place in places {
            tap(place.x, place.y)
            let done = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == 'checkmark.circle.fill'"),
                object: element(app, "todo-icon-\(place.id)"))
            XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 5), .completed,
                           "a tap \(place.name) does not complete")
            XCTAssertEqual(server.requestCount("POST", "/todos/\(place.id)/complete"), 1, "a tap \(place.name)")
        }
        XCTAssertFalse(element(app, "edit-field").exists, "a tap beside the pencil must not edit")
        keepScreenshot(app, named: "AC140 completed by taps in the padding")
    }

    func testAC158TextGrowsWithTheSystemTextSize() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/groups", .init(status: 200, body: #"[{"id":1,"name":"Groceries"}]"#))
        server.stub("GET", "/todos", .init(
            status: 200, body: #"[{"id":1,"title":"Buy milk","done":false,"groupId":1}]"#))
        var app = launchApp(apiBaseURL: url)
        var title = element(app, "todo-title-1")
        XCTAssertTrue(title.waitForExistence(timeout: 10), "list did not load")
        let defaultHeight = title.frame.height
        app.terminate()

        app = launchApp(apiBaseURL: url, textSize: .accessibilityLarge)
        title = element(app, "todo-title-1")
        XCTAssertTrue(title.waitForExistence(timeout: 10), "list did not load")
        XCTAssertGreaterThan(title.frame.height, defaultHeight)
        let pencil = app.buttons["edit-todo-1"]
        let window = app.windows.firstMatch.frame
        for identifier in ["new-task-field", "group-picker", "add-button", "new-group-field",
                           "create-group-button", "search-field", "rename-group-1", "edit-todo-1"] {
            let control = element(app, identifier)
            XCTAssertTrue(control.isHittable, "\(identifier) cannot be tapped")
            XCTAssertTrue(window.contains(control.frame), "\(identifier) leaves the window: \(control.frame)")
        }
        XCTAssertLessThanOrEqual(element(app, "todo-icon-1").frame.maxX, title.frame.minX, "icon over the title")
        XCTAssertLessThanOrEqual(title.frame.maxX, pencil.frame.minX, "title under the pencil")
        XCTAssertLessThanOrEqual(heading(app, 1).frame.maxY, title.frame.minY, "heading over the title")
        keepScreenshot(app, named: "qa-AC158")

        pencil.tap()
        XCTAssertTrue(app.textFields["edit-field"].waitForExistence(timeout: 5), "the pencil opened no field")
    }
}
