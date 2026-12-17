# S4: Edit a task title or rename a group in the iPhone app — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A person can correct a task title or a group name in place in the iPhone app.

**Architecture:** `APIClient` gains `PATCH /todos/{id}` and `PATCH /groups/{id}`. `TodoListModel` holds one edit (target, typed text, error) and a saving flag, so an edit survives search and list updates. `TodoListView` shows a pencil on every row and heading and swaps the text for one shared edit line. The field is a small `UITextField` wrapper, because it must select all its text on open, stay focused while it is blocked, and keep the keyboard on an empty Return.

**Tech Stack:** Swift 6, SwiftUI, UIKit text field, Observation, XCTest/XCUITest, XcodeGen. iOS 27.2.

**Spec:** `specs/17-edit-tasks-and-groups/spec.md` (slice S4 of `specs/17-edit-tasks-and-groups/plan.md`)

## Global Constraints

- Slice ACs: AC117, AC121, AC140, AC141, AC142, AC143, AC144, AC145, AC146. The iOS side of AC109 to AC115, AC118, AC119, AC122 to AC124 and AC166 is built and proven here too, with those numbers. Read each AC's example in the spec; the tests use its exact values.
- R1: every task, open or done, has a pencil button named 'Edit <title>', and every group heading has one named 'Rename <name>', next to the heading and not inside it. The heading's own text stays exactly the group name.
- R2: the pencil replaces the text with a single-line field that holds the current text, focused and fully selected, with Save and an × button named 'Cancel'. The fields are named 'Task title' and 'Group name'.
- R4: only one item is in edit mode. Starting another edit drops the first one's unsaved text. Nothing else ends an edit: not adding a task, creating a group, searching or tapping elsewhere.
- R5: while the trimmed text is empty, Save is disabled and Return does nothing. No message.
- R6: a title over 200 characters is sent; the API's message shows. No local title-length check.
- R7: a group name is checked before sending, with `GroupName.check` against the other groups. Messages: 'Group name must be 1-50 characters', 'A group with this name already exists'.
- R8: after an error the field stays open with the typed text. The message hides on any edit and comes back only on Save.
- R9, R10: a saved edit keeps order, group, done state and place. The picker shows the new name and stays picked. Search uses the new title at once.
- R17: tapping an open task still completes it. Only the pencil starts an edit, the pencil never completes, and tapping a row in edit mode does not complete it.
- R18: the new text shows only after `200`. Until then Save, the field, × and all pencils do nothing and nothing on screen changes (no dimming, no spinner). Adding, creating a group, searching and completing other tasks still work. After a `200` only the title or the name is updated.
- R19: `400` or `409` with a readable message shows that message under the field. Anything else, including `404`, shows 'Can't reach the server' on the whole screen. A late success never hides that screen.
- R20: unchanged text after trimming closes the field and sends nothing.
- R30: no delete, move, undo or multi-edit. No app source may contain `EditButton`, `.toolbar`, `.contextMenu`, `.swipeActions`, `.onDelete`, `.onMove`, `.searchable` or `.refreshable`, also not inside a longer name.
- Accessibility ids: `edit-todo-<id>`, `rename-group-<id>`, `edit-field`, `edit-save`, `edit-cancel`, `edit-error`. Existing ids stay.
- Look: keep the app's current look. Take only placement and control order from the design: task edit is icon, field, ×, Save; group edit is field, ×, Save; the message is under that line; pencils sit at the right edge. Colours, fonts, cards and the 'To-do' title are slice S5: do not build them.
- R29: in signed-off tests change only the expectation the pencil makes impossible, in place. Keep the test's name, AC ID and other checks. Allowed: those listed in Tasks 1 and 3. Report any other by name.
- New tests are named `testAC<n>…` with the AC they prove (n ≥ 109). UI test files end in `UITests.swift`; every UI test calls `startServer()` and keeps a screenshot.
- QA screenshots: while the state that proves the AC is on screen, before the test changes it, call `keepScreenshot(app, named: "qa-AC<n>")`, with the part the AC is about in view. Exactly one per AC.
- Swift 6 language mode, no new dependency. Do not change `project.yml`, `ci/`, `specs/` or anything outside this repo. Never push, never switch branches.

## Review Focus

1. The last task of a long list is edited with the keyboard open → the field, × and Save are above the keyboard and usable. → Task 3 `testAC110EditingTheLastTaskStaysAboveTheKeyboard`.
2. A 200-character title or a 50 x 'W' group name → the pencil, and in edit mode × and Save, stay on screen and tappable. → Task 3 `testAC109LongTextsLeaveThePencilsTappable`.
3. Another request fails while an edit is being saved → the screen stays server-down after the late `200`. → Task 2 `testAC145LateEditSuccessDoesNotHideServerDown`.
4. The edited row is hidden by a search while saving, or a task and a group are added meanwhile → the `200` lands on the right item and nothing is lost. → Task 2 `testAC142OtherActionsStillWorkDuringASave`.
5. The hidden edit row comes back after the search is cleared → the search field keeps the focus and the edit keeps its text. → Task 4 `testAC114…`.

## Verification commands (Mac with simulator)

- After adding a Swift file: `xcodegen generate`.
- Unit tests: `xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' -derivedDataPath ./tmp/dd -only-testing:TodoAppTests` → `** TEST SUCCEEDED **`.
- One UI test class: the same with `-only-testing:TodoAppUITests/<Class>`.
- Send output to a file under `./tmp/` and grep it. Never commit `tmp/`, `TodoApp.xcodeproj/` or `.xcresult`.

---

### Task 1: PATCH requests

**Files:**
- Modify: `TodoApp/APIClient.swift`
- Test: `TodoAppTests/APIClientTests.swift`, `TodoAppTests/ScopeTests.swift`

**Interfaces:**
- Consumes: `APIError.serverUnreachable`, `APIError.rejected(String)`, `Todo`, `TodoGroup`.
- Produces: `APIClient.editTodoRequest(id: Int, title: String) -> URLRequest`, `editTodo(id: Int, title: String) async throws -> Todo`, `renameGroupRequest(id: Int, name: String) -> URLRequest`, `renameGroup(id: Int, name: String) async throws -> TodoGroup`.

- [ ] **Step 1: Write the failing tests** in `APIClientTests`:
  - `testAC141EditRequestsArePATCHWithJSONBody`: `PATCH /todos/1`, body exactly `{"title":"Oat milk"}`; `PATCH /groups/1`, body exactly `{"name":"Food"}`; both JSON headers on each.
  - `testAC141EditsDecode200`: a 200 task and a 200 group decode to the matching values; one request each.
  - `testAC144EditsMap400And409ToRejectedWithAPIMessage`: for both calls, 400 and 409 with `{"error":"…"}` → `.rejected(<message>)`. Use 'title must be 1-200 characters', 'group name must be 1-50 characters' and 'group already exists'.
  - `testAC145EditsMapOtherFailuresToServerUnreachable`: for both calls: `.timedOut`, `.cannotConnectToHost`, 500, 404 with `{"error":"not found"}`, 201 with a valid item, 200 'not json', 200 with another id, 400 and 409 with 'not json' and `{}` → `.serverUnreachable`.
- [ ] **Step 2: Update `ScopeTests.testAC37ClientOffersOnlyListCreateComplete`** (signed off; keep its name): the built list also has `PATCH /todos/1` and `PATCH /groups/1`; drop only the ban on `"PATCH"`; the ban on `"DELETE"` stays.
- [ ] **Step 3: Run the unit tests, see the new ones fail** (a compile failure for missing names counts).
- [ ] **Step 4: Implement.** Generalise the private request builder (method) and the 'this status decodes, these statuses reject, anything else is unreachable' mapping so create and edit share them; do not copy them. Both edits reject on 400 and 409. A 200 for another id is unreachable, as in `completeTodo`.
- [ ] **Step 5: Run `TodoAppTests` → pass.**
- [ ] **Step 6: Commit** `feat: PATCH requests for task titles and group names (AC141, AC144, AC145)`.

### Task 2: Edit state and saving rules in the model

**Files:**
- Create: `TodoApp/ItemEdit.swift`, `TodoAppTests/TodoListModelEditTests.swift`
- Modify: `TodoApp/TodoListModel.swift`, `TodoApp/Todo.swift`, `TodoApp/TodoGroup.swift` (`let` to `var` where needed), `TodoAppTests/GatedTransport.swift` (also holds `PATCH`; a way to give `GET /groups` a body)

**Interfaces:**
- Consumes: Task 1's `editTodo`, `renameGroup`; `GroupName.check(_:existing:)`; `Copy.groupNameLength`, `Copy.groupNameTaken`.
- Produces, in `ItemEdit.swift`:
  - `enum EditTarget: Hashable, Sendable { case todo(Int), group(Int) }`
  - `struct ItemEdit: Equatable { let target: EditTarget; var text: String; var error: String? }`
- Produces, on `TodoListModel`:
  - `private(set) var edit: ItemEdit?`
  - `private(set) var isSavingEdit: Bool`
  - `var editText: String { get set }`: `edit?.text ?? ""`; the setter does nothing without an edit, while saving, or for equal text; otherwise it sets the text and clears `error`.
  - `var canSaveEdit: Bool`: there is an edit and its trimmed text is not empty. It does not depend on `isSavingEdit` (nothing may change on screen during a save).
  - `private(set) var editWantsFocus: Bool`: true only from `startEdit` until `editDidTakeFocus()` or the end of the edit, so a row that comes back after a search does not take the focus.
  - `func startEdit(_ target: EditTarget)`, `func cancelEdit()`, `func editDidTakeFocus()`, `func saveEdit() async`.

**Rules:** `startEdit`, `cancelEdit` and `saveEdit` do nothing while `isSavingEdit` or when the state is not `.loaded`. `startEdit` takes the item's current text and ignores an unknown id. `saveEdit` order: empty → nothing; equal to the current text after trimming → close, no request; group name check against all groups but its own → error; else send. On success find the item again by id in the current state and set only its title or name, from the server's answer, then close the edit. `complete()` sets only `done` from its answer.

- [ ] **Step 1: Write the failing tests** in `TodoListModelEditTests` (use `StubTransport`/`GatedTransport`, with the spec examples' values):
  - `testAC110StartEditHoldsTheCurrentTextAndAsksForFocusOnce`
  - `testAC111SaveTrimsAndClosesTheField` (task and group; body sent is trimmed)
  - `testAC112CancelKeepsTheOldTextAndSendsNothing`
  - `testAC113StartingAnotherEditDropsTheFirst`
  - `testAC114EditSurvivesAddCreateGroupAndSearch`
  - `testAC115EmptyOrSpacesCannotBeSaved` (0 requests, no error, edit stays)
  - `testAC117LongTitleIsSentAndTheAPIMessageShows` (201 x 'a', 400)
  - `testAC118GroupNameErrorsSendNothingAndKeepTheText` ('Work', ' work ', 51 x 'a')
  - `testAC119GroupMayChangeOnlyItsCaseAndAccentsDiffer`
  - `testAC121MessageHidesOnAnyEditAndComesBackOnSave`
  - `testAC122EditKeepsOrderGroupAndDone`
  - `testAC123RenameKeepsPlacePickAndTasks`
  - `testAC124SearchUsesTheNewTitleAtOnce`
  - `testAC141NewTextShowsOnlyAfter200AndRepeatedSavesSendOneRequest` (task and group)
  - `testAC142DuringASaveTypingCancelAndOtherPencilsDoNothing`
  - `testAC142OtherActionsStillWorkDuringASave` (add, create group, search that hides the item, complete another task; then the `200` lands)
  - `testAC143EditAndCompletionInFlightBothCountInEitherOrder` (the edit answers with `"done":false`, the completion with the old title; both orders end as 'Oat milk', done)
  - `testAC144RejectedEditKeepsTheFieldOpenWithTheMessage` (task 400, group 409)
  - `testAC145OtherEditFailuresShowServerDown` (404, 500, timeout, 200 'not json'; task and group)
  - `testAC145LateEditSuccessDoesNotHideServerDown`
  - `testAC146UnchangedTextClosesAndSendsNothing` (trailing space; task and group)
- [ ] **Step 2: Run them, see them fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run `TodoAppTests` → pass.** No other existing test changes.
- [ ] **Step 5: Commit** `feat: one edit at a time in the list model (AC110-AC124, AC141-AC146)`.

### Task 3: Pencils and the edit line

**Files:**
- Create: `TodoApp/EditField.swift` (the `UITextField` wrapper), `TodoApp/EditLine.swift` (field, ×, Save and the message; shared by tasks and groups), `TodoAppUITests/EditModeUITests.swift`
- Modify: `TodoApp/TodoListView.swift`, `TodoApp/Copy.swift` (`Edit <title>`, `Rename <name>`, 'Task title', 'Group name', 'Save', 'Cancel'), `TodoAppUITests/UITestSupport.swift`
- Modify (signed-off tests, R29): `ScopeUITests.swift`, `SearchUITests.swift`, `GroupListUITests.swift`, `GroupControlsUITests.swift`, `CompleteTaskUITests.swift`

**Interfaces:**
- Consumes: everything Task 2 produces.
- Produces, in `UITestSupport.swift`, for Tasks 4 and 5:
  - `openEdit(_ app: XCUIApplication, _ pencilLabel: String) -> XCUIElement`: taps the pencil with this label, waits for `edit-field`, returns it.
  - `replaceEditText(_ app: XCUIApplication, with text: String)`: replaces the whole text of the open field by typing.
  - `requestBodies(_ server: StubServer, _ method: String, _ path: String) -> [String]`; `postBodies` calls it.
  - `patchCount(_ server: StubServer) -> Int`: all `PATCH` requests.

**Decisions:**
- The field blocks typing during a save by refusing the change in `textField(_:shouldChangeCharactersIn:replacementString:)`, not by being disabled: a disabled field loses the focus and the keyboard. Return calls save and never resigns the field itself.
- Focus and select-all happen once, when the field is in a window and `editWantsFocus` is true; then call `editDidTakeFocus()` outside the view update.
- Autocorrection is off in both edit fields, as in the New group field: a correction must be saved as typed.
- The field, pencil, × and Save are each at least 44 high; pencil and × are 44 x 44 tap areas. Text scales with the system text size.
- Pencils and the edit buttons use a button style that keeps its own tap area inside a list row. The complete tap gesture covers the icon and text area only, up to the pencil, and is absent in edit mode.

- [ ] **Step 1: Write the failing UI tests** in `EditModeUITests`:
  - `testAC109EveryTaskAndHeadingHasOnePencil`: the spec example; the set of button labels starting with 'Edit ' or 'Rename ' is exactly the four; the heading label is 'Groceries'.
  - `testAC109LongTextsLeaveThePencilsTappable`: a 200-character title in a group named 50 x 'W'; both pencils hittable inside the window; after opening each edit, × and Save are too.
  - `testAC110PencilOpensAFocusedFieldWithTheTextSelected`: labels 'Task title' / 'Group name', value, typing 'Oat milk' without clearing gives exactly 'Oat milk', Save and Cancel exist; 'Groceries' in the group field.
  - `testAC110EditingTheLastTaskStaysAboveTheKeyboard`: 30 tasks, edit the last one; field, × and Save are hittable and above the keyboard's top.
  - `testAC140PencilEditsAndRowCompletes`: the spec example with its counts (0, then 1).
  - `testAC142DuringASaveNothingElseResponds`: the spec example, `PATCH` delayed by 5 s or more so that all taps land during the wait; assert that the wait was still running after the taps.
  - `testAC166NoOutOfScopeControlsWithPencils`: the spec example's exact button labels, before and after swiping the row and the heading; nothing but `GET` was sent.
- [ ] **Step 2: Run them, see them fail. Prove AC142's blocked field first** (known risk in the plan).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Update the signed-off UI tests and the helper:**
  - AC37 `ScopeUITests`: 3 buttons becomes 5; only the labels 'Edit Buy milk' and 'Edit Call mom' may contain 'Edit'; the other banned words stay.
  - AC41 → 5 and AC59 → 4 in `SearchUITests`; AC70 → 7 in `GroupListUITests`; AC108 → 5 in `GroupControlsUITests`, where only 'Rename Groceries' may contain 'Rename'.
  - AC29 `CompleteTaskUITests`: the tap point moves left to an empty part of the row, right of the title and left of the pencil; assert both.
  - `groupPickerOptions` leaves out the buttons whose id starts with `edit-` or `rename-group-`; fix its comment.
- [ ] **Step 5: Run `TodoAppTests` and all of `TodoAppUITests` → pass.** Look at the kept screenshots of `qa-AC110` and compare placement with the design.
- [ ] **Step 6: Commit** `feat: pencils and edit mode in the list (AC109, AC110, AC140, AC142, AC166)`.

### Task 4: UI tests for editing tasks

**Files:**
- Create: `TodoAppUITests/EditTaskUITests.swift`
- Modify app code only if a test uncovers a bug; say so in the report.

**Interfaces:**
- Consumes: Task 3's ids and helpers; `StubServer.stub(_:_:_:)`, which can be called again during a test to change an answer.

- [ ] **Step 1: Write and run these tests**, each with its spec example's exact values:
  - `testAC111SaveAndReturnSaveTheTrimmedText` (Save, then Return; the bodies sent are `{"title":"Oat milk"}`, `{"title":"Soy milk"}`)
  - `testAC112CancelBringsBackTheOldText` (0 `PATCH`)
  - `testAC113StartingAnotherEditDropsTheFirst`
  - `testAC114OpenEditSurvivesOtherActions` (add, create group, tap an empty part, search 'boss', clear; the field holds 'Oat milk'; typing after clearing still goes to the search field; 0 `PATCH`; Cancel then shows 'Buy milk')
  - `testAC115EmptyTextCannotBeSaved`
  - `testAC117LongTitleIsSentAndTheAPIMessageShows`
  - `testAC122EditKeepsPlaceGroupAndDoneState`
  - `testAC124SearchUsesTheNewTitleAtOnce`
  - `testAC141NewTitleShowsOnlyAfterTheServerAnswers` (3 taps on Save, one `PATCH`, plus the rename body to `/groups/1`)
  - `testAC145NotFoundReplacesTheWholeScreen`
  - `testAC146UnchangedTextSendsNothing` (task and group)
- [ ] **Step 2: Check each test can fail**: for at least AC114, AC122 and AC141 break the behaviour briefly, see the test fail, restore it. Put the evidence in the report.
- [ ] **Step 3: Run the class and `TodoAppTests` → pass.**
- [ ] **Step 4: Commit** `test: edit a task title in the app (AC111-AC117, AC122, AC124, AC141, AC145, AC146)`.

### Task 5: UI tests for renaming groups, README

**Files:**
- Create: `TodoAppUITests/RenameGroupUITests.swift`
- Modify: `README.md`; app code only if a test uncovers a bug (say so in the report).

**Interfaces:**
- Consumes: Task 3's ids and helpers; `pickGroup`, `pickedGroup`, `pickerOptions`.

- [ ] **Step 1: Write and run these tests**, each with its spec example's exact values:
  - `testAC118TakenOrLongNameIsRejected` ('Work', ' work ', 51 x 'a'; 0 `PATCH`; the text stays)
  - `testAC119CaseChangeAndAccentsAreSaved` ('groceries' → 'Groceries'; 'Work' → 'Café' next to 'Cafe')
  - `testAC121MessageHidesOnEditAndComesBackOnSave`
  - `testAC123RenamedGroupKeepsPlaceTasksAndPick` (then add 'Rice': the body has `groupId` 1 and 'Rice' is under 'Food')
  - `testAC144ConflictShowsTheAPIMessage`
- [ ] **Step 2: Update `README.md`:** what the pencils, Save, × and the errors do; the new UI-test ACs in the list under 'UI tests' (AC109 to AC115, AC117 to AC119, AC121 to AC124, AC140 to AC142, AC144 to AC146, AC166; AC143 is a unit test).
- [ ] **Step 3: Run the whole test suite** (`TodoAppTests` and `TodoAppUITests`) → `** TEST SUCCEEDED **`.
- [ ] **Step 4: Commit** `test: rename a group in the app, README (AC118, AC119, AC121, AC123, AC144)`.
