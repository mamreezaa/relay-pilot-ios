import SwiftUI

/// A text field that is a box with round corners. The whole box takes taps, not only the text line.
class BoxUITextField: UITextField {
    /// The space between the edges of the box and the text.
    var textInsets = UIEdgeInsets.zero {
        didSet { if textInsets != oldValue { setNeedsLayout() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        font = Theme.Fonts.body.uiFont
        adjustsFontForContentSizeCategory = true
        textColor = Theme.Colors.text.uiColor
        tintColor = Theme.Colors.accent.uiColor
        layer.cornerRadius = Theme.Sizes.controlCorner
        layer.cornerCurve = .continuous
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func textRect(forBounds bounds: CGRect) -> CGRect {
        super.textRect(forBounds: bounds).inset(by: textInsets)
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        super.editingRect(forBounds: bounds).inset(by: textInsets)
    }
}

/// The text field of the controls above the list.
///
/// A `UITextField`, because SwiftUI's `TextField` takes taps only on its text line.
struct BoxTextField: UIViewRepresentable {
    /// Also the accessibility name.
    let placeholder: String
    @Binding var text: String
    var background = Theme.Colors.card
    var leadingInset = Self.textInset
    var autocorrection = UITextAutocorrectionType.default
    var capitalization = UITextAutocapitalizationType.sentences

    static let textInset: CGFloat = 12

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeUIView(context: Context) -> BoxUITextField {
        let field = BoxUITextField()
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder, attributes: [.foregroundColor: Theme.Colors.placeholder.uiColor])
        field.accessibilityLabel = placeholder
        field.backgroundColor = background.uiColor
        field.autocorrectionType = autocorrection
        field.autocapitalizationType = capitalization
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: BoxUITextField, context: Context) {
        context.coordinator.text = $text
        field.textInsets = UIEdgeInsets(top: 0, left: leadingInset, bottom: 0, right: Self.textInset)
        if field.text != text { field.text = text }
    }

    /// As wide as there is room for, and at least 44 high.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: BoxUITextField, context: Context) -> CGSize? {
        let ideal = uiView.intrinsicContentSize
        return CGSize(width: proposal.width ?? ideal.width, height: max(Theme.Sizes.controlHeight, ideal.height))
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        @objc func textChanged(_ field: UITextField) {
            text.wrappedValue = field.text ?? ""
        }

        /// Return only hides the keyboard.
        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            field.resignFirstResponder()
            return true
        }
    }
}
