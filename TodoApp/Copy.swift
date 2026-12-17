import Foundation

enum Copy {
    static let appTitle = "To-do"
    static let emptyState = "Nothing to do. Add your first task."
    static let serverDown = "Can't reach the server"
    static let newTaskPlaceholder = "New task"
    static let addButton = "Add"
    static let searchPlaceholder = "Search tasks"
    static let noMatch = "No tasks match your search."
    static let emptyGroup = "No tasks in this group."
    static let groupNameLength = "Group name must be 1-50 characters"
    static let groupNameTaken = "A group with this name already exists"
    static let newGroupPlaceholder = "New group"
    static let createGroupButton = "Create group"
    static let noGroup = "No group"
    static let groupPicker = "Group"
    static let taskTitleField = "Task title"
    static let groupNameField = "Group name"
    static let saveButton = "Save"
    static let cancelButton = "Cancel"

    static func editTask(_ title: String) -> String { "Edit \(title)" }
    static func renameGroup(_ name: String) -> String { "Rename \(name)" }
}
