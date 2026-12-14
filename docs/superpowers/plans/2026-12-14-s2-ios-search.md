# S2: Search tasks in the iPhone app — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A 'Search tasks' field below the Add row filters the loaded tasks on the device (trimmed, case-insensitive substring on the stored title), with a no-match text, and tests pin S2's ACs (AC41, AC47, AC53, AC56, AC57, AC58, AC61) plus the iOS side of the shared ACs (AC42, AC43, AC44, AC45, AC48, AC49, AC50, AC51, AC59, AC60).

**Architecture:** A pure `TodoSearch` enum (new file `TodoApp/TodoSearch.swift`) holds the match rule and the precedence of empty state / no match / list. `TodoListModel` gains an in-memory `var searchText` and a computed `listContent`; it sends no request when `searchText` changes. `TodoListView` shows the search field only in `.loaded` and renders `listContent`. UI tests drive the in-process `StubServer`.

**Tech Stack:** Swift 6, SwiftUI, Observation, XCTest/XCUITest, XcodeGen. iOS 27.2.

**Spec:** `specs/10-todo-search/spec.md` (slice S2 of `specs/10-todo-search/plan.md`)

## Global Constraints

- R3: plain single-line SwiftUI `TextField`, placeholder `Copy.searchPlaceholder == "Search tasks"`, accessibility id `search-field`, below the New task/Add row (and below `add-error` when shown), above the list. No `.searchable`, no `.toolbar`, no clear button, no new button of any kind.
- R4: trim the query with `.whitespacesAndNewlines`; then `title.range(of: query, options: .caseInsensitive) != nil` on the stored title as-is. Not diacritic-insensitive; never `localizedStandardContains`, never `.diacriticInsensitive`. Inner spaces kept. List updates as the person types.
- R5: open and done tasks both searched; API order kept; done look kept (`checkmark.circle.fill` + strikethrough); tap-to-complete still works on filtered rows.
- R6: at least one task and none matches → exactly `Copy.noMatch == "No tasks match your search."`, accessibility id `no-match`, in place of the list (no `todo-list`).
- R7: empty or whitespace-only query → full list.
- R8: zero tasks → `Copy.emptyState` ('Nothing to do. Add your first task.') whatever the query; never the no-match text.
- R9: query is in-memory only (`TodoListModel.searchText`); never persisted (no UserDefaults, no `@AppStorage`, no `@SceneStorage`). Relaunch → empty field.
- R10: successful Add keeps `searchText`; a non-matching new task stays hidden; `add()` and `complete()` never touch `searchText`.
- R11: filtering runs on the `.loaded` todos only; changing `searchText` makes no `APIClient` call.
- R12: the search field exists only in `.loaded`; `.loading` and `.serverDown` have none.
- R13: no fuzzy, accent-insensitive, highlight, done/open filter, sort or recent searches.
- R14: test names start with `testAC<n>` (n ≥ 38). Every UI test calls `startServer()` or `StubServer.closedPortURL()` and ends with `keepScreenshot(app, named:)`. Existing `TestConventionTests`, `ScopeTests` and `testAC37…` keep passing.
- Swift 6 language mode; no API newer than the iOS 27.2 SDK; no new dependencies. Do not change `project.yml`, `ci/` or other repos.

## Review Focus

1. A query with a newline or tab around it (paste) → trimmed like spaces. → Task 1 `testAC43TrimsTabsAndNewlines`.
2. Zero tasks + whitespace-only query → empty state, not no-match. → Task 1 `testAC51EmptyStateWinsOverNoMatch` covers both 'milk' and '   '.
3. A failed Add (400 rejected) during a search keeps the query and the filter. → Task 2 `testAC56RejectedAddKeepsSearchText`.
4. Completing a row during a search keeps the query and the row in the filtered list. → Task 2 `testAC47CompleteDuringSearchKeepsSearchTextAndRow`.
5. Software keyboard and autocorrect while typing in the search field (UI tests type 'xyz', 'MILK', 'buy  milk'): autocorrect/auto-capitalisation must not rewrite the query. → Task 3 disables autocorrection and auto-capitalisation on the search field; Task 3/4 UI tests assert the field's value.

## Verification commands (Mac with simulator)

- Once per checkout: `xcodegen generate`.
- Unit tests: `xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath ./tmp/dd -only-testing:TodoAppTests` → `** TEST SUCCEEDED **`.
- One UI test class: same command with `-only-testing:TodoAppUITests/<Class>` → `** TEST SUCCEEDED **`.
- `./tmp/` is git-ignored locally (`.git/info/exclude`); never commit `tmp/`, `TodoApp.xcodeproj/` or `.xcresult`.

---

### Task 1: Pure filter and list-content precedence

**Files:**
- Create: `TodoApp/TodoSearch.swift`
- Test: `TodoAppTests/TodoSearchTests.swift`

**Interfaces:**
- Produces:
  - `enum TodoListContent: Equatable { case empty; case noMatch; case todos([Todo]) }`
  - `enum TodoSearch { static func filter(_ todos: [Todo], query: String) -> [Todo]; static func content(_ todos: [Todo], query: String) -> TodoListContent }`
  - `content`: `todos.isEmpty` → `.empty`; else filtered empty → `.noMatch`; else `.todos(filtered)`.

- [ ] **Step 1: Write the failing tests** (`TodoSearchTests`, `@testable import TodoApp`; fixtures `milk = Todo(id: 1, title: "Buy milk", done: false)`, `mom = Todo(id: 2, title: "Call mom", done: false)`)
  - `testAC61FilterIsAPureFunctionOverTodos`: `TodoSearch.filter([milk, mom], query: "milk") == [milk]`; calling it twice with the same input gives the same result and the input array is unchanged.
  - `testAC42MatchIsCaseInsensitiveSubstring`: 'milk' → `[milk]`; 'MILK' → `[milk]`; 'uy mi' → `[milk]`.
  - `testAC43TrimsOuterSpacesAndKeepsInnerSpaces`: '  milk  ' → `[milk]`; 'buy  milk' (two spaces) → `[]`.
  - `testAC43TrimsTabsAndNewlines`: "\tmilk\n" → `[milk]`.
  - `testAC44MatchIsNotAccentInsensitive`: `filter([Todo(id: 1, title: "Café", done: false)], query: "cafe") == []`.
  - `testAC44MatchRunsOnStoredTitleWithLineBreak`: title `"Buy\nmilk"`: 'buy milk' → `[]`; 'milk' → that task.
  - `testAC45DoneTasksAreSearched`: `[Todo(id:1,"Buy milk",done:true), mom]` with 'milk' → only the done task, still `done == true`.
  - `testAC47FilterKeepsInputOrder`: `[1 'Buy milk', 2 'Call mom', 3 'Buy bread']` with 'buy' → ids `[1, 3]`.
  - `testAC49EmptyQueryReturnsAll` and `testAC50WhitespaceOnlyQueryReturnsAll` ('   '): → `[milk, mom]`.
  - `testAC48ContentIsNoMatchWhenNothingMatches`: `content([milk, mom], query: "xyz") == .noMatch`; `content([milk, mom], query: "milk") == .todos([milk])`.
  - `testAC51EmptyStateWinsOverNoMatch`: `content([], query: "milk") == .empty`; `content([], query: "   ") == .empty`; `content([], query: "") == .empty`.
- [ ] **Step 2: Run** the unit tests → compile failure (`TodoSearch` missing).
- [ ] **Step 3: Implement** `TodoSearch.swift` per Interfaces and R4: `query.trimmingCharacters(in: .whitespacesAndNewlines)`; empty → return `todos`; else `todos.filter { $0.title.range(of: q, options: .caseInsensitive) != nil }`. Foundation only (no SwiftUI import).
- [ ] **Step 4: Run** unit tests → `** TEST SUCCEEDED **`.
- [ ] **Step 5: Commit** `S2: pure task search filter (AC42-AC45, AC47-AC51, AC61)`.

### Task 2: Model holds the query

**Files:**
- Modify: `TodoApp/TodoListModel.swift`
- Test: `TodoAppTests/TodoListModelTests.swift`

**Interfaces:**
- Consumes: `TodoSearch.content(_:query:)`, `TodoListContent` (Task 1).
- Produces: on `TodoListModel`: `var searchText: String = ""` (plain stored var, no `didSet` side effects, never persisted) and `var listContent: TodoListContent?` — `nil` unless `state` is `.loaded(todos)`, then `TodoSearch.content(todos, query: searchText)`.

- [ ] **Step 1: Write the failing tests** (reuse the file's `model(_:)` / `StubTransport` helpers)
  - `testAC57ChangingSearchTextSendsNoRequest`: load `twoTasks`; set `searchText` to 'milk', 'xyz', '' in turn, reading `listContent` after each; `stub.requests.count == 1` (the launch GET); contents are `.todos([Buy milk])`, `.noMatch`, `.todos(both)`.
  - `testAC58ListContentIsNilUnlessLoaded`: fresh model (`.loading`) → `listContent == nil`; a load failing with `URLError(.cannotConnectToHost)` (`.serverDown`) with `searchText = "milk"` → `nil`.
  - `testAC53SearchTextStartsEmpty`: a new model's `searchText == ""` (in-memory only; a relaunch builds a new model).
  - `testAC56AddDuringSearchKeepsSearchTextAndHidesNonMatch`: list `[1 'Buy milk', 2 'Call mom']`, POST `201 {"id":3,"title":"Call dad","done":false}`; `searchText = "milk"`, `draft = "Call dad"`, `await add()` → `searchText == "milk"`, `listContent == .todos([Buy milk])`, `state` holds 3 todos; then `searchText = ""` → `.todos` of ids `[1, 2, 3]`.
  - `testAC56RejectedAddKeepsSearchText`: POST `400 {"error":"title must be 1-200 characters"}`, `searchText = "milk"` → after `add()`, `searchText == "milk"` and `addError` set.
  - `testAC47CompleteDuringSearchKeepsSearchTextAndRow`: list `[1 'Buy milk' open, 2 'Call mom' open, 3 'Buy bread' open]`, POST complete `200 {"id":1,"title":"Buy milk","done":true}`; `searchText = "buy"`; `await complete(1)` → `searchText == "buy"`, `listContent == .todos([Buy milk done, Buy bread open])`.
- [ ] **Step 2: Run** unit tests → compile failure (`searchText` missing).
- [ ] **Step 3: Implement** the two members. Do not change `add()` or `complete()` beyond what the tests need (they need nothing).
- [ ] **Step 4: Run** unit tests → `** TEST SUCCEEDED **`.
- [ ] **Step 5: Commit** `S2: model holds the in-memory search text (AC47, AC53, AC56-AC58)`.

### Task 3: Search field, no-match text and on-screen match UI tests

**Files:**
- Modify: `TodoApp/Copy.swift`, `TodoApp/TodoListView.swift`, `TodoAppTests/ScopeTests.swift`, `TodoAppUITests/UITestSupport.swift`
- Create: `TodoAppUITests/SearchUITests.swift`

**Interfaces:**
- Consumes: `model.searchText`, `model.listContent`, `TodoListContent` (Tasks 1–2).
- Produces: `Copy.searchPlaceholder = "Search tasks"`, `Copy.noMatch = "No tasks match your search."`; UI ids `search-field`, `no-match`; UI-test helpers `func clearText(_ field: XCUIElement)` (taps the field and deletes its current value with `XCUIKeyboardKey.delete`) and `func dismissKeyboard(_ app: XCUIApplication)` (types "\n" into the focused field, or another reliable way) in `UITestSupport.swift`.

- [ ] **Step 1: Write the failing tests**
  - In `ScopeTests`: `testAC41AppSourcesUseNoSearchableOrToolbar`: no `TodoApp/*.swift` contains `.searchable` or `.toolbar`; and `Copy.searchPlaceholder == "Search tasks"`, `Copy.noMatch == "No tasks match your search."`.
  - In `SearchUITests` (`@MainActor final class SearchUITests: XCTestCase`, fixtures as JSON strings like `ScopeUITests`; each test uses `startServer()` or `StubServer.closedPortURL()` and ends with `keepScreenshot(app, named: "AC<n> …")`):
    - `testAC41SearchFieldSitsBetweenAddRowAndListAndAddsNoButton`: stub `[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]`; `search-field` exists, `value as? String == "Search tasks"`, `frame.minY` > `new-task-field`'s `frame.maxY`… (below) and `frame.maxY` ≤ `todo-list`'s `frame.minY` (above); `app.buttons.count == 1`.
    - `testAC42MilkAndUppercaseMilkShowOnlyBuyMilk`: 'Buy milk'(1), 'Call mom'(2) open; type 'milk' → `todo-title-1` exists, `todo-title-2` gone; clear, type 'MILK' → same.
    - `testAC43OuterSpacesTrimmedInnerSpacesKept`: '  milk  ' → only row 1; clear, 'buy  milk' → `no-match` exists.
    - `testAC45DoneTaskIsSearchedAndKeepsDoneLook`: 1 'Buy milk' done, 2 'Call mom' open; 'milk' → only row 1, `todo-icon-1` value `checkmark.circle.fill`.
    - `testAC48NoMatchReplacesList`: 'xyz' → `staticText(app, "No tasks match your search.")` exists, `element(app, "no-match")` exists, `todo-list` does not exist.
    - `testAC49ClearingTheFieldShowsFullList`: 'milk' → only row 1; `clearText` → rows 1 and 2 exist.
    - `testAC50WhitespaceOnlyQueryShowsFullList`: '   ' → rows 1 and 2, no `no-match`.
    - `testAC51EmptyStateWinsOverNoMatch`: stub `[]`; 'milk' → 'Nothing to do. Add your first task.' exists, `no-match` absent.
    - `testAC58NoSearchFieldWhenServerDown`: `API_BASE_URL = StubServer.closedPortURL()` → 'Can't reach the server' shows, `search-field` does not exist. Also with `startServer()` and GET `/todos` stubbed with `delay: 3`: while `loading` exists, `search-field` does not exist.
    - `testAC59NoOutOfScopeSearchControls`: query 'milk', dismiss the keyboard, then `app.buttons.count == 1` and only `add-button` is a button.
- [ ] **Step 2: Run** `-only-testing:TodoAppTests` → `testAC41…` fails on the missing `Copy` members (compile error). Run `-only-testing:TodoAppUITests/SearchUITests` → fails (no `search-field`).
- [ ] **Step 3: Implement**
  - `Copy`: the two strings.
  - `TodoListView` `.loaded` case: after the `add-error` block, `TextField(Copy.searchPlaceholder, text: $model.searchText)` with `.textFieldStyle(.roundedBorder)`, `.autocorrectionDisabled()`, `.textInputAutocapitalization(.never)`, `.accessibilityIdentifier("search-field")`, `.padding(.horizontal)`. No `onSubmit`. Then switch on `model.listContent`: `.empty` → the existing empty-state `Text` (unchanged id `empty-state`); `.noMatch` → `Text(Copy.noMatch)` with id `no-match` and `.frame(maxHeight: .infinity)`; `.todos(let shown)` → the existing `List` over `shown` (rows unchanged, id `todo-list`). `nil` cannot happen inside `.loaded`; render nothing (`EmptyView`). Keep `.loading` and `.serverDown` unchanged.
  - `ScopeTests`: add the test above (do not edit `testAC37…`).
- [ ] **Step 4: Run** unit tests and `-only-testing:TodoAppUITests/SearchUITests` and `-only-testing:TodoAppUITests/ScopeUITests` → `** TEST SUCCEEDED **`.
- [ ] **Step 5: Commit** `S2: search field and no-match text (AC41-AC45, AC48-AC51, AC58, AC59)`.

### Task 4: Flow UI tests, conventions and README

**Files:**
- Create: `TodoAppUITests/SearchFlowUITests.swift`
- Modify: `TodoAppTests/TestConventionTests.swift`, `README.md`

**Interfaces:**
- Consumes: ids and helpers from Task 3 (`search-field`, `no-match`, `clearText`, `dismissKeyboard`); `StubServer.recordedRequests`, `requestCount`.

- [ ] **Step 1: Write the tests** (each UI test uses `startServer()` and ends with `keepScreenshot`)
  - `testAC47FilteredRowsKeepAPIOrderAndCompleteWorks`: stub 1 'Buy milk', 2 'Call mom', 3 'Buy bread' (all open); POST `/todos/1/complete` → `200 {"id":1,"title":"Buy milk","done":true}`; query 'buy' → `todo-title-1.frame.minY < todo-title-3.frame.minY`, `todo-title-2` absent; tap `todo-title-1` → `server.requestCount("POST", "/todos/1/complete") == 1`; `todo-icon-1` value becomes `checkmark.circle.fill`; row 1 still above row 3.
  - `testAC53QueryIsNotKeptAcrossRelaunch`: two todos; type 'milk' (only row 1); `app.terminate()`, `app.launch()` (same `launchEnvironment`) → `search-field` value is the placeholder 'Search tasks', rows 1 and 2 show.
  - `testAC56AddDuringSearchKeepsQueryAndHidesNonMatch`: rows 1 'Buy milk', 2 'Call mom'; POST `/todos` → `201 {"id":3,"title":"Call dad","done":false}`; query 'milk'; type 'Call dad' in `new-task-field`, tap `add-button` → `requestCount("POST", "/todos") == 1`, `search-field` value 'milk', only `todo-title-1` shows (`todo-title-3` absent); `clearText(search-field)` → rows 1, 2, 3.
  - `testAC57SearchingSendsNoRequest`: type 'milk', clear, type 'xyz', clear → `server.recordedRequests.count == 1` and it is `GET /todos`.
  - In `TestConventionTests`: `testAC60EveryIOSSearchACHasANamedTest`: for n in [41, 42, 43, 44, 45, 47, 48, 49, 50, 51, 53, 56, 57, 58, 59, 61], some test file other than `TestConventionTests.swift` declares `testAC<n>` (reuse `declaresTest(forAC:in:)`). Existing tests unchanged.
  - `README.md`: intro mentions the search field; the UI-test section says the run covers AC22–AC33, AC37 and the search ACs (AC41–AC59 on iOS) and keeps a screenshot per UI test. Keep the strings `testAC36…` checks.
- [ ] **Step 2: Run** `-only-testing:TodoAppUITests/SearchFlowUITests` and unit tests → `** TEST SUCCEEDED **` (behaviour is already built; these pin it — a red run here is a bug to fix in the app code from Tasks 2–3).
- [ ] **Step 3: Run** the full suite (unit + all UI tests) → `** TEST SUCCEEDED **`.
- [ ] **Step 4: Commit** `S2: search flow UI tests, conventions and README (AC47, AC53, AC56, AC57, AC60)`.
