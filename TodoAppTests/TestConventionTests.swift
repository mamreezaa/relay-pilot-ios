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

    /// Names of all tests declared in `text`, in order.
    static func testNames(in text: String) -> [String] {
        text.matches(of: /func (test\w+)\(/).map { String($0.1) }
    }

    /// The code lines of test `name`, without comment lines; nil when it is not declared.
    static func testBody(_ name: String, in text: String) -> String? {
        guard let start = text.range(of: "func \(name)(") else { return nil }
        let rest = text[start.upperBound...]
        let end = rest.range(of: "func ")?.lowerBound ?? rest.endIndex
        return withoutCommentLines(String(rest[..<end]))
    }

    static func withoutCommentLines(_ text: String) -> String {
        text.split(separator: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private func assertNamedTests(forACs numbers: [Int], line: UInt = #line) throws {
        let files = try swiftFiles(in: "TodoAppTests") + swiftFiles(in: "TodoAppUITests")
        let texts = try files.filter { $0.lastPathComponent != "TestConventionTests.swift" }.map(read)
        for n in numbers {
            XCTAssertTrue(texts.contains { Self.declaresTest(forAC: n, in: $0) }, "no test named testAC\(n)", line: line)
        }
    }

    /// The UI test classes follow the convention, and their tests are named after `firstAC` or a later AC.
    private func assertUITestConvention(in classes: [String], firstAC: Int, line: UInt = #line) throws {
        for name in classes {
            let text = try read(RepoRoot.url.appending(path: "TodoAppUITests/\(name).swift"))
            let problems = Self.uiTestProblems(in: text, file: name)
            XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"), line: line)
            for test in Self.testNames(in: text) {
                let number = test.prefixMatch(of: /testAC(\d+)/).flatMap { Int($0.1) } ?? 0
                XCTAssertGreaterThanOrEqual(
                    number, firstAC, "\(name): \(test) must be named testAC<n> with n of \(firstAC) or more", line: line)
            }
        }
    }

    /// `tests` holds the names of the tests that each file must declare.
    private func assertDeclared(_ tests: [String: [String]], line: UInt = #line) throws {
        for (path, names) in tests {
            let declared = Self.testNames(in: try read(RepoRoot.url.appending(path: path)))
            for name in names {
                XCTAssertTrue(declared.contains(name), "\(path) no longer declares \(name)", line: line)
            }
        }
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

    func testAC106EveryGroupACHasANamedTest() throws {
        let files = try swiftFiles(in: "TodoAppTests") + swiftFiles(in: "TodoAppUITests")
        let texts = try files.filter { $0.lastPathComponent != "TestConventionTests.swift" }.map(read)
        for n in Array(62...71) + Array(73...79) + Array(94...100) + [102, 108] {
            XCTAssertTrue(texts.contains { Self.declaresTest(forAC: n, in: $0) }, "no test named testAC\(n)")
        }
    }

    func testAC106GroupUITestsUseNewACNumbersAndKeepScreenshots() throws {
        for name in ["GroupLaunchUITests", "GroupListUITests", "GroupControlsUITests", "CreateGroupUITests", "AddToGroupUITests"] {
            let text = try read(RepoRoot.url.appending(path: "TodoAppUITests/\(name).swift"))
            let problems = Self.uiTestProblems(in: text, file: name)
            XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"))
            for test in Self.testNames(in: text) {
                let number = test.prefixMatch(of: /testAC(\d+)/).flatMap { Int($0.1) } ?? 0
                XCTAssertGreaterThanOrEqual(number, 62, "\(name): \(test) must be named testAC<n> with n of 62 or more")
            }
        }
    }

    func testAC106CIRunsUnitTestsForNameRulesGroupingAndSearch() throws {
        // A whole line of its own: the script also prints this option in an echo.
        let options = try read(RepoRoot.url.appending(path: "ci/test.sh"))
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \\")) }
        XCTAssertTrue(options.contains("-only-testing:TodoAppTests"), "ci/test.sh must run all of TodoAppTests")
        for name in ["GroupNameTests", "TodoGroupingTests", "TodoSearchTests"] {
            let text = try read(RepoRoot.url.appending(path: "TodoAppTests/\(name).swift"))
            XCTAssertFalse(Self.testNames(in: text).isEmpty, "\(name) declares no tests")
        }
    }

    func testAC107ChangedSignedOffTestsKeepTheirNames() throws {
        let changed = [
            "TodoAppUITests/ScopeUITests.swift": ["testAC37NoOutOfScopeControlsAndSwipeRevealsNothing"],
            "TodoAppUITests/SearchUITests.swift": [
                "testAC41SearchFieldSitsBetweenAddRowAndListAndAddsNoButton",
                "testAC59NoOutOfScopeSearchControls",
            ],
            "TodoAppUITests/SearchFlowUITests.swift": ["testAC57SearchingSendsNoRequest"],
            "TodoAppTests/TodoListModelTests.swift": [
                "testAC23LoadOnLaunchFetchesExactlyOnce",
                "testAC26AddBeforeListLoadsOrWhenServerDownSendsNothing",
                "testAC29CompleteMarksRowDoneInPlace",
                "testAC30CompleteWhenNotLoadedSendsNothing",
                "testAC57ChangingSearchTextSendsNoRequest",
            ],
        ]
        for (path, names) in changed {
            let declared = Self.testNames(in: try read(RepoRoot.url.appending(path: path)))
            for name in names {
                XCTAssertTrue(declared.contains(name), "\(path) no longer declares \(name)")
            }
        }
        let flow = try read(RepoRoot.url.appending(path: "TodoAppUITests/SearchFlowUITests.swift"))
        let body = try XCTUnwrap(Self.testBody("testAC57SearchingSendsNoRequest", in: flow))
        for path in ["/groups", "/todos"] {
            XCTAssertTrue(
                body.contains("XCTAssertEqual(server.requestCount(\"GET\", \"\(path)\"), 1)"),
                "testAC57SearchingSendsNoRequest must expect one GET \(path)"
            )
        }
    }

    func testAC164EveryIOSEditACHasANamedTest() throws {
        try assertNamedTests(
            forACs: Array(109...115) + Array(117...119) + Array(121...124) + Array(140...146) + Array(155...162) + [166])
    }

    func testAC164EditAndLookUITestsUseNewACNumbersAndKeepScreenshots() throws {
        try assertUITestConvention(
            in: ["EditModeUITests", "EditTaskUITests", "RenameGroupUITests", "LookUITests", "ListLookUITests", "EditLookUITests"],
            firstAC: 109)
    }

    func testAC164EveryLookACHasOneQAScreenshot() throws {
        let code = try swiftFiles(in: "TodoAppUITests").map { Self.withoutCommentLines(try read($0)) }.joined(separator: "\n")
        let numbers = code.matches(of: /qa-AC(\d+)/).compactMap { Int($0.1) }
        for n in Array(155...160) + [162] {
            XCTAssertEqual(numbers.filter { $0 == n }.count, 1, "number of screenshots named qa-AC\(n)")
        }
    }

    func testAC165ChangedSignedOffTestsKeepTheirNames() throws {
        try assertDeclared([
            "TodoAppTests/ScopeTests.swift": [
                "testAC37AppSourcesDeclareNoOutOfScopeControls",
                "testAC37ClientOffersOnlyListCreateComplete",
            ],
            "TodoAppUITests/ScopeUITests.swift": ["testAC37NoOutOfScopeControlsAndSwipeRevealsNothing"],
            "TodoAppUITests/SearchUITests.swift": [
                "testAC41SearchFieldSitsBetweenAddRowAndListAndAddsNoButton",
                "testAC59NoOutOfScopeSearchControls",
            ],
            "TodoAppUITests/GroupListUITests.swift": ["testAC70UngroupedTasksComeFirstThenGroupsOldestFirst"],
            "TodoAppUITests/GroupControlsUITests.swift": ["testAC108NoOutOfScopeGroupControls"],
            "TodoAppUITests/CompleteTaskUITests.swift": ["testAC29TappingOpenRowCompletesItInPlace"],
        ])
    }

    /// The signed-off tests keep their own checks: shared helpers must not replace them.
    func testAC165SignedOffConventionTestsKeepTheirOwnChecks() throws {
        let text = try read(RepoRoot.url.appending(path: "TodoAppTests/TestConventionTests.swift"))
        for name in [
            "testAC106EveryGroupACHasANamedTest",
            "testAC106GroupUITestsUseNewACNumbersAndKeepScreenshots",
            "testAC107ChangedSignedOffTestsKeepTheirNames",
        ] {
            let body = try XCTUnwrap(Self.testBody(name, in: text), "\(name) is not declared")
            XCTAssertTrue(body.contains("XCTAssert"), "\(name) has no assertion of its own")
            for helper in ["assertNamedTests(", "assertUITestConvention(", "assertDeclared("] {
                XCTAssertFalse(body.contains(helper), "\(name) must not call the shared helper \(helper)")
            }
        }
    }

    func testAC209EveryIOSDeleteACHasANamedTest() throws {
        try assertNamedTests(forACs: Array(167...181) + Array(194...201) + [206, 207, 212])
    }

    func testAC209DeleteUITestsUseNewACNumbersAndKeepScreenshots() throws {
        try assertUITestConvention(in: ["DeleteUITests", "DeleteGroupUITests", "DeleteLookUITests"], firstAC: 167)
    }

    func testAC209EveryDeleteACHasOneQAScreenshot() throws {
        let code = try swiftFiles(in: "TodoAppUITests").map { Self.withoutCommentLines(try read($0)) }.joined(separator: "\n")
        let numbers = code.matches(of: /qa-AC(\d+)/).compactMap { Int($0.1) }
        for n in Array(167...181) + Array(194...198) + [201, 206, 207, 212] {
            XCTAssertEqual(numbers.filter { $0 == n }.count, 1, "number of screenshots named qa-AC\(n)")
        }
    }

    func testAC229NewIOSTestsNameTheirACAndKeepScreenshots() throws {
        try assertNamedTests(forACs: [215, 216, 217, 218, 228, 231])
        try assertUITestConvention(in: ["AppIconUITests"], firstAC: 213)
        let names = Self.testNames(in: try read(RepoRoot.url.appending(path: "TodoAppTests/AppIconTests.swift")))
        XCTAssertFalse(names.isEmpty, "AppIconTests declares no tests")
        for name in names {
            let number = name.prefixMatch(of: /testAC(\d+)/).flatMap { Int($0.1) } ?? 0
            XCTAssertTrue((213...231).contains(number), "\(name) must be named testAC<n> with n from 213 to 231")
        }
    }

    func testAC210ChangedSignedOffTestsKeepTheirNames() throws {
        try assertDeclared([
            "TodoAppTests/ScopeTests.swift": ["testAC37ClientOffersOnlyListCreateComplete"],
            "TodoAppUITests/ScopeUITests.swift": ["testAC37NoOutOfScopeControlsAndSwipeRevealsNothing"],
            "TodoAppUITests/SearchUITests.swift": [
                "testAC41SearchFieldSitsBetweenAddRowAndListAndAddsNoButton",
                "testAC59NoOutOfScopeSearchControls",
            ],
            "TodoAppUITests/GroupListUITests.swift": ["testAC70UngroupedTasksComeFirstThenGroupsOldestFirst"],
            "TodoAppUITests/GroupControlsUITests.swift": ["testAC108NoOutOfScopeGroupControls"],
            "TodoAppUITests/EditModeUITests.swift": ["testAC166NoOutOfScopeControlsWithPencils"],
            "TodoAppUITests/ListLookUITests.swift": [
                "testAC140WholeRowExceptThePencilCompletes",
                "testAC157ListsHeadingsAndEmptyGroups",
            ],
        ])
    }

    func testAC211ReadmeDescribesDeletes() throws {
        let text = try read(RepoRoot.url.appending(path: "README.md"))
        for needle in ["trash button", "Delete \"Groceries\"?", "Delete group", "AC208", "feature/21-delete-tasks-and-groups"] {
            XCTAssertTrue(text.contains(needle), "README.md missing \(needle)")
        }
    }

    func testAC259NewIOSTestsNameTheirACAndKeepScreenshots() throws {
        try assertNamedTests(
            forACs: Array(232...240) + Array(242...248) + Array(250...253) + [256, 258, 262])
        try assertUITestConvention(
            in: ["ProgressLookUITests", "ProgressTextSizeUITests", "ProgressUITests", "ProgressUpdateUITests"],
            firstAC: 232)
        let code = try swiftFiles(in: "TodoAppUITests").map { Self.withoutCommentLines(try read($0)) }.joined(separator: "\n")
        let numbers = code.matches(of: /qa-AC(\d+)/).compactMap { Int($0.1) }
        for n in Array(232...235) + Array(237...240) + Array(242...246) + [248] + Array(250...253) + [256, 258, 262] {
            XCTAssertEqual(numbers.filter { $0 == n }.count, 1, "number of screenshots named qa-AC\(n)")
        }
    }

    func testAC260ChangedSignedOffTestKeepsItsName() throws {
        try assertDeclared(["TodoAppUITests/LookUITests.swift": ["testAC155TitleAndControlsAreInOrder"]])
    }

    func testAC261ReadmeDescribesTheProgressLine() throws {
        let text = try read(RepoRoot.url.appending(path: "README.md"))
        for needle in ["tasks done", "20%", "rounded down", "All tasks count, also those a search hides",
                       "Without tasks, it is hidden", "AC232", "AC262"] {
            XCTAssertTrue(text.contains(needle), "README.md missing \(needle)")
        }
    }

    func testAC36ReadmeDocumentsUITestCommand() throws {
        let text = try read(RepoRoot.url.appending(path: "README.md"))
        for needle in ["xcodebuild test", "-scheme TodoApp", "-only-testing:TodoAppUITests", "name=iPhone 17"] {
            XCTAssertTrue(text.contains(needle), "README.md missing \(needle)")
        }
    }
}
