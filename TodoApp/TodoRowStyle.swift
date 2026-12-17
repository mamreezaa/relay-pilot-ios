import Foundation

enum TodoRowStyle {
    static func symbolName(done: Bool) -> String {
        done ? "checkmark.circle.fill" : "circle"
    }

    static func isStruckThrough(done: Bool) -> Bool {
        done
    }

    static func iconColor(done: Bool) -> ThemeColor {
        done ? Theme.Colors.accent : Theme.Colors.openIcon
    }

    static func titleColor(done: Bool) -> ThemeColor {
        done ? Theme.Colors.doneText : Theme.Colors.text
    }
}
