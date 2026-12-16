import Foundation

enum GroupName {
    enum Check: Equatable {
        case empty
        case tooLong
        case duplicate
        /// Carries the trimmed name.
        case valid(String)
    }

    private static let maxLength = 50

    static func check(_ raw: String, existing: [TodoGroup]) -> Check {
        let name = trimmed(raw)
        if name.isEmpty { return .empty }
        if name.count > maxLength { return .tooLong }
        let key = name.lowercased()
        if existing.contains(where: { trimmed($0.name).lowercased() == key }) { return .duplicate }
        return .valid(name)
    }

    private static func trimmed(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
