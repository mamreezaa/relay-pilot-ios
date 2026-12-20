import XCTest

@MainActor
final class AppIconUITests: XCTestCase {
    private static let blue = [0x2F, 0x5B, 0xEA]
    private static let white = [0xFF, 0xFF, 0xFF]
    private static let screenColor = [0xF2, 0xF2, 0xF5]

    /// The share of `pixels` that have the colour `expected`, within `tolerance` per channel.
    private func share(of pixels: [[Int]], _ expected: [Int], within tolerance: Int) -> Double {
        let matches = pixels.filter { zip($0, expected).allSatisfy { abs($0 - $1) <= tolerance } }
        return Double(matches.count) / Double(max(1, pixels.count))
    }

    /// Goes to the home screen page that shows `icon`, starting from any page.
    private func showPage(of icon: XCUIElement, on homeScreen: XCUIApplication) {
        if icon.wait(for: \.isHittable, toEqual: true, timeout: 3) { return }
        // On the home screen the home button goes to the first page.
        XCUIDevice.shared.press(.home)
        for _ in 0..<5 {
            if icon.wait(for: \.isHittable, toEqual: true, timeout: 2) { return }
            homeScreen.swipeLeft()
        }
        XCTAssertTrue(icon.wait(for: \.isHittable, toEqual: true, timeout: 2), "no page shows the icon")
    }

    func testAC216HomeScreenShowsTheMark() throws {
        let (server, url) = try startServer()
        _ = launchGroceries(server, url)
        XCUIDevice.shared.press(.home)
        let homeScreen = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // The exact label: the test runner has an icon too.
        let icon = homeScreen.icons.matching(NSPredicate(format: "label == 'TodoApp'")).firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10), "no icon called TodoApp")
        showPage(of: icon, on: homeScreen)
        pause(seconds: 1) // The end of the page animation.
        keepScreenshot(homeScreen, named: "qa-AC216")

        // The icon's frame also holds its name. The picture is 64 points wide and high, centred, and starts
        // 2 points below the top. The middle 52 points hold the whole tick, but no wallpaper at the round corners.
        let picture = CGRect(x: icon.frame.midX - 26, y: icon.frame.minY + 8, width: 52, height: 52)
        let pixels = colors(homeScreen, in: picture)
        // In this part of the mark the tick covers 13 % and the blue square the other 87 %. Smooth edges and
        // the light that iOS draws on an icon leave 81 % blue. That light also shades the tick, down to
        // (226, 237, 255), so white gets a wider tolerance: 12.7 % of the pixels are within 30.
        let blueShare = share(of: pixels, Self.blue, within: 5)
        let whiteShare = share(of: pixels, Self.white, within: 30)
        XCTAssertGreaterThan(blueShare, 0.7, "share of #2F5BEA in the icon (white: \(whiteShare))")
        XCTAssertGreaterThan(whiteShare, 0.1, "share of white in the icon (blue: \(blueShare))")
    }

    func testAC218AppOpensWithoutALogo() throws {
        let (server, url) = try startServer()
        let app = launchGroceries(server, url)

        let title = app.staticTexts["app-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "no title")
        XCTAssertEqual(title.label, "To-do")
        XCTAssertEqual(title.frame.minX, 16, accuracy: 1)
        let images = app.images.allElementsBoundByIndex.map(\.frame)
            .filter { !$0.isEmpty && $0.minY < title.frame.maxY }
        XCTAssertEqual(images, [], "images in or above the title's row")
        // An image that is hidden from accessibility is not in that list, so look at the pixels too.
        let besideTitle = CGRect(x: title.frame.maxX, y: title.frame.minY,
                                 width: app.frame.maxX - title.frame.maxX, height: title.frame.height)
        XCTAssertEqual(share(of: colors(app, in: besideTitle), Self.screenColor, within: 5), 1,
                       "not only the screen colour beside the title")
        keepScreenshot(app, named: "qa-AC218")
    }
}
