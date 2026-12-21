import SwiftUI
import XCTest
@testable import TodoApp

final class ThemeTests: XCTestCase {
    /// The colour as the screen gets it, such as "2F5BEA". Fails when it is not opaque.
    private func rgb(_ color: ThemeColor, line: UInt = #line) -> String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        XCTAssertTrue(color.uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha), line: line)
        XCTAssertEqual(alpha, 1, line: line)
        return [red, green, blue].map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
    }

    private func assertFont(
        _ font: ThemeFont, _ name: String, _ size: CGFloat, _ style: UIFont.TextStyle, line: UInt = #line
    ) {
        XCTAssertEqual(font.name, name, line: line)
        XCTAssertEqual(font.size, size, line: line)
        XCTAssertEqual(font.textStyle, style, line: line)
    }

    func testAC155TitleIs34Bold() {
        assertFont(Theme.Fonts.title, "Inter-Bold", 34, .largeTitle)
        XCTAssertEqual(rgb(Theme.Colors.text), "1A1A1A")
    }

    func testAC156ControlValues() {
        XCTAssertEqual(rgb(Theme.Colors.screen), "F2F2F5")
        XCTAssertEqual(rgb(Theme.Colors.card), "FFFFFF")
        XCTAssertEqual(rgb(Theme.Colors.searchField), "E4E4E9")
        XCTAssertEqual(rgb(Theme.Colors.accent), "2F5BEA")
        XCTAssertEqual(rgb(Theme.Colors.onAccent), "FFFFFF")
        XCTAssertEqual(rgb(Theme.Colors.placeholder), "76766F")
        XCTAssertEqual(rgb(Theme.Colors.searchIcon), "6B6B70")
        XCTAssertEqual(Theme.Sizes.screenMargin, 16)
        XCTAssertEqual(Theme.Sizes.controlHeight, 44)
        XCTAssertEqual(Theme.Sizes.controlCorner, 10)
        XCTAssertEqual(Theme.Sizes.controlGap, 8)
        XCTAssertEqual(Theme.Sizes.pickerMaxWidth, 112)
        XCTAssertEqual(Theme.Sizes.createBorder, 1)
        assertFont(Theme.Fonts.body, "Inter-Regular", 17, .body)
        assertFont(Theme.Fonts.button, "Inter-SemiBold", 17, .body)
        assertFont(Theme.Fonts.smallButton, "Inter-SemiBold", 15, .subheadline)
        assertFont(Theme.Fonts.picker, "Inter-Medium", 15, .subheadline)
        XCTAssertEqual(Theme.Sizes.fieldPadding + Theme.Sizes.searchIconSpace, 36)
    }

    func testAC157ListValues() {
        XCTAssertEqual(rgb(Theme.Colors.card), "FFFFFF")
        XCTAssertEqual(rgb(Theme.Colors.divider), "E8E8EC")
        XCTAssertEqual(rgb(Theme.Colors.accent), "2F5BEA")
        XCTAssertEqual(rgb(Theme.Colors.openIcon), "8A8A90")
        XCTAssertEqual(rgb(Theme.Colors.doneText), "6B6B70")
        XCTAssertEqual(rgb(Theme.Colors.secondaryText), "5F5F66")
        XCTAssertEqual(Theme.Sizes.cardCorner, 12)
        XCTAssertEqual(Theme.Sizes.screenMargin, 16)
        XCTAssertEqual(Theme.Sizes.rowHeight, 48)
        XCTAssertEqual(Theme.Sizes.divider, 1)
        XCTAssertEqual(Theme.Sizes.icon, 22)
        assertFont(Theme.Fonts.body, "Inter-Regular", 17, .body)
        assertFont(Theme.Fonts.heading, "Inter-SemiBold", 13, .footnote)
        assertFont(Theme.Fonts.note, "Inter-Regular", 15, .subheadline)
    }

    func testAC158FontsGrowWithTheSystemTextSize() {
        let large = UITraitCollection(preferredContentSizeCategory: .large)
        let accessibilityLarge = UITraitCollection(preferredContentSizeCategory: .accessibilityLarge)
        for font in Theme.Fonts.all {
            XCTAssertEqual(font.uiFont(for: large).pointSize, font.size, "\(font)")
            XCTAssertGreaterThan(font.uiFont(for: accessibilityLarge).pointSize, font.size, "\(font)")
        }
        XCTAssertEqual(Theme.Fonts.title.font, .custom("Inter-Bold", size: 34, relativeTo: .largeTitle))
        XCTAssertEqual(Theme.Fonts.body.font, .custom("Inter-Regular", size: 17, relativeTo: .body))
        XCTAssertEqual(Theme.Fonts.button.font, .custom("Inter-SemiBold", size: 17, relativeTo: .body))
        XCTAssertEqual(Theme.Fonts.smallButton.font, .custom("Inter-SemiBold", size: 15, relativeTo: .subheadline))
        XCTAssertEqual(Theme.Fonts.picker.font, .custom("Inter-Medium", size: 15, relativeTo: .subheadline))
        XCTAssertEqual(Theme.Fonts.heading.font, .custom("Inter-SemiBold", size: 13, relativeTo: .footnote))
        XCTAssertEqual(Theme.Fonts.note.font, .custom("Inter-Regular", size: 15, relativeTo: .subheadline))
        XCTAssertEqual(Theme.Fonts.message.font, .custom("Inter-Regular", size: 13, relativeTo: .footnote))
    }

    func testAC158EveryTextStyleHasItsSwiftUIStyle() {
        let styles: [(UIFont.TextStyle, Font.TextStyle)] = [
            (.largeTitle, .largeTitle), (.title1, .title), (.title2, .title2), (.title3, .title3),
            (.headline, .headline), (.subheadline, .subheadline), (.body, .body), (.callout, .callout),
            (.footnote, .footnote), (.caption1, .caption), (.caption2, .caption2),
            (UIFont.TextStyle(rawValue: "unknown"), .body),
        ]
        for (uiKit, swiftUI) in styles {
            let font = ThemeFont(name: "Inter-Regular", size: 17, textStyle: uiKit).font
            XCTAssertEqual(font, .custom("Inter-Regular", size: 17, relativeTo: swiftUI), uiKit.rawValue)
        }
    }

    func testAC158ShrunkTextNeverGetsSmallerThanAtTheDefaultTextSize() {
        let font = Theme.Fonts.picker
        for size in [UIContentSizeCategory.extraSmall, .large] {
            XCTAssertEqual(font.smallestScale(for: size), 1, size.rawValue)
        }
        for size in [UIContentSizeCategory.extraLarge, .accessibilityLarge, .accessibilityExtraExtraExtraLarge] {
            let scaled = font.uiFont(for: UITraitCollection(preferredContentSizeCategory: size)).pointSize
            XCTAssertGreaterThan(scaled, 15, size.rawValue)
            XCTAssertEqual(scaled * font.smallestScale(for: size), 15, accuracy: 0.01, size.rawValue)
        }
    }

    func testAC159EditValues() {
        XCTAssertEqual(Theme.Sizes.controlHeight, 44)
        XCTAssertEqual(Theme.Sizes.editBorder, 2)
        XCTAssertEqual(rgb(Theme.Colors.accent), "2F5BEA")
        assertFont(Theme.Fonts.button, "Inter-SemiBold", 17, .body)
    }

    func testAC160ErrorAndDisabledValues() {
        XCTAssertEqual(rgb(Theme.Colors.error), "B3261E")
        assertFont(Theme.Fonts.message, "Inter-Regular", 13, .footnote)
        XCTAssertEqual(Theme.disabledOpacity, 0.45)
    }

    func testAC256ProgressLineValues() {
        assertFont(Theme.Fonts.note, "Inter-Regular", 15, .subheadline)
        assertFont(Theme.Fonts.smallButton, "Inter-SemiBold", 15, .subheadline)
        XCTAssertEqual(rgb(Theme.Colors.secondaryText), "5F5F66")
        XCTAssertEqual(rgb(Theme.Colors.text), "1A1A1A")
        XCTAssertEqual(rgb(Theme.Colors.progressTrack), "DCDCE2")
        XCTAssertEqual(rgb(Theme.Colors.accent), "2F5BEA")
        XCTAssertEqual(Theme.Sizes.titleGap, 12)
        XCTAssertEqual(Theme.Sizes.screenMargin, 16)
        XCTAssertEqual(Theme.Sizes.progressBarHeight, 6)
        XCTAssertEqual(Theme.Sizes.progressBarCorner, 3)
        XCTAssertEqual(Theme.Sizes.progressBarGap, 6)
        XCTAssertEqual(Theme.Sizes.progressTextGap, 12)
    }
}
