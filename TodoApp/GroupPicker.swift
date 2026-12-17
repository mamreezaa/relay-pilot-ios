import SwiftUI

/// The menu-style Group picker: 'No group' first, then the groups in order.
///
/// A native pop-up button, because SwiftUI's menu `Picker` wraps a long choice over many
/// lines, and a SwiftUI `Menu` is two nested buttons in the accessibility tree.
struct GroupPicker: UIViewRepresentable {
    let groups: [TodoGroup]
    /// The picked group's ID; nil is 'No group'.
    @Binding var selection: Int?

    /// The cap grows with the text, so that a short name stays readable at large text sizes.
    @ScaledMetric(relativeTo: .subheadline) private var maxWidth = Theme.Sizes.pickerMaxWidth

    func makeUIView(context: Context) -> UIButton {
        var configuration = UIButton.Configuration.plain()
        configuration.titleLineBreakMode = .byTruncatingTail
        configuration.titleTextAttributesTransformer = .init { attributes in
            var attributes = attributes
            attributes.font = Theme.Fonts.picker.uiFont
            return attributes
        }
        configuration.baseForegroundColor = Theme.Colors.accent.uiColor
        configuration.indicator = .popup
        configuration.indicatorColorTransformer = .init { _ in Theme.Colors.accent.uiColor }
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 0, leading: Theme.Sizes.pickerPadding, bottom: 0, trailing: Theme.Sizes.pickerPadding)
        configuration.background.backgroundColor = Theme.Colors.card.uiColor
        configuration.background.cornerRadius = Theme.Sizes.controlCorner
        configuration.cornerStyle = .fixed
        let button = UIButton(configuration: configuration)
        button.showsMenuAsPrimaryAction = true
        button.changesSelectionAsPrimaryAction = true
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        // Options are told apart by ID: a group may itself be called 'No group'.
        let pickedName = groups.first { $0.id == selection }?.name ?? Copy.noGroup
        let options = [action(Copy.noGroup, id: nil)] + groups.map { action($0.name, id: $0.id) }
        button.menu = UIMenu(options: .singleSelection, children: options)
        button.configuration?.title = pickedName
        // Large text shrinks before it is cut, but not below its default size: a long name would get too small.
        button.titleLabel?.minimumScaleFactor = Theme.Fonts.picker.smallestScale(
            for: UIContentSizeCategory(context.environment.dynamicTypeSize))
        button.accessibilityLabel = "\(Copy.groupPicker), \(pickedName)"
    }

    /// As wide as the picked name on one line, up to the cap, or narrower when there is less room.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIButton, context: Context) -> CGSize? {
        let ideal = uiView.intrinsicContentSize
        return CGSize(
            width: min(ideal.width, maxWidth, proposal.width ?? .infinity),
            height: max(Theme.Sizes.controlHeight, ideal.height)
        )
    }

    private func action(_ name: String, id: Int?) -> UIAction {
        UIAction(title: name, state: id == selection ? .on : .off) { _ in selection = id }
    }
}
