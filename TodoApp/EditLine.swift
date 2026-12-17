import SwiftUI

/// The open edit of a task or a group: field, × and Save on one line, the message under it.
struct EditLine<Icon: View>: View {
    let model: TodoListModel
    /// The item this line edits.
    let target: EditTarget
    /// The field's accessibility name.
    let label: String
    /// Around the line, but not around the message.
    let padding: EdgeInsets
    /// Stands before the field; empty for a group.
    @ViewBuilder let icon: Icon

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Sizes.editGap) {
                icon
                EditField(model: model, target: target, label: label)
                    .accessibilityIdentifier("edit-field")
                    .frame(minWidth: Theme.Sizes.fieldMinWidth) // stays usable next to a wide Save
                IconButton(symbol: "xmark", label: Copy.cancelButton) { model.cancelEdit() }
                    .accessibilityIdentifier("edit-cancel")
                Button(Copy.saveButton) {
                    Task { await model.saveEdit() }
                }
                .buttonStyle(TextButtonStyle())
                .disabled(!model.canSaveEdit)
                .accessibilityIdentifier("edit-save")
                .layoutPriority(1) // at large text sizes the field gives way, not the label
            }
            .padding(padding)
            if let error = model.edit?.error {
                Text(error)
                    .font(Theme.Fonts.message.font)
                    .foregroundStyle(Theme.Colors.error.color)
                    .accessibilityIdentifier("edit-error")
                    .padding(.horizontal, Theme.Sizes.cardPadding)
                    .padding(.top, Theme.Sizes.messageTop)
                    .padding(.bottom, Theme.Sizes.messageBottom)
            }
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
