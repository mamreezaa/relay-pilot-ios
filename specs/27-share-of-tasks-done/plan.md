# Plan: share-of-tasks-done

- Status: approved
- Spec: `specs/share-of-tasks-done/spec.md`
- Branch: `feature/share-of-tasks-done`, one branch with this name in `relay-pilot` and one in `relay-pilot-ios`. Each slice is a PR stacked on its repo's branch; the branch merges to `main` when that repo's last slice is in. The two merges have no order (R17).

## Approach

| Option | How | Trade-off |
|---|---|---|
| **A. One slice per app** | Each app gets one pure counting function and one small view that shows its result. Rules, updates, look, screen reader item, tests and README go into one PR per app. | Fewest fixed costs, and each slice can be shown working. The counting rule is written twice (TypeScript and Swift); the same AC236 examples in both unit test suites keep the two equal. |
| B. Texts first, then bar and look | Two slices per app: count and percentage first, then the bar, exact sizes and large text sizes. | Smaller PRs. But AC233, AC234, AC237 and AC240 each cover texts and bar, so they could only pass in the second slice, and the title-to-controls gap in AC147 and AC155 would change twice. |
| C. The backend sends the count | A new field or endpoint, read by the apps. | Ruled out by R13. The web app also has no backend. |

**Choice: A.** The line is one small view per app, and most ACs need its texts, bar and place together.

**Effect on slices:**
- S1 is the web app, S2 is the iOS app. Neither uses anything from the other, so they can be built at the same time and merge in any order (R17).
- The backend has no slice. Its repo is not part of this delivery: the spec names it only in AC258, to say that it gets no PR (R13).

**Design:** the look follows `To-do app design web and iOS (3).html`. Its screens can be read.
- Used from it: only the line on the boards 'Web: progress' and 'iPhone: progress'. Their texts, sizes, colours, 12 gap between the texts and rounding rule match the spec.
- Not used: the wrapper named 'Progress' on both boards, the 56px web rows, the iPhone line height of 20, and the boards of earlier features without the line.
- It has no web screen at 375px. That layout follows AC255.
- Where the design and the spec differ, the spec wins.

**Web design (S1):**
- One pure function takes all tasks and returns done, total and percentage. `App.tsx` gives it `tasks`, not the filtered `content`. Nothing is stored, so the saved format cannot change.
- The percentage is `Math.floor((done * 100) / total)`. Dividing first gives 57 instead of 58 for 29 of 50.
- The line is a `<div>` between the h1 and `.add-card`, and is not rendered without tasks. `main` is a column with a 24px gap, so both gaps, and the missing space of a hidden line, come from the existing layout.
- It is not a `<section>`: AC150 finds the groups as the page's first sections.
- The bar has the role `progressbar`, the name 'Tasks done', `aria-valuenow` and `aria-valuetext`. The row with the two texts is `aria-hidden`. The wrapper has no role, no name and no `aria-live`.
- `--accent`, `--text` and `--icon` (#5F5F66) exist already. Only the track colour #DCDCD6 is new.
- No transition on the fill. Nothing in the line can take the focus.
- New browser tests go in their own file, for example `e2e/progress.spec.ts`, because `tests/repo.test.ts` allows only AC213 to AC231 in `e2e/logo.spec.ts`. Tests with fixed sizes set their viewport, because every test runs in all 6 projects.
- No source file may contain `/todos` or `/groups`, also not as an import path, or AC38 and AC105 fail.

**iOS design (S2):**
- One pure type does the counting. `TodoListModel` offers it as a computed value from the loaded tasks: nil while loading, when the server is down, and without tasks. The list already changes only after a `2xx`, so AC250 needs no new state.
- It counts all loaded tasks, not `listContent` or `groupedContent`, which a search filters.
- The line sits between `title` and `controls` in the outer stack, outside the `List`, so it does not scroll. The stack's gap is 8, so the line needs 4 more below it, as the title has today.
- The line is one accessibility element without its children, with the label 'Tasks done', the value and an identifier. Its frame must leave out the side margins, or AC256 measures the wrong edges. It gets no trait that announces updates.
- The app has no animation or announcement code today, and none is added. The line's content must not animate when the list does.
- The texts take all the height they need, without a line limit. When space is short, the count wraps first. The bar stays 6 high and does not scale.
- When title, line and controls leave little room above the keyboard, the content must stay at the top. A centred stack would push the title up and break AC253.
- `Theme` already has both fonts (`note` and `smallButton`) and all colours except the track #DCDCE2.
- The new sizes and the track colour go in `Theme`, so that unit tests can read them (AC256).
- New UI tests go in files ending in `UITests.swift`, so the convention test checks for the stub server and a kept screenshot.
- `GatedTransport` already holds `POST` and `DELETE`, so it can prove AC250 for add, task delete and group delete.

**Clash recorded (not resolved silently): ACs that cover both apps**
- Every AC must sit in exactly one slice and every slice changes one repo, so shared ACs cannot be split. The #21 and #22 plans had the same clash; this plan handles it the same way.
- AC232 to AC240, AC242 to AC248, AC257 and AC259 to AC262 are listed under S1 for tracing. **S2 must also build and prove their iOS side, with the same AC numbers.**
- AC258 is under S2, because its example that a test can run is the iOS request count. S1 must also leave `package.json` unchanged; the existing AC228 test already checks its dependency names. That the backend has no PR for #27 is a check by QA, not work for a slice.
- A shared AC passes only when both apps are done. AC258 to AC261 also need a look at both PRs.

**Existing tests that change (R19):**
- **S1:** only AC147 in `e2e/look.spec.ts`, and only its title-to-card check: 24 from title to line and 24 from line to card. AC222 opens an empty list, so its 112 still holds.
- **S2:** only `testAC155TitleAndControlsAreInOrder` in `LookUITests.swift`, and only its title-to-add-row check: 12 and 12.
- The spec allows one exception: if the lower list makes a check in AC156, AC158, AC160 or AC207 impossible, only that check changes, and the S2 PR lists it and says why. AC260 says 'only the two named gap checks', so QA needs to know about this exception.
- AC156 at large text sizes runs without tasks, so the line does not show there.
- If any other existing test fails, the code is wrong, not the test.

**Risks:**
- AC160 at 'accessibility large' with the keyboard open is the tightest case: the edit field, its buttons and the message must fit in a lower list. Check it first in S2, together with AC253.
- On iOS everything below the title moves down by about 40 at the default text size. Existing tests that tap low rows or edit with the keyboard open can be affected, so run the whole UI suite, not only the new tests.
- iOS CI runs unit tests only, so a broken UI test does not fail the PR. Run the README's UI-test command on a Mac for S2.
- A UI test cannot see that a text is cut off. QA checks the kept screenshots of AC252 by eye.
- On the web everything below the title moves down by 62px. Existing tests at 375x667 that check what is in view are the most likely to notice.
- Browsers can expose a progress bar differently. Check AC246 in all three, and with VoiceOver from the smoke checklist.

## Slices

### S1: See the share of tasks done in the web app
- ACs: AC232, AC233, AC234, AC235, AC236, AC237, AC238, AC239, AC240, AC241, AC242, AC243, AC244, AC245, AC246, AC247, AC248, AC249, AC254, AC255, AC257, AC259, AC260, AC261, AC262
- Repo: mamreezaa/relay-pilot
- Design: To-do app design web and iOS (3).html
- Depends on: none
- Why here: value, among slices without dependencies. It delivers the line to web users and proves the shared counting and rounding rules early with fast Vitest and Playwright feedback. Rules and look stay together because they are one small component.
- Size: M (~600 lines: counting function, line component, CSS, Vitest tests, a new Playwright file on 6 projects, the AC147 gap check, README)

### S2: See the share of tasks done in the iPhone app, at every text size
- ACs: AC250, AC251, AC252, AC253, AC256, AC258
- Repo: mamreezaa/relay-pilot-ios
- Design: To-do app design web and iOS (3).html
- Depends on: none
- Why here: value, among slices without dependencies. It needs nothing from S1, so it can be built at the same time; it is second only because the delivery's repo order puts `relay-pilot-ios` last. It also carries the iOS side of the shared ACs named in the Approach.
- Size: L (~1000 lines: counting type, computed value in the model, line view, `Theme` and `Copy` values, unit tests, about 20 UI tests with kept screenshots, the AC155 gap check, README with the new UI-test ACs)
