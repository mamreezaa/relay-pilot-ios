import XCTest

/// What the progress line shows, and that it is for reading only.
@MainActor
final class ProgressUITests: XCTestCase {
    func testAC234OneTaskIsSingular() throws {
        let (server, url) = try startServer()
        server.stub("POST", "/todos/4/complete", .init(
            status: 200, body: #"{"id":4,"title":"Call mom","done":true,"groupId":null}"#))
        let app = launchList(server, url, groups: "[]",
                             todos: #"[{"id":4,"title":"Call mom","done":false,"groupId":null}]"#)

        assertProgress(app, "0%, 0 of 1 task done")
        let line = element(app, "progress-line").frame
        assertBar(app, line, atX: line.minX + 1, is: ProgressBar.track, "left end at 0%")
        keepScreenshot(app, named: "AC234 open task")

        element(app, "todo-title-4").tap()
        assertProgress(app, "100%, 1 of 1 task done")
        assertBar(app, line, atX: line.maxX - 1, is: ProgressBar.fill, "right end at 100%")
        keepScreenshot(app, named: "qa-AC234")
    }

    func testAC235TaskOfAMissingGroupCounts() throws {
        let (server, url) = try startServer()
        let app = launchShare(server, url, sixthTask: #"{"id":6,"title":"Rice","done":false,"groupId":99}"#)

        assertProgress(app, "16%, 1 of 6 tasks done")
        keepScreenshot(app, named: "qa-AC235")
    }

    func testAC238SearchDoesNotChangeTheLine() throws {
        let (server, url) = try startServer()
        let app = launchShare(server, url)

        type(app, "milk", into: "search-field")
        XCTAssertTrue(element(app, "todo-title-2").waitForNonExistence(timeout: 5), "the search hides nothing")
        XCTAssertEqual(textsTopToBottom(app), ["Groceries", "Buy milk"])
        assertProgress(app, "20%, 1 of 5 tasks done", "with one match")
        dismissKeyboard(app)
        keepScreenshot(app, named: "qa-AC238")

        clearText(app.textFields["search-field"])
        type(app, "zzz", into: "search-field")
        XCTAssertTrue(element(app, "no-match").waitForExistence(timeout: 5), "'zzz' matches a task")
        assertProgress(app, "20%, 1 of 5 tasks done", "without a match")
        dismissKeyboard(app)
        keepScreenshot(app, named: "AC238 no match")
    }

    func testAC248TapsOnTheLineDoNothing() throws {
        let (server, url) = try startServer()
        let app = launchShare(server, url)
        assertProgress(app, "20%, 1 of 5 tasks done")
        let titles = textsTopToBottom(app)

        let line = element(app, "progress-line").frame
        for (x, y) in [(line.minX + 20, line.minY + 9), (line.maxX - 20, line.minY + 9), (line.midX, line.maxY - 3)] {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).tap()
        }
        pause(seconds: 1) // a request would be sent and answered by now
        XCTAssertEqual(sortedRequests(server), ["GET /groups", "GET /todos"])
        assertProgress(app, "20%, 1 of 5 tasks done")
        XCTAssertEqual(textsTopToBottom(app), titles)
        keepScreenshot(app, named: "qa-AC248")
    }

    func testAC262OneLineAndNothingOutOfScope() throws {
        let (server, url) = try startServer()
        let app = launchShare(server, url)

        assertProgress(app, "20%, 1 of 5 tasks done")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "progress-line").count, 1, "progress lines")
        // The line's own percentage is part of its value, not a text.
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '%'")).count, 0, "other percentages")

        let tasks = ["Buy milk", "Buy bread", "Eggs", "Call mom", "Email boss"]
        let groups = ["Groceries", "Work", "Home"]
        let expected = ["Add", "Create group", "Group, No group"] + tasks.map { "Edit \($0)" }
            + groups.map { "Rename \($0)" } + (tasks + groups).map { "Delete \($0)" }
        XCTAssertEqual(app.buttons.allElementsBoundByIndex.map(\.label).sorted(), expected.sorted())
        XCTAssertEqual(app.switches.count, 0, "switches")
        XCTAssertEqual(app.sliders.count, 0, "sliders")
        keepScreenshot(app, named: "qa-AC262")
    }
}
