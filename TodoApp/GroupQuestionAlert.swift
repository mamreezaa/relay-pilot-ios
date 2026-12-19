import SwiftUI

/// Asks before a group with tasks is deleted. The look comes from iOS.
struct GroupQuestionAlert: ViewModifier {
    let model: TodoListModel

    /// The alert still shows its texts while it closes, when the model has no question any more.
    @State private var lastQuestion: GroupQuestion?

    func body(content: Content) -> some View {
        let question = model.groupQuestion ?? lastQuestion
        content
            .alert(question.map { Copy.deleteGroupTitle($0.name) } ?? "", isPresented: isPresented, presenting: question) { question in
                Button(Copy.cancelButton, role: .cancel) {
                    model.cancelGroupDelete()
                }
                Button(Copy.deleteGroupButton, role: .destructive) {
                    Task { await model.confirmGroupDelete(question) }
                }
            } message: { question in
                Text(Copy.deleteGroupText(taskCount: question.taskCount))
            }
            .onChange(of: model.groupQuestion) { _, new in
                if let new { lastQuestion = new }
            }
    }

    /// However the alert closes, without the red button it is Cancel.
    private var isPresented: Binding<Bool> {
        Binding {
            model.groupQuestion != nil
        } set: { isShown in
            if !isShown { model.cancelGroupDelete() }
        }
    }
}
