# S7: Complete a task, ignore repeat taps and handle server failures — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Tapping an open row completes it through `POST /todos/{id}/complete`; repeat taps during a request are ignored; any failure on Add or Complete shows "Can't reach the server"; tests pin AC29, AC30, AC31, AC33, AC34, AC36, AC37.

**Architecture:** `APIClient` gains `completeTodoRequest(id:)`/`completeTodo(id:)` mapping everything but a matching `200` to `APIError.serverUnreachable`. `TodoListModel` gains `complete(_:)` plus in-flight guards (`isAdding`, `completingIDs`). `TodoListView` makes each row tappable (no new controls). UI tests drive the in-process `StubServer`; repo-scan unit tests pin AC34, AC36 and AC37's app half.

**Tech Stack:** Swift 6, SwiftUI, Observation, XCTest/XCUITest, XcodeGen. iOS 27.2.

**Spec:** `specs/8-todo-api-and-ios-app/spec.md` (slice S7 of `specs/8-todo-api-and-ios-app/plan.md`)

## Global Constraints

- R20: Tapping an open row calls `POST /todos/{id}/complete`. The row changes to the done look only after `200`, not optimistically, and keeps its place. Tapping a done row does nothing.
- R21: While an Add or Complete request is in flight, the Add button and that row ignore further taps.
- R22: "Can't reach the server" replaces the list when the launch fetch, Add or Complete fails: transport errors (`URLError`: connection refused, timeout, no network) and any other unexpected response (5xx, JSON that can't be decoded, `404` on Complete). It stays until the next launch; no retry control.
- R18: the Add button is always enabled (so in-flight taps are ignored by the model, not by `.disabled`).
- After `200` on Complete, the app updates the row from the response body; it does not refetch the list.
- When "Can't reach the server" shows, it replaces the whole screen content (list, text field and Add button).
- R23: iOS test names carry the AC ID (`testAC29…`); UI tests use the in-process `StubServer` with its URL in `API_BASE_URL`; each UI-test AC ends with `keepScreenshot(app, named:)` (lifetime `.keepAlways`).
- R25 / AC37: no delete, edit, sort, due-date, reminder, account or share control; swiping a row reveals nothing.
- Copy is exact: `Copy.serverDown == "Can't reach the server"`.
- Swift 6 language mode; no API newer than the iOS 27.2 SDK; no new dependencies.

## Review Focus

1. Add fails while a Complete is in flight (or vice versa): the later success must not bring the list back over "Can't reach the server". → Task 2 test `testAC33LateSuccessDoesNotHideServerDown`.
2. Completing row B while row A's request is in flight: R21 blocks only "that row". → Task 2 test `testAC31OtherRowCanCompleteWhileOneIsInFlight`.
3. In-flight flags reset after a `400` or a failure, so the next tap works. → Task 2 test `testAC31AddWorksAgainAfterRejectedAdd`.
4. A `200` on Complete whose body is a different task id (unexpected response). → Task 1 case in `testAC33CompleteTodoMapsFailuresToServerUnreachable`.
5. A row tap before the list loads or after server-down sends nothing. → Task 2 test `testAC30CompleteWhenNotLoadedSendsNothing`.

## Verification commands (sandbox: no simulator)

- Typecheck all three targets against the iOS 27.2 simulator SDK: `TMPDIR=/tmp/claude-501 /tmp/claude-501/typecheck.sh "$PWD"` → prints `app: OK`, `unit: OK`, `ui: OK`.
- Run the unit tests (all but `InfoPlistTests`, SwiftUI files excluded) on the macOS host: `TMPDIR=/tmp/claude-501 /tmp/claude-501/macunit.sh "$PWD" [TodoAppTests.<Class>[/<test>]]` → ends `Executed N tests, with 0 failures`.
- UI tests cannot run here; they must typecheck. CI runs unit tests only.

---

### Task 1: API client — Complete endpoint and failure mapping

**Files:**
- Modify: `TodoApp/APIClient.swift`
- Test: `TodoAppTests/APIClientTests.swift`

**Interfaces:**
- Produces: `func completeTodoRequest(id: Int) -> URLRequest` and `func completeTodo(id: Int) async throws -> Todo` on `APIClient`. Throws only `APIError.serverUnreachable`.

- [ ] **Step 1: Write the failing tests** (in `APIClientTests`)
  - `testAC29CompleteRequestIsPOSTTodosIdComplete`: `completeTodoRequest(id: 1)` → method `POST`, URL `http://127.0.0.1:5555/todos/1/complete`, `Accept: application/json`, `httpBody == nil`.
  - `testAC29CompleteTodoDecodes200Task`: stub `200 {"id":1,"title":"Buy milk","done":true}` → returns `Todo(id: 1, title: "Buy milk", done: true)`; one request, method `POST`, path `/todos/1/complete`.
  - `testAC33CompleteTodoMapsFailuresToServerUnreachable`: each of `URLError(.cannotConnectToHost)`, `URLError(.timedOut)`, `500 {}`, `200 not json`, `404 {"error":"not found"}`, `400 {"error":"x"}`, and `200 {"id":2,"title":"B","done":true}` for `id: 1` (id mismatch) throws `APIError.serverUnreachable`.
  - `testAC33CreateTodoMapsFailuresToServerUnreachable`: `createTodo(title: "x")` with `URLError(.cannotConnectToHost)`, `URLError(.timedOut)`, `500 {}`, `201 not json`, `404 {"error":"not found"}` each throws `APIError.serverUnreachable`. (Existing code already passes this; it pins AC33 for Add.)
- [ ] **Step 2: Run** `macunit.sh "$PWD" TodoAppTests.APIClientTests` → fails to compile (`completeTodo` missing).
- [ ] **Step 3: Implement** both methods. URL: `baseURL.appending(path: "todos/\(id)/complete")`. Same shape as `createTodo`: transport/non-HTTP errors → `.serverUnreachable`; only status `200` with a decodable `Todo` whose `id == id` returns it; everything else → `.serverUnreachable`. Do not duplicate the transport do/catch block verbatim: extract one private helper (e.g. `send(_:) async throws -> (Data, Int)`) used by `createTodo` and `completeTodo`.
- [ ] **Step 4: Run** `macunit.sh "$PWD"` → all pass; `typecheck.sh "$PWD"` → three OK.
- [ ] **Step 5: Commit** `S7: API client completes a task (AC29, AC33)`.

### Task 2: Model — complete, repeat-tap guards, failure state

**Files:**
- Modify: `TodoApp/TodoListModel.swift`, `TodoAppTests/GatedTransport.swift`
- Test: `TodoAppTests/TodoListModelTests.swift`

**Interfaces:**
- Consumes: `APIClient.completeTodo(id:)` (Task 1).
- Produces on `TodoListModel`: `func complete(_ id: Int) async`; `private(set) var isAdding: Bool`; `private(set) var completingIDs: Set<Int>`. Task 3's view calls `Task { await model.complete(todo.id) }`.
- `GatedTransport` change: holds **every** POST (any path) in a list of pending continuations; `release(path: String, status: Int, body: String)` resumes the oldest pending request whose `url.path == path`; keep `release(status:body:)` working for existing tests (resumes the oldest pending). `onPostArrived` fires once per held POST.

Behaviour:
- `add()`: after the existing loaded/empty-title guards, `guard !isAdding else { return }`; set `isAdding = true`, reset it on every exit (`defer`).
- `complete(id)`: `guard case .loaded(let todos) = state`, the id exists, it is not `done` (AC30), and `!completingIDs.contains(id)` (AC31) — otherwise return without a request. Insert id, `defer` remove. On success: if state is still `.loaded`, replace the element with that id in place with the returned `Todo` (keeps its index; no refetch). On any error: `state = .serverDown`.
- Once `state == .serverDown`, a late success from either request must not change it (both paths already re-check `.loaded`; keep it so).

- [ ] **Step 1: Write the failing tests** (in `TodoListModelTests`; fixture list `[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]` unless stated)
  - `testAC29CompleteMarksRowDoneInPlace`: complete(1) with `200 {"id":1,"title":"Buy milk","done":true}` → state `.loaded([Buy milk done:true, Call mom done:true])`; exactly one POST, path `/todos/1/complete`; no extra GET.
  - `testAC29CompleteIsNotOptimistic`: with `GatedTransport`, while held → state unchanged and `completingIDs == [1]`; after `release(path: "/todos/1/complete", status: 200, …)` → row 1 done, `completingIDs` empty.
  - `testAC30CompletingDoneRowSendsNothing`: complete(2) → zero POSTs, state unchanged.
  - `testAC30CompleteWhenNotLoadedSendsNothing`: before `loadOnLaunch` and after a failed launch, complete(1) → no POST; unknown id 99 on a loaded list → no POST.
  - `testAC31RepeatCompleteWhileInFlightSendsOnce`: gated; call complete(1) three times while held → one POST; release → done.
  - `testAC31RepeatAddWhileInFlightSendsOnce`: list `[{"id":1,"title":"Call mom","done":false}]`, draft "Buy milk", gated; call add() three times while held → one POST; release `201 {"id":2,"title":"Buy milk","done":false}` → exactly two rows; `isAdding == false`.
  - `testAC31OtherRowCanCompleteWhileOneIsInFlight`: list with ids 1 and 3 open; hold complete(1), call complete(3) → two POSTs (`/todos/1/complete`, `/todos/3/complete`).
  - `testAC31AddWorksAgainAfterRejectedAdd`: first POST → `400`, second → `201` → two POSTs total, `isAdding == false` after each.
  - `testAC33AddFailureIsServerDown`: each of `URLError(.cannotConnectToHost)`, `URLError(.timedOut)`, `500`, `201 not json` on POST → `.serverDown`.
  - `testAC33CompleteFailureIsServerDown`: each of `URLError(.cannotConnectToHost)`, `URLError(.timedOut)`, `500`, `200 not json`, `404 {"error":"not found"}` on complete → `.serverDown`.
  - `testAC33LateSuccessDoesNotHideServerDown`: gated; hold complete(1) and an add; release the add with `500` → `.serverDown`; release complete with `200` → still `.serverDown`.
- [ ] **Step 2: Run** `macunit.sh "$PWD" TodoAppTests.TodoListModelTests` → compile failure (`complete` missing).
- [ ] **Step 3: Implement** per Behaviour above; extend `GatedTransport`.
- [ ] **Step 4: Run** `macunit.sh "$PWD"` → all pass (existing AC27 test still passes); `typecheck.sh "$PWD"` → three OK.
- [ ] **Step 5: Commit** `S7: model completes tasks and ignores repeat taps (AC29-AC31, AC33)`.

### Task 3: Row tap in the view, shared UI-test helpers, AC29–AC31 UI tests

**Files:**
- Modify: `TodoApp/TodoListView.swift`, `TodoAppUITests/UITestSupport.swift`, `TodoAppUITests/LaunchListUITests.swift`, `TodoAppUITests/AddTaskUITests.swift`
- Create: `TodoAppUITests/CompleteTaskUITests.swift`

**Interfaces:**
- Consumes: `model.complete(_:)` (Task 2).
- Produces (in `UITestSupport.swift`, `extension XCTestCase`, `@MainActor`): `startServer() throws -> (StubServer, URL)`, `element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement`, `staticText(_ app: XCUIApplication, _ label: String) -> XCUIElement`, `pause(seconds: TimeInterval)`, `todoTitleRows(_ app: XCUIApplication) -> XCUIElementQuery` (identifier `BEGINSWITH 'todo-title-'`). Move the private copies out of `LaunchListUITests` and `AddTaskUITests` (same bodies) and use the shared ones there. `postBodies` stays private to `AddTaskUITests`.

View: the row (`TodoRow`'s `HStack`) gets `.contentShape(Rectangle())` and `.onTapGesture { Task { await model.complete(todo.id) } }` (pass the action in; `TodoRow` stays a value view). No `Button`, `.swipeActions`, `.onDelete`, `.contextMenu` or toolbar. Keep existing identifiers (`todo-title-<id>`, `todo-icon-<id>`). The Add button stays enabled.

- [ ] **Step 1: Write the UI tests** (`CompleteTaskUITests`, `@MainActor final class … : XCTestCase`; list stub `[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]`)
  - `testAC29TappingOpenRowCompletesItInPlace`: stub `POST /todos/1/complete` → `200 {"id":1,"title":"Buy milk","done":true}`. Tap `todo-title-1`. Wait (≤10 s, predicate on `value == "checkmark.circle.fill"`) for `todo-icon-1`; assert `todo-title-1` still above `todo-title-2`, `requestCount("POST","/todos/1/complete") == 1`, `requestCount("GET","/todos") == 1`. Screenshot `"AC29 task completed"`.
  - `testAC30TappingDoneRowDoesNothing`: tap `todo-title-2`, `pause(seconds: 1)`; no request whose method is `POST`; `todo-icon-2` value still `checkmark.circle.fill`. Screenshot `"AC30 done row unchanged"`.
  - `testAC31RepeatTapsOnRowSendOneComplete`: complete stub `delay: 5`. Tap `todo-title-1` three times (before the response); wait for the done icon; `requestCount("POST","/todos/1/complete") == 1`. Screenshot `"AC31 one complete"`.
  - In `AddTaskUITests`: `testAC31RepeatAddTapsSendOnePost`: list `[{"id":1,"title":"Call mom","done":false}]`, `POST /todos` → `201 {"id":2,"title":"Buy milk","done":false}` with `delay: 5`. Type "Buy milk", tap `add-button` three times, wait for `todo-title-2`; `requestCount("POST","/todos") == 1`, `todoTitleRows(app).count == 2`. Screenshot `"AC31 one add"`.
  - (Spec examples use 2 s; 5 s leaves room for three XCUITest taps, like the existing 4 s precedent.)
- [ ] **Step 2: Implement** the row tap and the helper move.
- [ ] **Step 3: Run** `typecheck.sh "$PWD"` → three OK; `macunit.sh "$PWD"` → all pass. (UI tests run on the Mac during QA.)
- [ ] **Step 4: Commit** `S7: tap a row to complete it; UI tests for AC29-AC31`.

### Task 4: Server-failure and scope UI tests (AC33, AC37)

**Files:**
- Create: `TodoAppUITests/ServerFailureUITests.swift`, `TodoAppUITests/ScopeUITests.swift`, `TodoAppTests/ScopeTests.swift`

**Interfaces:** Consumes the Task 3 helpers.

- [ ] **Step 1: Write the tests**
  - `ServerFailureUITests.testAC33AddServerErrorReplacesListWithServerDown`: list `[{"id":1,"title":"Call mom","done":false}]`, `POST /todos` → `500 {}`. Type "Buy milk", tap Add. `staticText(app, "Can't reach the server")` appears (≤10 s); `todo-list`, `new-task-field`, `add-button` do not exist (use `waitForNonExistence(timeout: 5)`); no button whose label contains (case-insensitive) `retry` or `try again`. Do not assert `app.buttons.count == 0` here: the keyboard from typing may still be animating away and its keys count as buttons. Screenshot `"AC33 add failed"`.
  - `ServerFailureUITests.testAC33CompleteNotFoundReplacesListWithServerDown`: list with open id 1; stub nothing for complete (StubServer answers `404 {"error":"not found"}`). Tap `todo-title-1`; same assertions; `requestCount("POST","/todos/1/complete") == 1`. Screenshot `"AC33 complete failed"`.
  - `ScopeUITests.testAC37NoOutOfScopeControlsAndSwipeRevealsNothing`: list `[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]`. After load: the only button is `add-button` (`app.buttons.count == 1`); no element whose label matches (case-insensitive) any of `Delete`, `Edit`, `Sort`, `Share`, `Due`, `Remind`, `Account`. `swipeLeft()` then `swipeRight()` on `todo-title-1`; `pause(seconds: 1)`; button count still 1, no such labels; no POST was sent. Screenshot `"AC37 swipe reveals nothing"`.
  - `ScopeTests.testAC37AppSourcesDeclareNoOutOfScopeControls` (unit, runs in CI): read every `TodoApp/*.swift` via `RepoRoot.url`; none contains `.swipeActions`, `.onDelete`, `.onMove`, `EditButton`, `ShareLink`, `.contextMenu`, `.toolbar`, `.refreshable`, `DatePicker`.
  - `ScopeTests.testAC37ClientOffersOnlyListCreateComplete` (unit): the HTTP methods/paths built by `APIClient` are exactly `GET /todos`, `POST /todos`, `POST /todos/1/complete` (build the three requests, compare `httpMethod` + `url.path`); and `TodoApp/APIClient.swift` contains neither `"DELETE"` nor `"PATCH"`.
- [ ] **Step 2: Run** `typecheck.sh "$PWD"` → three OK; `macunit.sh "$PWD" TodoAppTests.ScopeTests` → pass.
- [ ] **Step 3: Commit** `S7: UI tests for server failures (AC33) and scope (AC37)`.

### Task 5: Test-convention and README checks (AC34, AC36)

**Files:**
- Create: `TodoAppTests/TestConventionTests.swift`
- Modify: `README.md`

- [ ] **Step 1: Write the tests** (unit, read files via `RepoRoot.url`)
  - `testAC34EveryACFrom21To33HasANamedTest`: across `TodoAppTests/*.swift` and `TodoAppUITests/*.swift`, for each n in 21…33 some line matches `func testAC<n>` followed by a non-digit (so `testAC2…` never counts for AC21).
  - `testAC34EveryUITestUsesStubAndKeepsScreenshot`: for every `TodoAppUITests/*UITests.swift`, split on `func test`; each test body contains `keepScreenshot(` and either `startServer()` or `StubServer.closedPortURL()`; its name starts with `testAC`.
  - `testAC34ScreenshotsAreKeptAndStubURLIsPassedInAPIBaseURL`: `TodoAppUITests/UITestSupport.swift` contains `lifetime = .keepAlways` and `launchEnvironment["API_BASE_URL"]`.
  - `testAC36ReadmeDocumentsUITestCommand`: `README.md` contains `xcodebuild test`, `-scheme TodoApp`, `-only-testing:TodoAppUITests`, `name=iPhone 17`.
- [ ] **Step 2: Update `README.md`**: the intro now describes the finished app (list, Add, tap a row to complete it, repeat taps ignored, "Can't reach the server" on any failure); under "UI tests (on a Mac)" state the command must end with `** TEST SUCCEEDED **` (AC36) and that it covers AC22–AC33 and AC37. Keep the command unchanged.
- [ ] **Step 3: Run** `macunit.sh "$PWD"` → all pass; `typecheck.sh "$PWD"` → three OK.
- [ ] **Step 4: Commit** `S7: pin test conventions (AC34) and the README UI-test command (AC36)`.
