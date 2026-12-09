import XCTest

enum RepoRoot {
    static let url: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
}

final class RepoLayoutTests: XCTestCase {
    func testAC1RepoHoldsXcodeGenProjectAndNoGoModule() {
        let fm = FileManager.default
        XCTAssertTrue(fm.fileExists(atPath: RepoRoot.url.appending(path: "project.yml").path))
        XCTAssertFalse(fm.fileExists(atPath: RepoRoot.url.appending(path: "go.mod").path))
    }

    func testAC20ProjectSpecDeclaresThreeTargetsForIOS27_2() throws {
        let text = try String(contentsOf: RepoRoot.url.appending(path: "project.yml"), encoding: .utf8)
        for needle in [
            "iOS: \"27.2\"", "type: application", "type: bundle.unit-test", "type: bundle.ui-testing",
            "TodoApp:", "TodoAppTests:", "TodoAppUITests:",
        ] {
            XCTAssertTrue(text.contains(needle), "project.yml missing \(needle)")
        }
    }
}
