import SwiftUI

/// The single-line text field of the open edit.
///
/// A `UITextField`, because SwiftUI's `TextField` cannot refuse typing while it keeps the focus
/// and the keyboard, and gives up the focus on Return.
struct EditField: UIViewRepresentable {
    let model: TodoListModel
    /// The item this field edits.
    let target: EditTarget
    let label: String

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model, target: target)
    }

    func makeUIView(context: Context) -> UITextField {
        let field = WindowAwareTextField()
        let inset = Theme.Sizes.editBorder + Theme.Sizes.editFieldPadding
        field.textInsets = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)
        field.backgroundColor = Theme.Colors.card.uiColor
        field.layer.borderWidth = Theme.Sizes.editBorder
        field.autocorrectionType = .no
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged), for: .editingChanged)
        field.didEnterWindow = { [coordinator = context.coordinator] in coordinator.takeFocus($0) }
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.target = target
        field.accessibilityLabel = label
        let border = model.edit?.error == nil ? Theme.Colors.accent : Theme.Colors.error
        field.layer.borderColor = border.uiColor.cgColor
        if field.text != model.editText { field.text = model.editText }
        // The list may reuse the field of the last edit, which then does not enter its window again.
        if model.editWantsFocus, field.window != nil { context.coordinator.takeFocus(field) }
    }

    /// As wide as there is room for, and at least 44 high.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextField, context: Context) -> CGSize? {
        let ideal = uiView.intrinsicContentSize
        return CGSize(width: proposal.width ?? ideal.width, height: max(Theme.Sizes.controlHeight, ideal.height))
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        private let model: TodoListModel
        /// Follows the field when the list reuses it for another item.
        var target: EditTarget

        init(model: TodoListModel, target: EditTarget) {
            self.model = model
            self.target = target
        }

        /// Focuses `field` and selects its text, once per opened edit.
        func takeFocus(_ field: UITextField) {
            // Not now: this is called during view updates, when the model must not change.
            // The field of the edit before can still be in its window: only the open edit's field may take the focus.
            // With two tasks waiting for that field, the first one clears `editWantsFocus` and the second does nothing.
            Task {
                guard model.editWantsFocus, model.edit?.target == target,
                      field.window != nil, field.becomeFirstResponder() else { return }
                field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
                model.editDidTakeFocus()
            }
        }

        /// During a save the field refuses every change, but keeps the focus and the keyboard.
        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange,
                       replacementString string: String) -> Bool {
            !model.isSavingEdit
        }

        @objc func textChanged(_ field: UITextField) {
            // Composed text arrives without `shouldChangeCharactersIn`.
            if model.isSavingEdit {
                field.text = model.editText
                return
            }
            model.editText = field.text ?? ""
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            Task { await model.saveEdit() }
            return false
        }
    }
}

private final class WindowAwareTextField: BoxUITextField {
    var didEnterWindow: ((UITextField) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { didEnterWindow?(self) }
    }
}
