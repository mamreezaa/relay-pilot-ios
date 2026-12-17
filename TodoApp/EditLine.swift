import SwiftUI

/// The open edit of a task or a group: field, × and Save on one line, the message under it.
struct EditLine<Icon: View>: View {
    let model: TodoListModel
    /// The item this line edits.
    let target: EditTarget
    /// The field's accessibility name.
    let label: String
    /// Stands before the field; empty for a group.
    @ViewBuilder let icon: Icon
    /// The last message. Its space stays when it hides: if a heading gets lower, the list takes the focus from its field.
    @State private var lastError: String?

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                icon
                EditField(model: model, target: target, label: label)
                    .accessibilityIdentifier("edit-field")
                IconButton(symbol: "xmark", label: Copy.cancelButton) { model.cancelEdit() }
                    .accessibilityIdentifier("edit-cancel")
                Button {
                    Task { await model.saveEdit() }
                } label: {
                    Text(Copy.saveButton)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(!model.canSaveEdit)
                .accessibilityIdentifier("edit-save")
            }
            if let error = model.edit?.error {
                Text(error)
                    .font(.body) // also in a heading, which has a font of its own
                    .foregroundStyle(.red)
                    .accessibilityIdentifier("edit-error")
            } else if let lastError {
                Text(lastError)
                    .font(.body)
                    .hidden()
            }
        }
        .onChange(of: model.edit?.error) { _, error in
            if let error { lastError = error }
        }
    }
}

/// A symbol with a tap area of at least 44 x 44 that stays its own inside a list row.
struct IconButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(Theme.Fonts.body.font)
                .foregroundStyle(Theme.Colors.secondaryText.color)
                .frame(minWidth: Theme.Sizes.controlHeight, minHeight: Theme.Sizes.controlHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
    }
}
