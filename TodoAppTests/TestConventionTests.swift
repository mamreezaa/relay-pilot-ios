import XCTest

final class TestConventionTests: XCTestCase {
    private func swiftFiles(in folder: String, suffix: String = ".swift") throws -> [URL] {
        let dir = RepoRoot.url.appending(path: folder)
        return try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasSuffix(suffix) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func read(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    /// True if some line declares `func testAC<n>` followed by a non-digit.
    static func declaresTest(forAC n: Int, in text: String) -> Bool {
        let prefix = "func testAC\(n)"
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let range = line.range(of: prefix) else { continue }
            guard let next = line[range.upperBound...].first else { continue }
            if !next.isNumber { return true }
        }
        return false
    }

    /// Problems found in one UI test file; empty when every test follows the convention.
    static func uiTestProblems(in text: String, file: String) -> [String] {
        let chunks = text.components(separatedBy: "func test").dropFirst()
        var problems: [String] = []
        if chunks.isEmpty { problems.append("\(file): no tests found") }
        for chunk in chunks {
            let name = "test" + String(chunk.prefix { $0 != "(" })
            if !name.hasPrefix("testAC") { problems.append("\(file): \(name) does not start with testAC") }
            if !chunk.contains("keepScreenshot(") { problems.append("\(file): \(name) never calls keepScreenshot(") }
            if !(chunk.contains("startServer()") || chunk.contains("StubServer.closedPortURL()")) {
                problems.append("\(file): \(name) uses no stub server")
            }
        }
        return problems
    }

    func testAC34EveryACFrom21To33HasANamedTest() throws {
        let files = try swiftFiles(in: "TodoAppTests") + swiftFiles(in: "TodoAppUITests")
        XCTAssertFalse(files.isEmpty, "no test sources found")
        let texts = try files.filter { $0.lastPathComponent != "TestConventionTests.swift" }.map(read)
        for n in 21...33 {
            XCTAssertTrue(texts.contains { Self.declaresTest(forAC: n, in: $0) }, "no test named testAC\(n)")
        }
    }

    func testAC34EveryUITestUsesStubAndKeepsScreenshot() throws {
        let files = try swiftFiles(in: "TodoAppUITests", suffix: "UITests.swift")
        XCTAssertFalse(files.isEmpty, "no UI test files found")
        for file in files {
            let problems = Self.uiTestProblems(in: try read(file), file: file.lastPathComponent)
            XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"))
        }
    }

    func testAC34ConventionChecksRejectBrokenInput() {
        XCTAssertFalse(Self.declaresTest(forAC: 21, in: "func testAC2() {}\nfunc testAC210() {}"))
        XCTAssertFalse(Self.declaresTest(forAC: 21, in: "func testAC21"))
        XCTAssertTrue(Self.declaresTest(forAC: 21, in: "    func testAC21Something() {}"))
        let good = "private func h() {}\nfunc testAC1X() { let (s, u) = try startServer(); keepScreenshot(app, named: \"x\") }"
        XCTAssertEqual(Self.uiTestProblems(in: good, file: "f"), [])
        let closed = "func testAC1X() { StubServer.closedPortURL(); keepScreenshot(a, named: \"x\") }"
        XCTAssertEqual(Self.uiTestProblems(in: closed, file: "f"), [])
        XCTAssertEqual(Self.uiTestProblems(in: "func testAC1X() { startServer() }", file: "f").count, 1)
        XCTAssertEqual(Self.uiTestProblems(in: "func testAC1X() { keepScreenshot(a, named: \"x\") }", file: "f").count, 1)
        XCTAssertEqual(Self.uiTestProblems(in: "func testLaunch() { startServer(); keepScreenshot(a, named: \"x\") }", file: "f").count, 1)
        XCTAssertEqual(Self.uiTestProblems(in: "no tests here", file: "f").count, 1)
    }

    func testAC34ScreenshotsAreKeptAndStubURLIsPassedInAPIBaseURL() throws {
        let text = try read(RepoRoot.url.appending(path: "TodoAppUITests/UITestSupport.swift"))
        XCTAssertTrue(text.contains("lifetime = .keepAlways"))
        XCTAssertTrue(text.contains("launchEnvironment[\"API_BASE_URL\"]"))
    }

    func testAC60EveryIOSSearchACHasANamedTest() throws {
        let files = try swiftFiles(in: "TodoAppUITests", suffix: ".swift") + swiftFiles(in: "TodoAppTests", suffix: ".swift")
        let texts = try files.filter { $0.lastPathComponent != "TestConventionTests.swift" }.map(read)
        for n in [41, 42, 43, 44, 45, 47, 48, 49, 50, 51, 53, 56, 57, 58, 59, 61] {
            XCTAssertTrue(texts.contains { Self.declaresTest(forAC: n, in: $0) }, "no test named testAC\(n)")
        }
    }

    func testAC36ReadmeDocumentsUITestCommand() throws {
        let text = try read(RepoRoot.url.appending(path: "README.md"))
        for needle in ["xcodebuild test", "-scheme TodoApp", "-only-testing:TodoAppUITests", "name=iPhone 17"] {
            XCTAssertTrue(text.contains(needle), "README.md missing \(needle)")
        }
    }
}
