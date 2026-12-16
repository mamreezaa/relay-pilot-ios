# S3: See tasks under their groups in the iPhone app — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** At launch the app loads groups and tasks, then shows ungrouped tasks first and each group as a heading with its tasks, also while searching.

**Architecture:** `TodoListModel.loadOnLaunch` requests `GET /todos` and `GET /groups` at the same time and keeps the groups in a separate `groups` property. A pure `TodoGrouping` function turns the existing search result (`TodoListContent`), the groups and the query into ungrouped tasks, group sections, or the empty / no-match state. `TodoListView` renders that as one `List` with a `Section` per group.

**Tech Stack:** Swift 6, SwiftUI, Observation, XCTest/XCUITest, XcodeGen. iOS 27.2.

**Spec:** `specs/13-todo-groups/spec.md` (slice S3 of `specs/13-todo-groups/plan.md`)

## Global Constraints

- Slice ACs: AC73, AC94, AC95. The iOS side of AC70, AC71, AC74, AC76, AC77, AC78 and part of AC75 is built here too, with stubbed groups.
- NOT in this slice (S4 does it): creating a group, the New group row, the Group picker, sending `groupId` in `POST /todos`, group name rules. Add no button, field or picker: `app.buttons.count` stays 1 on the loaded screen.
- R4: ungrouped tasks first with no heading; then each group, oldest first (the order `GET /groups` returns), as a heading with only the group name and its tasks under it. A task whose group cannot be found shows with the ungrouped tasks.
- R5: inside a group, tasks keep API order, the same look and tap to complete.
- R6: a group with no tasks shows exactly 'No tasks in this group.' under its heading.
- R7: no tasks and no groups → 'Nothing to do. Add your first task.', whatever the query. With at least one group, the groups show instead.
- R8: search matches task titles only, across all groups. During an active search, groups with no matching task are hidden. Nothing matches → 'No tasks match your search.', also when groups exist but there are no tasks. A whitespace-only query is not an active search.
- R14: on launch `GET /groups` and `GET /todos` are each sent exactly once, always both, even if one fails. The progress indicator stays until both succeed. If either fails, 'Can't reach the server' shows. A task without `groupId` (or with `null`) has no group.
- `TodoListModel.State.loaded([Todo])`, `TodoListModel.listContent`, `TodoListContent`, `TodoSearch.filter` and `TodoSearch.content` keep their exact shape. Signed-off tests compare them.
- One list with accessibility id `todo-list` holds a section per group. Headings show names exactly as saved, not in capitals. No `.toolbar`, `.contextMenu`, `.swipeActions`, `.searchable`, `.refreshable`.
- R20, signed-off tests: change only the expectations that groups make impossible, in place; keep each test's AC ID, name and intent. Allowed here: UI AC57; unit request counts in AC23, AC26, AC29, AC30 and AC57 become per path; the shared unit stubs answer `GET /groups` with `[]`. Any other changed test must be reported by name.
- New test names start with `testAC<n>` (n ≥ 62) and the AC they prove. Every UI test calls `startServer()` or `StubServer.closedPortURL()` and ends with `keepScreenshot(app, named:)`; UI test files end in `UITests.swift`.
- Swift 6 language mode, no new dependency. Do not change `project.yml`, `ci/`, `specs/` or anything outside this repo. Never push.

## Review Focus

1. One launch request fails at once while the other hangs → the server-down screen shows right away, not after the 60 s timeout, and both requests were still sent. → Task 1 `testAC95FailureShowsServerDownWhileOtherRequestIsPending`.
2. The slower launch request succeeds after the other one failed → the screen stays server-down. → same test, after the release.
3. The newest task is in a group and an older one is not → the ungrouped one still comes first, and API order holds inside each. → Task 2 `testAC70…`.
4. A search whose only matches are ungrouped → no heading at all. → Task 2 `testAC76SearchHidesGroupsWithoutMatch`.
5. A group name in lower case ('groceries') → the heading is not upper-cased or capitalised. → Task 3 `testAC70…` compares the label exactly.

## Verification commands (Mac with simulator)

- After adding a Swift file: `xcodegen generate`.
- Unit tests: `xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' -derivedDataPath ./tmp/dd -only-testing:TodoAppTests` → `** TEST SUCCEEDED **`.
- One UI test class: the same with `-only-testing:TodoAppUITests/<Class>`.
- Send output to a file under `./tmp/` and grep it; it is long. `./tmp/` is ignored locally. Never commit `tmp/`, `TodoApp.xcodeproj/` or `.xcresult`.

---

### Task 1: Load groups and tasks at launch

**Files:**
- Create: `TodoApp/TodoGroup.swift`
- Modify: `TodoApp/Todo.swift`, `TodoApp/APIClient.swift`, `TodoApp/TodoListModel.swift`
- Create: `TodoAppUITests/GroupLaunchUITests.swift`
- Modify (tests): `TodoAppTests/StubTransport.swift`, `TodoAppTests/GatedTransport.swift`, `TodoAppTests/APIClientTests.swift`, `TodoAppTests/TodoListModelTests.swift`, `TodoAppUITests/StubServer.swift`, `TodoAppUITests/SearchFlowUITests.swift` (AC57 only)

**Interfaces:**
- Produces:
  - `struct TodoGroup: Codable, Equatable, Identifiable, Sendable { let id: Int; let name: String }`
  - `Todo` gains `var groupId: Int? = nil` as its last property, so `Todo(id:title:done:)` still compiles and `Todo(id:title:done:groupId:)` works.
  - `APIClient.listGroupsRequest() -> URLRequest` (`GET <base>/groups`, `Accept: application/json`) and `APIClient.fetchGroups() async throws -> [TodoGroup]`, with the same error mapping as `fetchTodos` (share the code, do not copy it).
  - `TodoListModel.groups: [TodoGroup]`, `private(set)`, starts `[]`, set just before `state = .loaded(todos)`.

- [ ] **Step 1: Make the test stubs answer `GET /groups`** (no behaviour change yet, all tests stay green)
  - `StubTransport.init(status:body:)` gains `groupsStatus: Int = 200, groupsBody: String = "[]"`, used for `GET /groups`; `status`/`body` answer everything else. `init(error:)` still fails every request.
  - `GatedTransport` answers `GET /groups` with `[]`. It also gains a way to hold chosen GETs until `release(path:status:body:)`, for the new launch tests; default behaviour (GETs at once, POSTs held) stays.
  - The inline handlers in `TodoListModelTests` (`loadedModel`, `scripted`, `testAC28SuccessfulAddHidesPreviousMessage`) answer `GET /groups` with `[]`, through one shared helper.
  - `StubServer` (UI) answers `GET /groups` with `200 []` unless a test stubs it.
- [ ] **Step 2: Write the failing unit tests**
  - `APIClientTests`:
    - `testAC94GroupsRequestIsGETGroupsOnBaseURL`: method, `http://127.0.0.1:5555/groups`, `Accept`.
    - `testAC94FetchGroupsDecodesGroupsInAPIOrder`: `[{"id":1,"name":"Groceries"},{"id":2,"name":"Work"}]` → the same two `TodoGroup`s in order; `[]` → `[]`.
    - `testAC94TaskGroupIdDecodesNumberNullAndMissing`: `"groupId":1` → 1, `"groupId":null` → nil, no field → nil.
    - `testAC95FetchGroupsMapsFailuresToServerUnreachable`: transport error, timeout, 500, 404, 200 'not json', 200 `{"id":1}` → `.serverUnreachable`.
  - `TodoListModelTests`:
    - `testAC94LaunchRequestsEachListOnceAndKeepsGroups`: two `loadOnLaunch()` calls → one `GET /todos`, one `GET /groups`, nothing else; `groups` is `[Groceries, Work]`; state `.loaded` with the tasks including `groupId`.
    - `testAC94StaysLoadingUntilBothListsArrive`: hold `GET /groups`; once both requests have arrived state is `.loading` and `groups` is `[]`; release → `.loaded`. Same with `GET /todos` held.
    - `testAC95EitherLaunchFailureIsServerDown`: groups 500 with todos `200 []`, and swapped, → `.serverDown`; both paths requested once; `listContent` is nil.
    - `testAC95FailureShowsServerDownWhileOtherRequestIsPending`: `GET /todos` answers 500 while `GET /groups` is held → `.serverDown` before the release; after releasing `200 []` it is still `.serverDown`; both were sent once. Same with the paths swapped.
- [ ] **Step 3: Run the unit tests, see the new ones fail** (a compile failure for the missing names counts).
- [ ] **Step 4: Implement.** In `loadOnLaunch`, run both requests with `async let` and await both, so neither is cancelled before it is sent. The first failure sets `.serverDown` at once. Only when both succeeded, set `groups` and then `.loaded`.
- [ ] **Step 5: Update the signed-off unit expectations in place:** total request counts in `testAC23LoadOnLaunchFetchesExactlyOnce`, `testAC26AddBeforeListLoadsOrWhenServerDownSendsNothing`, `testAC29CompleteMarksRowDoneInPlace`, `testAC30CompleteWhenNotLoadedSendsNothing` and `testAC57ChangingSearchTextSendsNoRequest` become one `GET /todos` and one `GET /groups` (plus the same POSTs as before). Keep them exact: an unexpected extra request must still fail the test. Run unit tests → pass.
- [ ] **Step 6: UI tests.** In `SearchFlowUITests.testAC57SearchingSendsNoRequest` expect exactly two recorded requests: one `GET /groups`, one `GET /todos`. New `GroupLaunchUITests`:
  - `testAC94ProgressShowsUntilBothListsLoadAndEachIsRequestedOnce`: `GET /groups` `200 []` delayed 4 s, `GET /todos` at once with one task. `loading` exists, `todo-list` does not; then `todo-title-1` appears, `loading` is gone; one request per path.
  - `testAC95GroupsFailureShowsServerDown`: `/todos` `200 []`, `/groups` `500`: the text 'Can't reach the server' shows; no `todo-list`, `empty-state`, `new-task-field`, `search-field`; `app.buttons.count` is 0.
  - `testAC95TodosFailureShowsServerDown`: the responses swapped, same checks (share a helper).
- [ ] **Step 7: Run** `TodoAppTests`, then `TodoAppUITests/GroupLaunchUITests`, `/LaunchListUITests`, `/SearchFlowUITests` → all pass.
- [ ] **Step 8: Commit** `feat: load groups and tasks at launch (AC94, AC95)`.

### Task 2: Pure grouping of tasks, groups and query

**Files:**
- Create: `TodoApp/TodoGrouping.swift`
- Modify: `TodoApp/TodoSearch.swift`, `TodoApp/TodoListModel.swift`
- Test: create `TodoAppTests/TodoGroupingTests.swift`; add to `TodoAppTests/TodoListModelTests.swift`

**Interfaces:**
- Consumes: `TodoGroup(id:name:)`, `Todo(id:title:done:groupId:)`, `TodoListModel.groups`, `TodoListContent` (`.empty`, `.noMatch`, `.todos([Todo])`).
- Produces:
  - `struct GroupSection: Equatable, Identifiable { let group: TodoGroup; let todos: [Todo]; var id: Int { group.id } }`
  - `enum GroupedListContent: Equatable { case empty; case noMatch; case grouped(ungrouped: [Todo], sections: [GroupSection]) }`
  - `enum TodoGrouping { static func content(_ content: TodoListContent, groups: [TodoGroup], query: String) -> GroupedListContent }`
  - `TodoSearch.isActive(_ query: String) -> Bool`: true when the trimmed query is not empty. `filter` uses the same trimming, defined once.
  - `TodoListModel.groupedContent: GroupedListContent?`: nil when `listContent` is nil, else `TodoGrouping.content(listContent, groups: groups, query: searchText)`.

Rules for `content`: `.noMatch` → `.noMatch`. `.empty` (no tasks at all): no groups → `.empty`; groups and an active query → `.noMatch`; groups and no active query → every group as an empty section. `.todos(shown)`: ungrouped = those with a nil or unknown `groupId`; one section per group in `groups` order; when the query is active, drop sections with no task.

- [ ] **Step 1: Write the failing tests.** `TodoGroupingTests` calls the function through a helper `content(_ todos:, _ groups:, _ query: = "")` that does `TodoGrouping.content(TodoSearch.content(todos, query: query), groups: groups, query: query)`. Fixtures: groups 1 'Groceries', 2 'Work'.
  - `testAC70UngroupedFirstThenGroupsOldestFirst`: 'Buy milk' (id 1, group 1), 'Call mom' (id 2, no group) → ungrouped `[Call mom]`, sections Groceries `[Buy milk]`, Work `[]`.
  - `testAC71TaskWithUnknownGroupIsUngrouped`: only group 1; 'Buy milk' with `groupId` 9 → ungrouped `[Buy milk]`, Groceries `[]`.
  - `testAC73TasksInGroupKeepAPIOrder`: ids 1 (group 1, done), 2 (group 2), 3 (group 1, open) → Groceries ids `[1, 3]`.
  - `testAC75EmptyOnlyWithoutTasksAndGroups`: no tasks, no groups → `.empty` for '', 'milk' and '   '; with Work → `.grouped` with one empty section.
  - `testAC76SearchHidesGroupsWithoutMatch`: 'Buy milk' in Groceries, 'Email boss' in Work, 'milk' → only Groceries `[Buy milk]`. With an ungrouped 'Call mom' added and the query 'mom' → ungrouped `[Call mom]`, no sections.
  - `testAC77NoMatchHidesEveryGroup`: the AC76 data with 'xyz' → `.noMatch`; Work and no tasks with 'milk' → `.noMatch`.
  - `testAC78GroupNamesAreNotSearchedAndWhitespaceShowsAll`: 'Buy milk' in Groceries, empty Work; 'groceries' → `.noMatch`; three spaces → the same as ''.
  - `TodoListModelTests.testAC73CompleteKeepsTaskInItsGroup`: groups `[Groceries]`, tasks 1 'Buy milk' and 3 'Buy bread' in group 1; `complete(1)` answered with `{"id":1,"title":"Buy milk","done":true,"groupId":1}` → `groupedContent` is Groceries `[milk done, bread]`, nothing ungrouped; one `POST /todos/1/complete`.
  - `TodoListModelTests.testAC95GroupedContentIsNilUnlessLoaded`: nil while loading and when server-down.
- [ ] **Step 2: Run, see them fail. Step 3: Implement. Step 4: Run `TodoAppTests` → pass** (`TodoSearchTests` unchanged).
- [ ] **Step 5: Commit** `feat: group the visible tasks (AC70, AC71, AC73, AC75-AC78)`.

### Task 3: Show the groups as sections in the list

**Files:**
- Modify: `TodoApp/TodoListView.swift`, `TodoApp/Copy.swift`, `README.md`
- Test: create `TodoAppUITests/GroupListUITests.swift`

**Interfaces:**
- Consumes: `TodoListModel.groupedContent` and the types from Task 2; `StubServer` answers `GET /groups` with `200 []` unless stubbed.
- Produces: `Copy.emptyGroup == "No tasks in this group."`; accessibility ids `group-heading-<group id>` (heading text) and `group-empty-<group id>` (empty-group text).

- [ ] **Step 1: Write the failing UI tests** in `GroupListUITests`. Compare positions with `frame.minY` and labels exactly. Standard stub: groups 1 'Groceries', 2 'Work'.
  - `testAC70UngroupedTasksComeFirstThenGroupsOldestFirst`: tasks 1 'Buy milk' (group 1), 2 'Call mom' (`groupId` null); groups 'groceries' (lower case) and 'Work'. Order from the top: 'Call mom', heading 'groceries', 'Buy milk', heading 'Work'. Labels are exactly 'groceries' and 'Work'. Exactly 2 headings. `app.buttons.count` is 1.
  - `testAC71TaskWithUnknownGroupShowsAboveTheGroups`: one group (1), 'Buy milk' with `groupId` 9 → above the heading.
  - `testAC73TappingTaskInGroupCompletesItInPlace`: group 1 with open tasks 1 'Buy milk' and 3 'Buy bread', and Work below. Tap 'Buy milk', stub `POST /todos/1/complete` → `200 {"id":1,"title":"Buy milk","done":true,"groupId":1}`. Icon becomes `checkmark.circle.fill`; the order is heading Groceries, milk, bread, heading Work; exactly one POST.
  - `testAC74EmptyGroupShowsTextUnderItsHeading`: group 'Work', no tasks: 'No tasks in this group.' is below the heading.
  - `testAC75EmptyStateShowsOnlyWithoutTasksAndGroups`: first launch with no tasks and no groups: the empty state shows, also with the query 'milk'. Then stub group 'Work' and relaunch: no empty state, Work shows with 'No tasks in this group.'
  - `testAC76SearchShowsOnlyGroupsWithAMatch`: 'Buy milk' in Groceries, 'Email boss' in Work; 'milk' → heading Groceries and 'Buy milk'; heading Work and 'Email boss' are gone.
  - `testAC77NoMatchShowsNoGroupHeading`: the same data, 'xyz' → 'No tasks match your search.', no heading, no `todo-list`. Then relaunch with only Work and no tasks, 'milk' → the same.
  - `testAC78GroupNamesAreNotSearchedAndSpacesShowEverything`: 'Buy milk' in Groceries and empty Work; 'groceries' → no-match text; clear, type three spaces → both headings, 'Buy milk' and the empty-group text.
- [ ] **Step 2: Run the class, see them fail.**
- [ ] **Step 3: Implement the view.** Switch on `model.groupedContent`. For `.grouped`, one `List` (id `todo-list`): the ungrouped rows first, with no header and no empty section when there are none; then a `Section` per group whose header is the name with `.textCase(nil)` and the heading trait, with the empty-group text when it has no tasks. Reuse `TodoRow`; write the row-plus-tap code once.
- [ ] **Step 4: Run** `TodoAppTests`, then all of `TodoAppUITests` → pass. No signed-off test changes in this task.
- [ ] **Step 5: README:** the first paragraph says the app fetches `GET /todos` and `GET /groups` at launch, how groups show, and that a failure of either shows the server-down screen; the UI-test paragraph lists AC70, AC71, AC73 to AC78, AC94 and AC95. Say nothing about creating groups: S4 adds it.
- [ ] **Step 6: Commit** `feat: show tasks under their groups (AC70, AC71, AC73-AC78)`.
