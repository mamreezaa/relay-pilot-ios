import SwiftUI
import UIKit

struct ThemeColor {
    let hex: UInt32

    var uiColor: UIColor {
        UIColor(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    var color: Color { Color(uiColor: uiColor) }
}

struct ThemeFont {
    let name: String
    let size: CGFloat
    let textStyle: UIFont.TextStyle

    var font: Font {
        .custom(name, size: size, relativeTo: swiftUITextStyle)
    }

    var uiFont: UIFont { uiFont(for: nil) }

    /// The font at the text size of `traits`, or at the system text size when `traits` is nil.
    func uiFont(for traits: UITraitCollection?) -> UIFont {
        let base = UIFont(descriptor: UIFontDescriptor(name: name, size: size), size: size)
        return UIFontMetrics(forTextStyle: textStyle).scaledFont(for: base, compatibleWith: traits)
    }

    /// How far a text may shrink at the text size `category`: down to its size at the default text size.
    func smallestScale(for category: UIContentSizeCategory) -> CGFloat {
        min(1, size / uiFont(for: UITraitCollection(preferredContentSizeCategory: category)).pointSize)
    }

    /// SwiftUI has no conversion from a UIKit text style.
    /// `.extraLargeTitle` and `.extraLargeTitle2` become `.body` too: SwiftUI does not offer them on iOS.
    private var swiftUITextStyle: Font.TextStyle {
        switch textStyle {
        case .largeTitle: .largeTitle
        case .title1: .title
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption1: .caption
        case .caption2: .caption2
        default: .body
        }
    }
}

/// Every colour, font and size of the design. Views take their values from here.
enum Theme {
    enum Colors {
        static let screen = ThemeColor(hex: 0xF2F2F5)
        static let card = ThemeColor(hex: 0xFFFFFF)
        static let searchField = ThemeColor(hex: 0xE4E4E9)
        static let accent = ThemeColor(hex: 0x2F5BEA)
        static let onAccent = ThemeColor(hex: 0xFFFFFF)
        static let text = ThemeColor(hex: 0x1A1A1A)
        static let doneText = ThemeColor(hex: 0x6B6B70)
        /// Headings, empty text, the count of the progress line, pencils, trash buttons and ×.
        static let secondaryText = ThemeColor(hex: 0x5F5F66)
        static let placeholder = ThemeColor(hex: 0x76766F)
        static let searchIcon = ThemeColor(hex: 0x6B6B70)
        static let openIcon = ThemeColor(hex: 0x8A8A90)
        static let divider = ThemeColor(hex: 0xE8E8EC)
        static let error = ThemeColor(hex: 0xB3261E)
        /// The part of the progress bar that is not filled.
        static let progressTrack = ThemeColor(hex: 0xDCDCE2)
    }

    enum Fonts {
        static let title = ThemeFont(name: "Inter-Bold", size: 34, textStyle: .largeTitle)
        static let titleTracking: CGFloat = -0.68
        /// Fields, task titles, and the loading and server-down text.
        static let body = ThemeFont(name: "Inter-Regular", size: 17, textStyle: .body)
        /// Add and Save.
        static let button = ThemeFont(name: "Inter-SemiBold", size: 17, textStyle: .body)
        /// Create group, and the percentage of the progress line.
        static let smallButton = ThemeFont(name: "Inter-SemiBold", size: 15, textStyle: .subheadline)
        static let picker = ThemeFont(name: "Inter-Medium", size: 15, textStyle: .subheadline)
        static let heading = ThemeFont(name: "Inter-SemiBold", size: 13, textStyle: .footnote)
        /// The text of an empty group, the empty state, the no-match text and the count of the progress line.
        static let note = ThemeFont(name: "Inter-Regular", size: 15, textStyle: .subheadline)
        /// Errors.
        static let message = ThemeFont(name: "Inter-Regular", size: 13, textStyle: .footnote)

        /// The font tests read this list: add every new font to it.
        static let all = [title, body, button, smallButton, picker, heading, note, message]
    }

    enum Sizes {
        static let screenMargin: CGFloat = 16
        static let controlHeight: CGFloat = 44
        static let controlCorner: CGFloat = 10
        static let controlGap: CGFloat = 8
        /// Under the title and under the progress line.
        static let titleGap: CGFloat = 12
        /// Between the edge of a field and its text. The messages under the fields line up with it.
        static let fieldPadding: CGFloat = 12
        /// Keeps a field usable next to wide controls.
        static let fieldMinWidth: CGFloat = 100
        /// For the magnifier and the gap after it. With the field's padding this is 36 before the search text.
        static let searchIconSpace: CGFloat = 24
        /// On both sides of the text of Add, of Create group and of the picker.
        static let addPadding: CGFloat = 14
        static let createPadding: CGFloat = 12
        static let pickerPadding: CGFloat = 10
        static let pickerMaxWidth: CGFloat = 112
        static let createBorder: CGFloat = 1
        static let editBorder: CGFloat = 2
        static let cardCorner: CGFloat = 12
        /// Between the edge of a card and its text. Headings line up with it.
        static let cardPadding: CGFloat = 16
        /// Between the last button of a row and the edge of the card.
        static let buttonMargin: CGFloat = 4
        /// Between a card and the next heading.
        static let cardGap: CGFloat = 8
        /// Between the controls and the list.
        static let listMargin: CGFloat = 16
        /// Under the last card.
        static let listEnd: CGFloat = 40
        /// Above and below a heading. Shows only when the name has several lines.
        static let headingPadding: CGFloat = 8
        static let rowHeight: CGFloat = 48
        /// Above and below a task title.
        static let rowPadding: CGFloat = 12
        /// Between the icon and the title.
        static let iconGap: CGFloat = 12
        /// Between the title and the pencil.
        static let titleMargin: CGFloat = 4
        /// Above and below the text of an empty group.
        static let emptyPadding: CGFloat = 13
        /// Above and below the edit line of a task.
        static let editPadding: CGFloat = 2
        /// Under the edit line of a group.
        static let groupEditMargin: CGFloat = 4
        /// Between icon, field, × and Save.
        static let editGap: CGFloat = 4
        /// Between the border of the edit field and its text.
        static let editFieldPadding: CGFloat = 10
        /// On both sides of the Save text.
        static let savePadding: CGFloat = 10
        /// Above and below the message of an edit.
        static let messageTop: CGFloat = 2
        static let messageBottom: CGFloat = 8
        static let divider: CGFloat = 1
        static let icon: CGFloat = 22
        /// The same at every text size.
        static let progressBarHeight: CGFloat = 6
        static let progressBarCorner: CGFloat = 3
        /// Between the texts of the progress line and its bar.
        static let progressBarGap: CGFloat = 6
        /// At least this much between the count and the percentage.
        static let progressTextGap: CGFloat = 12
    }

    static let disabledOpacity: Double = 0.45
}
