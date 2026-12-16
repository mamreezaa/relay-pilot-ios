import XCTest
@testable import TodoApp

final class GroupNameTests: XCTestCase {
    private let groceries = TodoGroup(id: 1, name: "Groceries")

    func testAC62NameIsTrimmed() {
        XCTAssertEqual(GroupName.check("  Work  ", existing: [groceries]), .valid("Work"))
        XCTAssertEqual(GroupName.check("\tWork\n", existing: [groceries]), .valid("Work"))
    }

    func testAC63LengthIsCountedInGraphemeClusters() {
        let thumbs = String(repeating: "👍", count: 50)
        XCTAssertEqual(GroupName.check(thumbs, existing: []), .valid(thumbs))
        XCTAssertEqual(GroupName.check(thumbs + "👍", existing: []), .tooLong)

        let families = String(repeating: "👨‍👩‍👧", count: 50)
        XCTAssertEqual(GroupName.check(families, existing: []), .valid(families))

        let letters = String(repeating: "a", count: 50)
        XCTAssertEqual(GroupName.check("  \(letters)  ", existing: []), .valid(letters))
    }

    func testAC64EmptyOrWhitespaceNameIsEmpty() {
        for raw in ["", "   ", "\n"] {
            XCTAssertEqual(GroupName.check(raw, existing: [groceries]), .empty, raw.debugDescription)
        }
    }

    func testAC65FiftyOneCharactersIsTooLong() {
        let fifty = String(repeating: "a", count: 50)
        XCTAssertEqual(GroupName.check(fifty + "a", existing: []), .tooLong)
        XCTAssertEqual(GroupName.check(fifty, existing: []), .valid(fifty))
    }

    func testAC66DuplicateIgnoresCaseAndOuterSpacesButNotAccents() {
        XCTAssertEqual(GroupName.check(" groceries ", existing: [groceries]), .duplicate)
        XCTAssertEqual(GroupName.check("GROCERIES", existing: [groceries]), .duplicate)
        XCTAssertEqual(GroupName.check("Café", existing: [TodoGroup(id: 1, name: "Cafe")]), .valid("Café"))
        XCTAssertEqual(GroupName.check("CAFÉ", existing: [TodoGroup(id: 1, name: "Café")]), .duplicate)
    }

    func testAC65AC66ErrorTextsMatchTheSpec() {
        XCTAssertEqual(Copy.groupNameLength, "Group name must be 1-50 characters")
        XCTAssertEqual(Copy.groupNameTaken, "A group with this name already exists")
    }
}
