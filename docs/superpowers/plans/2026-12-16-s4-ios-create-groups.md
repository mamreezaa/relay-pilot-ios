# S4: Create groups and add tasks to them from the iPhone app — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A person can create a group and add tasks to a picked group in the iPhone app.

**Architecture:** A pure `GroupName.check` holds the name rules. `APIClient` gains `POST /groups` and an optional `groupId` on `POST /todos`. `TodoListModel` gains the group name draft, its error, an in-flight flag and the picked group. `TodoListView` gains a Group picker in the add row and a New group row between the add row and the search field.

**Tech Stack:** Swift 6, SwiftUI, Observation, XCTest/XCUITest, XcodeGen. iOS 27.2.

**Spec:** `specs/13-todo-groups/spec.md` (slice S4 of `specs/13-todo-groups/plan.md`)

## Global Constraints

- Slice ACs: AC67, AC96, AC97, AC98, AC99, AC100, AC102, AC104, AC106, AC107. The iOS side of AC62, AC63, AC64, AC65, AC66, AC68, AC69, AC79, AC108 and the create step of AC75 is built here too.
- R1: the name is trimmed and must be 1-50 characters, counted in grapheme clusters. The new group appears below the existing groups and the field clears.
- R2: an empty name does nothing. Over 50 shows 'Group name must be 1-50 characters'. A name already used, after trimming and ignoring case but not accents, shows 'A group with this name already exists'. In both error cases the typed name stays and no group is created. The app makes these checks against its loaded groups before sending anything.
- R3: the Group picker lists 'No group' first, then every group, oldest first. It starts on 'No group', keeps its choice after each Add, is not changed by creating a group, and is kept in memory only.
- R15: Create group is not optimistic: the group appears only after `201`. Further taps are ignored while the request is in flight. On `400` or `409` the API's message shows as is under the field. Any other failure, including a `400`/`409` without a readable error message, replaces the whole screen with 'Can't reach the server' until the next launch. A late success never hides the server-down screen.
- R16: adding with a group picked sends `title` and `groupId`. With 'No group' the body is exactly `{"title":"..."}`. A `400` 'group not found' shows under the task field and the typed text stays.
- R17: the New group row sits below the add-task row and above the search field; the search field stays directly above the list. The group controls show only once the list has loaded.
- R8: adding a task or creating a group leaves the search query unchanged.
- R21: no rename, delete, move, reorder, collapse, count, colour or icon for groups. On the loaded screen the only buttons are Add, Create group and the Group picker (3).
- Accessibility ids: `new-group-field`, `create-group-button`, `group-error`, `group-picker`. No `.toolbar`, `.contextMenu`, `.swipeActions`, `.searchable`, `.refreshable`.
- `TodoListModel.State`, `listContent`, `groupedContent`, `TodoSearch` and `TodoGrouping` keep their shape.
- R20, signed-off tests: change only the expectations that groups make impossible, in place; keep each test's AC ID, name and intent. Allowed here: the button counts in AC37, AC41, AC59 and (S3's) AC70 go from 1 to 3. Any other changed test must be reported by name.
- New test names start with `testAC<n>` (n ≥ 62) and the AC they prove. Every UI test calls `startServer()` or `StubServer.closedPortURL()` and ends with `keepScreenshot(app, named:)`; UI test files end in `UITests.swift`.
- Swift 6 language mode, no new dependency. Do not change `project.yml`, `ci/test.sh`, `specs/` or anything outside this repo. Never push.

## Review Focus

1. A 50-character wide name (50 x 'W') is picked → the task field and Add stay usable and on screen. → Task 3 `testAC102LongGroupNameLeavesTaskFieldUsable`.
2. Create group is in flight when another request fails → the screen stays server-down after the late `201`. → Task 2 `testAC98LateGroupSuccessDoesNotHideServerDown`.
3. Add and Create group are in flight together → both results land, neither blocks the other. → Task 2 `testAC96AddAndCreateGroupInFlightTogetherBothLand`.
4. Keyboard changes the typed group name (autocorrect, double space to a full stop) → the name is sent as typed. → Task 3 turns autocorrection off; Task 4 `testAC62…` types outer double spaces and checks the exact body.
5. The server restarted, so the picked group is gone → 'group not found' shows, the text and the picked group stay, and Add works again on 'No group'. → Task 2 `testAC100…`.

## Verification commands (Mac with simulator)

- After adding a Swift file: `xcodegen generate`.
- Unit tests: `xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' -derivedDataPath ./tmp/dd -only-testing:TodoAppTests` → `** TEST SUCCEEDED **`.
- One UI test class: the same with `-only-testing:TodoAppUITests/<Class>`.
- Send output to a file under `./tmp/` and grep it; it is long. `./tmp/` is ignored locally. Never commit `tmp/`, `TodoApp.xcodeproj/` or `.xcresult`.

---

### Task 1: Name rules and API requests

**Files:**
- Create: `TodoApp/GroupName.swift`, `TodoAppTests/GroupNameTests.swift`
- Modify: `TodoApp/APIClient.swift`, `TodoApp/Copy.swift`, `TodoAppTests/APIClientTests.swift`

**Interfaces:**
- Consumes: `TodoGroup(id:name:)`, `APIError.serverUnreachable`, `APIError.rejected(String)`.
- Produces:
  - `enum GroupName { enum Check: Equatable { case empty, tooLong, duplicate, valid(String) }; static func check(_ raw: String, existing: [TodoGroup]) -> Check }`. `valid` carries the trimmed name. Trim with `.whitespacesAndNewlines`, count `Character`s, limit 50, compare `lowercased()` of the trimmed names (no locale).
  - `Copy.groupNameLength == "Group name must be 1-50 characters"`, `Copy.groupNameTaken == "A group with this name already exists"`.
  - `APIClient.createGroupRequest(name: String) -> URLRequest` and `APIClient.createGroup(name: String) async throws -> TodoGroup`.
  - `createTodoRequest(title: String, groupId: Int? = nil)` and `createTodo(title: String, groupId: Int? = nil)`; existing calls still compile.

- [ ] **Step 1: Write the failing tests.**
  - `GroupNameTests`:
    - `testAC62NameIsTrimmed`: `"  Work  "` → `.valid("Work")`; `"\tWork\n"` → `.valid("Work")`.
    - `testAC63LengthIsCountedInGraphemeClusters`: 50 x '👍' → valid; 51 → `.tooLong`; 50 x '👨‍👩‍👧' → valid; 50 x 'a' with two spaces on each side → valid.
    - `testAC64EmptyOrWhitespaceNameIsEmpty`: `""`, `"   "`, `"\n"` → `.empty`.
    - `testAC65FiftyOneCharactersIsTooLong`: 51 x 'a' → `.tooLong`, 50 x 'a' → valid.
    - `testAC66DuplicateIgnoresCaseAndOuterSpacesButNotAccents`: with Groceries, `" groceries "` and `"GROCERIES"` → `.duplicate`; with Cafe, `"Café"` → `.valid("Café")`; with Café, `"CAFÉ"` → `.duplicate`.
    - `testAC65AC66ErrorTextsMatchTheSpec`: the two `Copy` values, exactly.
  - `APIClientTests`:
    - `testAC62CreateGroupRequestIsPOSTGroupsWithJSONName`: POST, `http://127.0.0.1:5555/groups`, both JSON headers, body exactly `{"name":"Work"}`.
    - `testAC96CreateGroupDecodes201Group`: `201 {"id":1,"name":"Groceries"}` → that `TodoGroup`; one request.
    - `testAC97CreateGroupMaps400And409ToRejectedWithAPIMessage`: 409 'group already exists', 400 'group name must be 1-50 characters' → `.rejected(<message>)`.
    - `testAC98CreateGroupMapsOtherFailuresToServerUnreachable`: `.cannotConnectToHost`, `.timedOut`, 500, 404, 200 with a valid group, 201 'not json', 400 and 409 with 'not json', `{}` and `{"error":42}` → `.serverUnreachable`.
    - `testAC99CreateTodoBodyCarriesGroupIdOnlyWhenGiven`: with `groupId: 1` the parsed JSON object has exactly the keys `title` ('Buy milk') and `groupId` (1); without it the body is exactly `{"title":"Buy milk"}`.
    - `testAC100CreateTodoMapsGroupNotFoundToRejected`: `400 {"error":"group not found"}` → `.rejected("group not found")`. Also `409` with an error body on `POST /todos` is still `.serverUnreachable`.
- [ ] **Step 2: Run the unit tests, see the new ones fail** (a compile failure for missing names counts).
- [ ] **Step 3: Implement.** Share the request building and the '201 decodes, these statuses reject, anything else is unreachable' mapping between `createTodo` (rejects on 400) and `createGroup` (rejects on 400 and 409); do not copy it.
- [ ] **Step 4: Run `TodoAppTests` → pass.** No existing test changes.
- [ ] **Step 5: Commit** `feat: group name rules and create requests (AC62-AC66, AC96-AC100)`.

### Task 2: Model: create a group, add to the picked group

**Files:**
- Modify: `TodoApp/TodoListModel.swift`
- Test: create `TodoAppTests/TodoListModelGroupTests.swift`

**Interfaces:**
- Consumes: everything Task 1 produces.
- Produces on `TodoListModel`:
  - `var newGroupName: String = ""` (any change clears `groupError`), `private(set) var groupError: String?`, `private(set) var isCreatingGroup: Bool`, `func createGroup() async`.
  - `var selectedGroupID: Int? = nil` (nil is 'No group'). `add()` sends the value picked when Add was tapped.

`createGroup()` mirrors `add()`: only when `.loaded`, only when not already creating. `.empty` does nothing (any message stays as it is). `.tooLong` / `.duplicate` set `groupError` and send nothing. On success, and only if the state is still `.loaded`, append to `groups`, clear the field and the error; leave `selectedGroupID`, `searchText`, `draft` and the tasks alone. `.rejected(message)` sets `groupError` to the message. Anything else → `.serverDown`.

- [ ] **Step 1: Write the failing tests** in `TodoListModelGroupTests` (`@MainActor`). Reuse `StubTransport` and `GatedTransport`; extend `GatedTransport` only with a `groupsBody` parameter defaulting to `[]`, if a test needs it.
  - `testAC62CreateGroupAppendsTrimmedGroupAndClearsField`: groups [Groceries], name '  Work  ', `201 {"id":2,"name":"Work"}` → groups [Groceries, Work], `newGroupName` is '', one `POST /groups` with body `{"name":"Work"}`.
  - `testAC63FiftyOneEmojiCreateNothingAndFiftyCreateAGroup`.
  - `testAC64EmptyOrWhitespaceNameSendsNothing`: no POST, no error, the text stays.
  - `testAC65TooLongNameShowsErrorKeepsTextAndEditingHidesIt`: 51 x 'a' → error, same text; setting the same text keeps it; 50 x 'a' hides it.
  - `testAC66DuplicateNameShowsErrorAndKeepsText`: ' groceries ' → error, text kept, one group; with Cafe loaded, 'Café' is sent.
  - `testAC67LocalCheckFailuresSendNoPost`: 'groceries' then 51 x 'a' → the two texts in turn, 0 `POST /groups`.
  - `testAC66DuplicateOfAGroupCreatedInThisSessionIsRejected`: create Groceries, then 'groceries' → duplicate error, one POST in total.
  - `testAC68PickerStartsOnNoGroupAndCreatingDoesNotChangeIt`: nil at start and after a create; with 2 picked, a create keeps 2.
  - `testAC69AddKeepsThePickedGroup`: pick 1, add twice → both tasks have `groupId` 1, `selectedGroupID` is 1, both bodies carry `groupId` 1.
  - `testAC75CreatingFirstGroupReplacesEmptyState`: `groupedContent` `.empty` → one empty Work section.
  - `testAC79AddAndCreateDuringSearchKeepQueryAndHideNonMatches`: AC76 data, query 'milk', add 'Call dad' to Groceries and create 'Home' → `searchText` is 'milk', only Groceries [Buy milk]; cleared query shows 'Call dad' and 'Home'.
  - `testAC96CreateGroupIsNotOptimisticAndRepeatTapsSendOnce`: held POST: groups unchanged and the name kept while in flight, a second and third `createGroup()` return without a request; after `201` one group, one POST.
  - `testAC96AddAndCreateGroupInFlightTogetherBothLand`: both POSTs held, released in either order → task and group both present.
  - `testAC97ServerRejectionShowsAPIMessageAndKeepsText`: 409 'group already exists' → `groupError` is that, text kept, no group; editing hides it; a later success clears it.
  - `testAC98OtherFailuresShowServerDown`: 500, timeout, `201 not json`, `409 not json` → `.serverDown`.
  - `testAC98LateGroupSuccessDoesNotHideServerDown`: `POST /groups` held, `POST /todos/1/complete` fails → server-down; release `201` → still server-down.
  - `testAC98CreateGroupBeforeLoadOrWhenDownSendsNothing`.
  - `testAC99AddSendsGroupIdOnlyWhenPicked`: 1 picked → body object exactly `title` and `groupId`; nil → exactly `{"title":"Buy milk"}`.
  - `testAC100GroupNotFoundShowsUnderTaskFieldAndKeepsText`: 1 picked, 400 'group not found' → `addError`, draft 'Buy milk', tasks unchanged, `selectedGroupID` still 1, `groupError` nil. Then nil picked and `201` → added.
- [ ] **Step 2: Run, see them fail. Step 3: Implement. Step 4: Run `TodoAppTests` → pass.** No existing test changes.
- [ ] **Step 5: Commit** `feat: create groups and add tasks to the picked group in the model (AC62-AC69, AC79, AC96-AC100)`.

### Task 3: The New group row and the Group picker

**Files:**
- Modify: `TodoApp/TodoListView.swift`, `TodoApp/Copy.swift`, `TodoAppUITests/StubServer.swift` (reason phrase for 409 only), `TodoAppUITests/UITestSupport.swift`
- Modify (button count 1 → 3 only): `ScopeUITests` AC37 (both counts), `SearchUITests` AC41 and AC59, `GroupListUITests` AC70
- Test: create `TodoAppUITests/GroupControlsUITests.swift`

**Interfaces:**
- Consumes: `model.newGroupName`, `groupError`, `createGroup()`, `selectedGroupID`, `groups`.
- Produces:
  - `Copy.newGroupPlaceholder == "New group"`, `Copy.createGroupButton == "Create group"`, `Copy.noGroup == "No group"`, `Copy.groupPicker == "Group"`.
  - In `UITestSupport`, for this and later test classes: `pickGroup(_ app:, _ name: String)` (opens `group-picker`, taps the option, waits for the menu to close), `pickerOptions(_ app:) -> [String]` (opens it, returns the option labels from top to bottom, closes it without changing the choice), and `pickedGroup(_ app:) -> String` (the choice shown on the closed picker).

- [ ] **Step 1: First check the risk named in the slice plan:** a closed menu-style picker must count as exactly one button in `app.buttons`. Build the smallest version, count, and only then go on. If a plain `Picker` with `.menu` style does not give one button, or cannot keep a long name on one line, use a `Menu` with an inline `Picker` inside and a one-line label.
- [ ] **Step 2: Write the failing UI tests** in `GroupControlsUITests`:
  - `testAC102NewGroupRowSitsBetweenAddRowAndSearchField`: groups and one task; `new-group-field` is below `new-task-field` and above `search-field`, which is above `todo-list`; `create-group-button` is level with its field; `group-picker` is level with the task field; the field shows the placeholder 'New group'.
  - `testAC102NoGroupControlsWhenServerIsDown`: closed port → none of `new-group-field`, `create-group-button`, `group-picker` exists.
  - `testAC102LongGroupNameLeavesTaskFieldUsable`: a group named 50 x 'W', picked → `new-task-field` is at least 100 points wide, and `group-picker` and `add-button` are hittable and inside the window's width.
  - `testAC68PickerListsNoGroupThenGroupsAndStartsOnNoGroup`: Groceries and Work loaded → options 'No group', 'Groceries', 'Work'; 'No group' is picked. Pick 'Work', terminate, relaunch → 'No group' again.
  - `testAC108NoOutOfScopeGroupControls`: 'Buy milk' in Groceries → exactly 3 buttons (the three ids), heading label exactly 'Groceries', no label containing Rename, Delete, Move, Collapse or Reorder; swiping the heading and the row reveals nothing.
- [ ] **Step 3: Run the class, see it fail. Step 4: Implement.** Add row: task field, picker, Add. Then the `add-error` text. Then the New group row: field (rounded border, autocorrection off) and button. Then `group-error` in red like `add-error`. Then the search field and the list, unchanged. The picker's accessibility label includes 'Group' and the picked name.
- [ ] **Step 5: Update the four signed-off count expectations** listed above. Nothing else in those tests changes.
- [ ] **Step 6: Run** `TodoAppTests`, then all of `TodoAppUITests` → pass.
- [ ] **Step 7: Commit** `feat: add the New group row and the Group picker (AC68, AC102, AC108)`.

### Task 4: Prove creating groups on the simulator

**Files:**
- Test: create `TodoAppUITests/CreateGroupUITests.swift`
- Modify only if a test uncovers a bug: `TodoApp/`

**Interfaces:** Consumes the ids and helpers from Task 3. `StubServer.stub` can be called again mid-test to change the next answer.

- [ ] **Step 1: Write the UI tests**, one per AC, with the spec's example values:
  - `testAC62CreateGroupTrimsAddsBelowAndClearsField`: Groceries loaded, type '  Work  ' → heading 'Work' below 'Groceries', field shows its placeholder again, body exactly `{"name":"Work"}`.
  - `testAC63FiftyOneEmojiAreRejectedAndFiftyAccepted`: 51 x '👍' → the length text, 0 POST; delete one → create → the group shows. If the simulator keyboard cannot type emoji, report it; the unit tests then carry AC63.
  - `testAC64EmptyOrSpacesDoesNothing`: '' then '   ' → no heading, no `group-error`, 0 POST.
  - `testAC65TooLongNameShowsErrorAndEditingHidesIt`: 51 x 'a' → text below the field, field keeps its text; delete one → gone.
  - `testAC66DuplicateNameIsRejectedButAccentsCount`: ' groceries ' → the duplicate text, the text stays, one heading. Second launch with 'Cafe' loaded: 'Café' is created.
  - `testAC67LocalChecksSendNoRequest`: 'groceries', then 51 x 'a' → both texts, 0 `POST /groups`.
  - `testAC75CreatingAGroupReplacesTheEmptyState`: empty state with the query 'milk'; clear it, create 'Work' → the empty state is gone, 'Work' shows with 'No tasks in this group.'
  - `testAC96CreateGroupIsNotOptimisticAndRepeatTapsSendOnePost`: `201` delayed 5 s, three taps → no heading during the wait, then exactly one, one POST.
  - `testAC97ServerRejectionShowsMessageKeepsTextAndEditingHidesIt`: 409 'group already exists' → that text under the field, which holds 'Groceries'; editing hides it.
  - `testAC98OtherFailureReplacesTheWholeScreen`: 500 → 'Can't reach the server', no list, no text field, 0 buttons.
- [ ] **Step 2: Run the class → pass.** Compare typed text case-insensitively where auto-capitalisation may change it, as `AddTaskUITests.testAC28…` does.
- [ ] **Step 3: Commit** `test: prove creating groups in the app (AC62-AC67, AC75, AC96-AC98)`.

### Task 5: Prove adding tasks to groups on the simulator

**Files:**
- Test: create `TodoAppUITests/AddToGroupUITests.swift`
- Modify only if a test uncovers a bug: `TodoApp/`

**Interfaces:** Consumes the ids and helpers from Task 3.

- [ ] **Step 1: Write the UI tests:**
  - `testAC68CreatingGroupsAddsThemToThePickerAndKeepsTheChoice`: create 'Groceries' then 'Work' → options 'No group', 'Groceries', 'Work'; 'No group' is picked.
  - `testAC69TasksGoIntoThePickedGroupAndThePickerKeepsIt`: pick Groceries, add 'Buy milk', then 'Buy eggs' → both between the Groceries and Work headings, the picker still shows Groceries.
  - `testAC79AddAndCreateDuringASearchKeepTheQuery`: AC76 data, query 'milk', add 'Call dad' to Groceries, create 'Home' → the query is 'milk', only Groceries with 'Buy milk'; clear → 'Call dad' and 'Home' show.
  - `testAC99RequestCarriesGroupIdOnlyWhenPicked`: Groceries picked → body object exactly `title` 'Buy milk' and `groupId` 1; then 'No group' → body exactly `{"title":"Buy milk"}`.
  - `testAC100GroupNotFoundShowsUnderTheTaskField`: 400 → 'group not found' below `new-task-field` and above `new-group-field`, the field holds 'Buy milk', the list is unchanged.
- [ ] **Step 2: Run the class → pass. Step 3: Commit** `test: prove adding tasks to groups in the app (AC68, AC69, AC79, AC99, AC100)`.

### Task 6: Delivery proof and README

**Files:**
- Modify: `TodoAppTests/TestConventionTests.swift`, `ci/test_check_merge_order.py`, `README.md`

- [ ] **Step 1: Write the tests.**
  - `ci/test_check_merge_order.py`: `test_AC104_backend_merged_first_exits_0` (through the CLI, list input as `gh pr list` gives it: backend merged and iOS still open, then both merged in order → exit code 0) and `test_AC104_ios_merged_first_exits_1`. The checker itself does not change.
  - `TestConventionTests.testAC106EveryGroupACHasANamedTest`: 62 to 71, 73 to 79, 94 to 100, 102 and 108 each have a declared test.
  - `TestConventionTests.testAC106GroupUITestsUseNewACNumbersAndKeepScreenshots`: in `GroupLaunchUITests`, `GroupListUITests`, `GroupControlsUITests`, `CreateGroupUITests` and `AddToGroupUITests`, every test is `testAC<n>` with n ≥ 62 and passes `uiTestProblems`.
  - `TestConventionTests.testAC106CIRunsUnitTestsForNameRulesGroupingAndSearch`: `ci/test.sh` contains `-only-testing:TodoAppTests`, and `GroupNameTests`, `TodoGroupingTests` and `TodoSearchTests` each declare tests.
  - `TestConventionTests.testAC107ChangedSignedOffTestsKeepTheirNames`: the changed signed-off tests still exist under their exact old names (UI AC37, AC41, AC57, AC59; unit AC23, AC26, AC29, AC30, AC57), and the body of `testAC57SearchingSendsNoRequest` expects one `GET /groups` and one `GET /todos`.
- [ ] **Step 2: Run** `TodoAppTests`, `python3 ci/test_check_merge_order.py` and `python3 ci/test_pick_simulator.py` → pass. Prove each new Swift convention test can fail by breaking its input locally, then undo it.
- [ ] **Step 3: README:** the first paragraph describes the New group row, the Group picker, the local checks and errors, and that a failed Create group also shows the server-down screen. 'Merge order' also covers AC104, with the commands for `feature/13-todo-groups`. The UI-test paragraph lists the new UI-test ACs.
- [ ] **Step 4: Commit** `test: delivery checks for groups, and README (AC104, AC106, AC107)`.
