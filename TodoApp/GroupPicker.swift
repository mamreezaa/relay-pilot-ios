import SwiftUI

/// The menu-style Group picker: 'No group' first, then the groups in order.
///
/// A native pop-up button, because SwiftUI's menu `Picker` wraps a long choice over many
/// lines, and a SwiftUI `Menu` is two nested buttons in the accessibility tree.
struct GroupPicker: UIViewRepresentable {
    let groups: [TodoGroup]
    /// The picked group's ID; nil is 'No group'.
    @Binding var selection: Int?

    func makeUIView(context: Context) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.titleLineBreakMode = .byTruncatingTail
        let button = UIButton(configuration: configuration)
        button.showsMenuAsPrimaryAction = true
        button.changesSelectionAsPrimaryAction = true
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        // Options are told apart by ID: a group may itself be called 'No group'.
        let pickedName = groups.first { $0.id == selection }?.name ?? Copy.noGroup
        let options = [action(Copy.noGroup, id: nil)] + groups.map { action($0.name, id: $0.id) }
        button.menu = UIMenu(options: .singleSelection, children: options)
        button.configuration?.title = pickedName
        button.accessibilityLabel = "\(Copy.groupPicker), \(pickedName)"
    }

    /// As wide as the picked name on one line, or narrower when there is less room.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIButton, context: Context) -> CGSize? {
        let ideal = uiView.intrinsicContentSize
        return CGSize(width: min(ideal.width, proposal.width ?? ideal.width), height: ideal.height)
    }

    private func action(_ name: String, id: Int?) -> UIAction {
        UIAction(title: name, state: id == selection ? .on : .off) { _ in selection = id }
    }
}
