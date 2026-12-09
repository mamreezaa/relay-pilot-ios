import Foundation

enum TodoRowStyle {
    static func symbolName(done: Bool) -> String {
        done ? "checkmark.circle.fill" : "circle"
    }

    static func isStruckThrough(done: Bool) -> Bool {
        done
    }
}
