import SwiftUI

/// The main action next to a field: white text on the accent colour.
struct FilledButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ControlLabel(configuration: configuration, font: Theme.Fonts.button, padding: Theme.Sizes.addPadding)
            .foregroundStyle(Theme.Colors.onAccent.color)
            .background(Theme.Colors.accent.color, in: ControlLabel.box)
            .opacity(ControlLabel.opacity(configuration))
    }
}

/// The second action next to a field: accent text and border, no fill.
struct OutlinedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ControlLabel(configuration: configuration, font: Theme.Fonts.smallButton, padding: Theme.Sizes.createPadding)
            .foregroundStyle(Theme.Colors.accent.color)
            .overlay {
                ControlLabel.box.strokeBorder(Theme.Colors.accent.color, lineWidth: Theme.Sizes.createBorder)
            }
            .opacity(ControlLabel.opacity(configuration))
    }
}

/// Save in an edit line: accent text without a fill. Lighter while it is disabled.
struct TextButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        ControlLabel(configuration: configuration, font: Theme.Fonts.button, padding: Theme.Sizes.savePadding)
            .foregroundStyle(Theme.Colors.accent.color)
            .opacity(isEnabled ? ControlLabel.opacity(configuration) : Theme.disabledOpacity)
    }
}

/// What the styles share: one line of text, at least 44 high, that takes taps in its whole box.
private struct ControlLabel: View {
    static let box = RoundedRectangle(cornerRadius: Theme.Sizes.controlCorner, style: .continuous)

    let configuration: ButtonStyleConfiguration
    let font: ThemeFont
    let padding: CGFloat

    var body: some View {
        configuration.label
            .font(font.font)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, padding)
            .frame(minHeight: Theme.Sizes.controlHeight)
            .contentShape(Self.box)
    }

    /// Shows that the button is pressed, as the system's own buttons do.
    static func opacity(_ configuration: ButtonStyleConfiguration) -> Double {
        configuration.isPressed ? 0.6 : 1
    }
}
