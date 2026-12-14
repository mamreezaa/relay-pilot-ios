# Plan: todo-search

- Status: approved
- Spec: `specs/todo-search/spec.md`
- Branch: `feature/todo-search`. Each slice is a PR stacked on it; the branch merges to `main` when the last slice is in.

## Approach

| Option | How | Trade-off |
|---|---|---|
| **A. Each app filters on the device, one slice per app repo** | Each app gets a pure filter function (web e.g. `src/search.ts`; iOS e.g. `TodoSearch.swift`). It trims the query and does a case-insensitive substring match on the stored title. Each app also gets an in-memory query (web `useState`; iOS `TodoListModel.searchText`) and the search field and no-match UI. | The match rule is written twice (JS and Swift). The same AC examples in both test suites keep the two in line. In return: no backend change, no network call while searching, and exactly one PR per repo, as AC38 requires. |
| B. Backend search `GET /todos?q=` | The backend filters and both apps query it. | Ruled out by R1, R11, AC38 and AC57: the backend must not change, and iOS must send no request while searching. The web app has no backend at all (it uses localStorage). |
| C. Several smaller slices per app | For example: field and match rule first, then the empty and no-match states, then Add during a search. | More PRs on the same few files (`App.tsx`, `TodoListView.swift`, `TodoListModel.swift`). Breaks AC38's one PR per repo and adds the fixed cost of each slice, with nothing gained in testability. |

**Choice: A.** It is the only option the spec allows (R1, R11). Each app's change is small and touches the same few files, so each app fits one coherent slice of under ~1500 lines.

**Effect on slices:**
- Two slices, one per app repo: S1 is `mamreezaa/relay-pilot`, S2 is `mamreezaa/relay-pilot-ios`. Each is one PR, which matches AC38.
- `mamreezaa/relay-pilot-backend` gets no slice (R1, AC38), even though it is second in the delivery's repo list.
- S1 and S2 do not depend on each other (R1: no merge order). They are listed in the delivery's repo order.
- Web (`src/App.tsx`): filter the output of `sortTasks(tasks)`. Render in this precedence:
  - zero tasks: 'Nothing to do. Add your first task.' (R8);
  - no match: 'No tasks match your search.' and no `ul` (R6);
  - otherwise: the filtered list.
- Web search field: `input[type=search]`, placed after the `<form>` and outside it, so Enter cannot submit. `handleSubmit` leaves the query alone, and focus still goes back to `inputRef`. The query never reaches `saveTasks` (R9).
- iOS: a `searchText` var on `TodoListModel`, not persisted. The pure filter runs on the `.loaded` todos and keeps API order.
- iOS search field: only in the `.loaded` case, after `add-error`. New `Copy.searchPlaceholder` and `Copy.noMatch`. `add()` and `complete()` leave `searchText` alone. No `.searchable`, no `.toolbar`, no new button.

**Clash recorded (not resolved silently):**
- Some ACs cover both apps, but every slice changes only one repo:
  - AC42, AC43, AC44, AC45, AC48, AC49, AC50, AC51 and AC59 apply to both apps.
  - AC60 has a web part and an iOS part.
  - AC38 covers both repos.
- Every AC must sit in exactly one slice, and every slice changes exactly one repo. So these ACs cannot be split between S1 and S2.
- How this draft handles it: the shared ACs are listed under S1 (first in delivery order) for tracing only.
- S2 must still build and prove the iOS side of each shared AC:
  - unit tests such as `testAC42…` and `testAC44…` that call the filter directly (AC61);
  - UI tests that use the stub server and call `keepScreenshot` (AC60) for AC42, AC43, AC45 and AC48–AC51, plus `app.buttons.count == 1` for AC59.
- A shared AC passes only when both S1 and S2 are done. QA checks both sides.
- For the approver: keep the shared ACs under S1, or move them to S2 or to a final QA-only check.
- AC38 is a process AC with no code. S1 and S2 meet it by changing only their own repo. QA checks it from the PRs once both exist.

## Slices

### S1: Search tasks in the web app
- ACs: AC38, AC39, AC40, AC42, AC43, AC44, AC45, AC46, AC48, AC49, AC50, AC51, AC52, AC54, AC55, AC59, AC60
- Repo: mamreezaa/relay-pilot
- Depends on: none
- Why here: spec order (the delivery's repo order puts `relay-pilot` first) and risk (Vitest and Playwright give fast feedback, so the shared match rule and the order of the empty and no-match states get fixed first). No hard dependency.
- Size: M (~700 lines: filter and its Vitest tests, search field and states in `App.tsx`, App-state Vitest tests, Playwright tests for the on-screen ACs including the 5 PRD examples on all 6 projects)

### S2: Search tasks in the iPhone app
- ACs: AC41, AC47, AC53, AC56, AC57, AC58, AC61
- Repo: mamreezaa/relay-pilot-ios
- Depends on: none
- Why here: spec order (the delivery's repo order puts `relay-pilot-ios` last). R1 sets no merge order, so S2 does not depend on S1. S2 also carries the iOS side of the shared ACs listed under S1 (see Approach).
- Size: L (~1100 lines: pure filter and its unit tests, `TodoListModel.searchText`, search field and no-match text in `TodoListView`, `Copy`, about 12 UI tests that use the stub server and keep screenshots)
