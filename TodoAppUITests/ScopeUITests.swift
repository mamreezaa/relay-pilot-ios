import XCTest

@MainActor
final class ScopeUITests: XCTestCase {
    private static let twoTodos = #"[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]"#
    private static let bannedWords = ["Delete", "Edit", "Sort", "Share", "Due", "Remind", "Account"]

    /// Only the pencils and the trash buttons may have a banned word, 'Edit' or 'Delete', in their label.
    private func assertNoBannedLabels(_ app: XCUIApplication) {
        for word in Self.bannedWords {
            let matches = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS[c] %@", word))
            let allowed = ["Edit", "Delete"].contains(word) ? ["\(word) Buy milk", "\(word) Call mom"] : []
            XCTAssertEqual(matches.allElementsBoundByIndex.map(\.label).sorted(), allowed,
                           "unexpected control labelled like \"\(word)\"")
        }
    }

    func testAC37NoOutOfScopeControlsAndSwipeRevealsNothing() throws {
        let (server, url) = try startServer()
        server.stub("GET", "/todos", .init(status: 200, body: Self.twoTodos))

        let app = launchApp(apiBaseURL: url)
        let title1 = element(app, "todo-title-1")
        XCTAssertTrue(title1.waitForExistence(timeout: 10), "list did not load")

        XCTAssertEqual(app.buttons.count, 7)
        XCTAssertTrue(element(app, "add-button").exists)
        assertNoBannedLabels(app)

        title1.swipeLeft()
        title1.swipeRight()
        pause(seconds: 1)

        XCTAssertEqual(app.buttons.count, 7, "swiping must not reveal buttons")
        assertNoBannedLabels(app)
        XCTAssertTrue(server.recordedRequests.filter { $0.method == "POST" }.isEmpty,
                      "swiping must not send a POST")

        keepScreenshot(app, named: "AC37 swipe reveals nothing")
    }
}
