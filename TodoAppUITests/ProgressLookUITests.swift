import XCTest

/// The place and the look of the progress line. The bar is the lowest 6 points of the line.
@MainActor
final class ProgressLookUITests: XCTestCase {
    private static let screen: UInt32 = 0xF2F2F5
    private static let countText: UInt32 = 0x5F5F66
    private static let percentText: UInt32 = 0x1A1A1A

    /// The frame of the progress line, once it shows.
    private func lineFrame(_ app: XCUIApplication) -> CGRect {
        let line = element(app, "progress-line")
        XCTAssertTrue(line.waitForExistence(timeout: 10), "no progress line")
        return line.frame
    }

    func testAC232LineIsBetweenTitleAndAddRow() throws {
        let (server, url) = try startServer()
        let app = launchShare(server, url)

        let line = lineFrame(app)
        XCTAssertEqual(app.staticTexts["app-title"].label, "To-do")
        XCTAssertLessThan(app.staticTexts["app-title"].frame.maxY, line.minY, "the title is not above the line")
        XCTAssertLessThan(line.maxY, app.textFields["new-task-field"].frame.minY, "the add row is not below the line")
        keepScreenshot(app, named: "qa-AC232")
    }

    func testAC233LineShowsCountPercentageAndBar() throws {
        let (server, url) = try startServer()
        let app = launchShare(server, url)

        assertProgress(app, "20%, 1 of 5 tasks done")
        let line = lineFrame(app)
        // The texts are not elements of their own: find them by their colours.
        let texts = CGRect(x: line.minX, y: line.minY, width: 40, height: line.height - 12)
        XCTAssertGreaterThan(pixelCount(Self.countText, in: colors(app, in: texts)), 0, "no count on the left")
        let right = texts.offsetBy(dx: line.width - 40, dy: 0)
        XCTAssertGreaterThan(pixelCount(Self.percentText, in: colors(app, in: right)), 0, "no percentage on the right")
        let fifth = line.minX + line.width / 5
        assertBar(app, line, atX: line.minX + 2, is: ProgressBar.fill, "left end")
        assertBar(app, line, atX: fifth - 2, is: ProgressBar.fill, "left of one fifth")
        assertBar(app, line, atX: fifth + 2, is: ProgressBar.track, "right of one fifth")
        assertBar(app, line, atX: line.maxX - 2, is: ProgressBar.track, "right end")
        keepScreenshot(app, named: "qa-AC233")
    }

    func testAC237BarIsFilledToTheRoundedPercentage() throws {
        let (server, url) = try startServer()
        func launch(done: Int) -> XCUIApplication {
            let todos = (1...3).map { #"{"id":\#($0),"title":"Task \#($0)","done":\#($0 <= done),"groupId":null}"# }
            return launchList(server, url, groups: "[]", todos: "[\(todos.joined(separator: ","))]")
        }

        var app = launch(done: 2)
        assertProgress(app, "66%, 2 of 3 tasks done")
        var line = lineFrame(app)
        // Two thirds of the bar would end more than 2 points further to the right.
        let end = line.minX + line.width * 0.66
        assertBar(app, line, atX: end - 1, is: ProgressBar.fill, "left of 66%")
        assertBar(app, line, atX: end + 1, is: ProgressBar.track, "right of 66%")
        keepScreenshot(app, named: "qa-AC237")

        app = launch(done: 3)
        assertProgress(app, "100%, 3 of 3 tasks done")
        line = lineFrame(app)
        assertBar(app, line, atX: line.minX + 1, is: ProgressBar.fill, "left end at 100%")
        assertBar(app, line, atX: line.maxX - 1, is: ProgressBar.fill, "right end at 100%")
        keepScreenshot(app, named: "AC237 full bar")
    }

    func testAC246LineIsOneItem() throws {
        let (server, url) = try startServer()
        let app = launchShare(server, url)

        assertProgress(app, "20%, 1 of 5 tasks done")
        func elements(labelled label: String) -> XCUIElementQuery {
            app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
        }
        let named = elements(labelled: "Tasks done")
        XCTAssertEqual(named.count, 1, "items named 'Tasks done'")
        XCTAssertEqual(named.firstMatch.identifier, "progress-line")
        XCTAssertEqual(named.firstMatch.value as? String, "20%, 1 of 5 tasks done")
        for label in ["1 of 5 tasks done", "20%", "Progress"] {
            XCTAssertEqual(elements(labelled: label).count, 0, "items named '\(label)'")
        }
        keepScreenshot(app, named: "qa-AC246")
    }

    func testAC256LineMatchesTheStatedValues() throws {
        let (server, url) = try startServer()
        let app = launchShare(server, url)

        let line = lineFrame(app)
        XCTAssertEqual(line.minY - app.staticTexts["app-title"].frame.maxY, 12, accuracy: 1, "title to line")
        XCTAssertEqual(app.textFields["new-task-field"].frame.minY - line.maxY, 12, accuracy: 1, "line to add row")
        XCTAssertEqual(line.minX, 16, accuracy: 1, "left margin")
        XCTAssertEqual(line.maxX, app.frame.maxX - 16, accuracy: 1, "right margin")

        // One row of pixels, half-way up the bar, without the point around the place where the colours meet.
        let fifth = line.width / 5
        let row = CGRect(x: line.minX + 1, y: line.maxY - 3, width: fifth - 2, height: 0)
        let filled = colors(app, in: row)
        XCTAssertEqual(pixelCount(ProgressBar.fill, in: filled), filled.count, "first fifth of the bar")
        let rest = colors(app, in: CGRect(x: row.maxX + 2, y: row.minY, width: line.width - fifth - 2, height: 0))
        XCTAssertEqual(pixelCount(ProgressBar.track, in: rest), rest.count, "rest of the bar")

        // The fill has a round end of its own: the track shows in its top right corner.
        let end = line.minX + fifth
        assertBar(app, line, atX: end - 1, is: ProgressBar.fill, "end of the fill, half-way up")
        assertColor(app, at: CGPoint(x: end - 0.2, y: line.maxY - 5.8), is: ProgressBar.track,
                    "top right corner of the fill")

        assertBarIsSixHigh(app, line, atX: line.minX + fifth / 2, in: ProgressBar.fill, "the fill")
        assertBarIsSixHigh(app, line, atX: line.midX, in: ProgressBar.track, "the track")

        let gap = colors(app, in: CGRect(x: line.minX, y: line.maxY - 12, width: line.width, height: 6))
        XCTAssertEqual(pixelCount(Self.screen, in: gap), gap.count, "not only the screen colour above the bar")
        let aboveGap = colors(app, in: CGRect(x: line.minX, y: line.maxY - 18, width: line.width, height: 6))
        XCTAssertLessThan(pixelCount(Self.screen, in: aboveGap), aboveGap.count, "no text right above the gap")
        keepScreenshot(app, named: "qa-AC256")
    }
}
