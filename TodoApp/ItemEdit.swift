import Foundation

enum EditTarget: Hashable, Sendable {
    case todo(Int)
    case group(Int)
}

/// The one open edit: what is being edited, the typed text and the message under the field.
struct ItemEdit: Equatable {
    let target: EditTarget
    var text: String
    var error: String?

    var trimmedText: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
}
