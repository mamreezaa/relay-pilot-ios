# Spec: To-do search (#10)

## Intent
As the to-do list grows, finding one task means scrolling through all of them. This delivery adds a search field to the React web app (`relay-pilot`) and to the SwiftUI iPhone app (`relay-pilot-ios`). Typing part of a title shows only the matching tasks. Both apps follow the same matching rules, and the filtering runs on the device only: there is no backend change. The goal is that a person can find any task in under 5 seconds. The work is done when the QA report shows every AC passing, with Playwright results for the web and an iOS simulator screenshot for each iOS UI test, and the QA owner approves it. (source: `prd.md` Problem, Goal, Success measure)

## Requirements
- **R1:** Code changes go only in `relay-pilot` (web) and `relay-pilot-ios`. `relay-pilot-backend` gets no change and no PR, and the two PRs have no merge order between them. There is no backend search (`GET /todos?q=`). (source: `prd.md` Delivery notes and Out of scope; decision from PRD)
- **R2:** Web search field: a separate `<input type="search">` with placeholder and `aria-label` 'Search tasks'. It sits after the 'Add a task' form, outside it, and directly above the list, so typing in it never adds a task. After an Add, focus still returns to the add input. (source: `prd.md` Requirement 1; decision, `relay-pilot/src/App.tsx`)
- **R3:** iOS search field: a plain single-line SwiftUI `TextField` with placeholder 'Search tasks' (new `Copy.searchPlaceholder`, accessibility id `search-field`), placed below the New task/Add row and above the list. It does not use `.searchable` or `.toolbar` and has no clear button. (source: `prd.md` Requirement 1; decision, `relay-pilot-ios/TodoAppUITests/ScopeUITests.swift`, `relay-pilot-ios/TodoAppTests/ScopeTests.swift`)
- **R4:** Match rule, the same on both apps. Trim leading and trailing whitespace from the query (JS `String.trim`; Swift `.whitespacesAndNewlines`). Then do a case-insensitive substring match on the stored title, exactly as stored, including any internal line break (JS `toLowerCase` on both sides; Swift `range(of:options:.caseInsensitive)`). The match is not diacritic-insensitive and does not use `localizedStandardContains`. Spaces inside the query are kept. The list updates as the person types. (source: `prd.md` Requirement 2; decisions from PRD and `relay-pilot-backend/specs/8-todo-api-and-ios-app/spec.md`)
- **R5:** Open and done tasks are both searched. Matching tasks keep their usual order (web: the output of `sortTasks`; iOS: API order), their usual look (done tasks struck through) and their usual controls (web: tick, untick and delete; iOS: tap-to-complete). (source: `prd.md` Requirements 2–3; decision, `relay-pilot/src/tasks.ts`)
- **R6:** When at least one task exists and none matches, the app shows exactly 'No tasks match your search.' in place of the list. On iOS this is a new `Copy.noMatch` with accessibility id `no-match`. (source: `prd.md` Requirement 4; decision, `relay-pilot-ios/TodoApp/Copy.swift`)
- **R7:** An empty or whitespace-only query shows the full list. Emptying the field shows the full list again. (source: `prd.md` Requirement 5; decision from PRD)
- **R8:** With zero tasks, the app shows 'Nothing to do. Add your first task.' whatever the query is, and never the no-match text. (source: `prd.md` Requirement 6; decision from PRD)
- **R9:** The query is in-memory UI state only. It is not written to localStorage (`todo-list.v1`) or anywhere else, so the field is empty and the full list shows after the app is reopened. (source: `prd.md` Requirement 7; decision, `relay-pilot/src/storage.ts`)
- **R10:** On both apps, a successful Add while a search is active leaves the query unchanged. A new task that doesn't match stays hidden until the search is cleared. If no task matches after the Add, 'No tasks match your search.' shows. (source: `prd.md` Requirement 8 and 'Both apps (same rules)'; decisions)
- **R11:** Filtering is client-side only. Web filters the tasks in React state. iOS filters the todos already in `TodoListModel`'s `.loaded` state, makes no new `APIClient` call and sends no request while searching. (source: `prd.md` Requirement 9; decision from PRD)
- **R12:** iOS shows the search field only in the `.loaded` state. The `.loading` and `.serverDown` ('Can't reach the server') screens have no search field. (source: `prd.md` Requirement 10; decision, `relay-pilot-ios/TodoApp/TodoListView.swift`)
- **R13:** Out of scope: fuzzy or typo-tolerant matching, accent-insensitive matching, highlighting the matched text, filters by done or open, sorting, and saved or recent searches. (source: `prd.md` Out of scope)
- **R14:** Tests and proof. Search ACs are numbered from AC38 so that no number is used twice in either repo. Web test titles start with `AC<n>:`. The web proof is Vitest for the filter logic and App states, plus Playwright e2e for the 5 web PRD examples on all 6 existing projects (Chromium, Firefox and WebKit at 1280x800 and 375x667). On iOS, test names start with `testAC<n>`. The query lives in `TodoListModel` as a var (e.g. `searchText`), and the filter is a pure function unit-tested in `TodoAppTests`, which CI runs. The on-screen ACs get UI tests that use the in-process stub server and end with `keepScreenshot` (`lifetime = .keepAlways`). These UI tests run on the Mac during QA. (source: `prd.md` Delivery notes; answer on AC numbering; decisions, `relay-pilot/tests/repo.test.ts`, `relay-pilot-ios/TodoAppTests/TestConventionTests.swift`)

## Acceptance criteria
- **AC38 (R1):** This issue changes only `relay-pilot` and `relay-pilot-ios`.
  - Example: Issue #10 has one PR in `relay-pilot` and one in `relay-pilot-ios`. No commit or PR for #10 touches `relay-pilot-backend`, and the backend still has no `q` handling on `GET /todos`.
- **AC39 (R2):** The web search field has the right attributes and position.
  - Example: With 'Buy milk' saved, the page has one `input[type=search]` with `placeholder="Search tasks"` and `aria-label="Search tasks"`. It is not inside the `<form>`, and in DOM order it comes after the 'Add a task' input and before `ul[aria-label="Tasks"]`.
- **AC40 (R2):** On the web, typing in the search field never adds a task, and focus after Add returns to the add input.
  - Example: With 'Buy milk' and 'Call mom', typing 'milk' in the search field and pressing Enter leaves the stored task count at 2. Typing 'Call dad' in 'Add a task' and pressing Enter then leaves focus on the 'Add a task' input.
- **AC41 (R3):** The iOS search field is a plain TextField between the Add row and the list, and adds no button.
  - Example: The stub returns `[{"id":1,"title":"Buy milk","done":false},{"id":2,"title":"Call mom","done":true}]`. `search-field` shows the placeholder 'Search tasks', sits below `new-task-field` and above `todo-list`, and `app.buttons.count == 1`. `ScopeTests` and `testAC37…` still pass, and no file in `TodoApp/` contains `.searchable` or `.toolbar`.
- **AC42 (R4):** On both apps, the match is a case-insensitive substring match.
  - Example: With 'Buy milk' and 'Call mom', typing 'milk' shows only 'Buy milk', and typing 'MILK' also shows only 'Buy milk'.
- **AC43 (R4):** Leading and trailing spaces are trimmed, and inner spaces are kept.
  - Example: With 'Buy milk' and 'Call mom', '  milk  ' shows only 'Buy milk'. 'buy  milk' (two spaces) shows 'No tasks match your search.'
- **AC44 (R4):** The match is not accent-insensitive and runs on the stored title as-is (unit test of the filter on both apps).
  - Example: Filtering ['Café'] with 'cafe' returns []. Filtering a title with a line break between 'Buy' and 'milk' returns [] for 'buy milk' (a space) and returns that task for 'milk'.
- **AC45 (R5):** Done tasks are searched and keep their done look.
  - Example: With 'Buy milk' done and 'Call mom' open, typing 'milk' shows only 'Buy milk', still struck through (web: `li.task.done`; iOS: `checkmark.circle.fill` and a struck-through title).
- **AC46 (R5):** On the web, filtered tasks keep the `sortTasks` order, and tick, untick and delete work during a search.
  - Example: Open 'Buy milk' (added first), 'Buy bread' (added second) and 'Call mom'. Query 'buy' shows 'Buy bread' then 'Buy milk'. Ticking 'Buy bread' shows 'Buy milk' then 'Buy bread' (struck through). Unticking 'Buy bread' puts it first again. Deleting 'Buy milk' leaves only 'Buy bread', and the query stays 'buy'.
- **AC47 (R5):** On iOS, filtered tasks keep API order, and tap-to-complete works during a search.
  - Example: The stub returns 1 'Buy milk' (open), 2 'Call mom' (open) and 3 'Buy bread' (open). Query 'buy' shows `todo-title-1` above `todo-title-3`, and `todo-title-2` is absent. Tapping 'Buy milk' makes the stub receive `POST /todos/1/complete`. After `200 {"id":1,"title":"Buy milk","done":true}`, row 1 shows `checkmark.circle.fill` and is still above row 3.
- **AC48 (R6):** No match shows the no-match text instead of the list.
  - Example: With 'Buy milk' and 'Call mom', typing 'xyz' shows 'No tasks match your search.' The web page has no `ul[aria-label="Tasks"]`. On iOS, `no-match` exists and `todo-list` does not.
- **AC49 (R7):** Clearing the field shows the full list.
  - Example: After 'milk' shows only 'Buy milk', emptying the search field shows 'Buy milk' and 'Call mom' again.
- **AC50 (R7):** A whitespace-only query shows the full list.
  - Example: With 'Buy milk' and 'Call mom', typing '   ' (3 spaces) shows both tasks and no no-match text.
- **AC51 (R8):** With zero tasks, the empty state wins over the no-match text.
  - Example: With no tasks (web: empty `todo-list.v1`; iOS: the stub returns `[]`), typing 'milk' shows 'Nothing to do. Add your first task.' and not 'No tasks match your search.'
- **AC52 (R9):** On the web, the query is not saved.
  - Example: With 'Buy milk' and 'Call mom', typing 'milk' and reloading the page shows an empty search field and both tasks. localStorage holds only `todo-list.v1`, and its value does not contain 'milk' beyond the task title.
- **AC53 (R9):** On iOS, the query is not saved.
  - Example: Type 'milk', then terminate and relaunch the app against the same stub. `search-field` is empty, and rows 1 and 2 both show.
- **AC54 (R10):** On the web, Add during a search keeps the query and hides a new task that doesn't match.
  - Example: With 'Buy milk' and 'Call mom' and query 'milk', adding 'Call dad' leaves the search field at 'milk' and shows only 'Buy milk'. Clearing the search then shows all 3 tasks.
- **AC55 (R10):** On the web, if no task matches after an Add, the no-match text shows.
  - Example: With no tasks and query 'milk', adding 'Call dad' shows 'No tasks match your search.', and the search field still holds 'milk'.
- **AC56 (R10):** On iOS, Add during a search keeps the query and hides a new task that doesn't match.
  - Example: With rows 1 'Buy milk' and 2 'Call mom', query 'milk', the stub answers `POST /todos` with `201 {"id":3,"title":"Call dad","done":false}`. After tapping Add with 'Call dad', `search-field` still holds 'milk' and only `todo-title-1` shows. Clearing the search shows rows 1, 2 and 3.
- **AC57 (R11):** iOS sends no request while searching.
  - Example: After launch, typing 'milk', then 'xyz', then clearing the field leaves `server.recordedRequests` with exactly one request, the launch `GET /todos`.
- **AC58 (R12):** iOS shows no search field while loading or when the server is down.
  - Example: With `API_BASE_URL` set to `StubServer.closedPortURL()`, the screen shows 'Can't reach the server', and `search-field` does not exist.
- **AC59 (R13):** No out-of-scope search features exist.
  - Example: With query 'milk', the web 'Buy milk' row contains no `<mark>` element, and the page has no done/open filter, sort control or recent-search list. On iOS, `app.buttons.count == 1`.
- **AC60 (R14):** The test suites follow the conventions and pass.
  - Example: `npx playwright test` passes the 5 web PRD-example tests on all 6 projects, with titles starting with an AC ID from AC38 up (e.g. 'AC42: milk shows only Buy milk'). Every new iOS test is named `testAC<n>…` with n ≥ 38, and each new UI test calls `startServer()` or `StubServer.closedPortURL()` and `keepScreenshot(`. The existing `TestConventionTests` and `repo.test.ts` still pass.
- **AC61 (R14):** The iOS filter is a pure function that CI unit-tests.
  - Example: The `relay-pilot-ios` `ci/test.sh` log shows unit tests such as `testAC42…` and `testAC44…` calling the filter function directly (no UI) and passing, with exit code 0.

## Assumptions
- The earlier blocking question (no read access) is resolved: `prd.md` and all three repos could be read for this spec.
- The search field shows whenever the task list shows, including with zero tasks (web: always; iOS: in `.loaded` even when the list is empty). The PRD doesn't say whether to hide it at zero tasks.
- On iOS, the add-error text (`add-error`) stays directly under the New task/Add row, and the search field comes after it. On the web, the too-long error stays inside the add form, above the search field.
- Pressing Return or Enter in the search field does nothing on either app (no submit action).
- On the web, tick, untick and delete during a search re-apply the filter. If a delete leaves no matching task while other tasks remain, 'No tasks match your search.' shows.
- `type="search"` makes Chromium and WebKit show their native clear (×) control. Using it empties the field and counts as Clear (R7). No custom clear button is added.
- On iOS, if Add or Complete fails during a search, the existing whole-screen 'Can't reach the server' replaces everything, as in #8. The in-memory query is then gone with the next relaunch.
- JS `trim` and Swift `.whitespacesAndNewlines` treat a few rare Unicode whitespace characters differently. This is accepted, as decided.
- The 'under 5 seconds' goal is a goal, not a timed AC (decision, following #8).
- The 5 web PRD examples map to AC42 ('milk' and 'MILK'), AC45, AC48 and AC49. The iOS-only PRD example maps to AC57.
- The existing iOS `TestConventionTests` check (AC21–AC33) is not changed. Extending it to the new ACs is optional for the builder.
- The following are the builder's choice: the name of the filter function and the file it lives in (e.g. `src/search.ts`, `TodoSearch.swift`), the web CSS for the search field, and whether the web filter runs inline or through a helper.
- Repo and process ACs (AC38, AC60, AC61) are checked by QA from the PRs, test names and CI logs. AC44 is a unit test on both apps. The other on-screen ACs get Playwright tests on the web (AC39–AC43, AC45, AC46, AC48–AC52, AC54, AC55, AC59) and iOS UI tests with screenshots (AC41–AC43, AC45, AC47–AC51, AC53, AC56–AC59), as they apply to each app.

## Smoke checklist
- [ ] Web (`npm run dev`): add 'Buy milk' and 'Call mom'. A 'Search tasks' field sits between the add field and the list.
- [ ] Type 'milk': only 'Buy milk' shows. Type 'MILK', then '  milk  ': still only 'Buy milk'.
- [ ] Type 'xyz': 'No tasks match your search.' shows, with no list. Type only spaces, then empty the field: both tasks show.
- [ ] Tick 'Buy milk', then search 'milk': it shows struck through, and untick and Delete work.
- [ ] With the query 'milk', add 'Call dad': the query stays, 'Call dad' is hidden, and focus is back in the add field. Clear the search: 'Call dad' appears.
- [ ] Press Enter in the search field: no task is added.
- [ ] Reload the page: the search field is empty and the full list shows.
- [ ] Delete every task, then type 'milk': 'Nothing to do. Add your first task.' shows.
- [ ] iOS: run the local backend and the app on the iPhone 17 simulator. Add 'Buy milk' and 'Call mom'. The 'Search tasks' field sits below the Add row, and the only button is Add.
- [ ] On iOS, repeat the 'milk', 'MILK', 'xyz', spaces and clear checks, and tap a matching open row: it completes and keeps its place.
- [ ] On iOS, with the query 'milk', add 'Call dad': the query stays and 'Call dad' is hidden until the search is cleared.
- [ ] Relaunch the iOS app: the search field is empty. Stop the backend and relaunch: 'Can't reach the server' shows with no search field.
- [ ] Both PRs pass CI. On the Mac, the README's UI-test command passes, and the `.xcresult` holds a screenshot for each new UI-test AC.
- [ ] `relay-pilot-backend` has no changes from this issue.