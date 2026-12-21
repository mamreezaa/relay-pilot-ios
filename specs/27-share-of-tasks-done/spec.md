# Spec: Share of tasks done (#27)

## Intent
A person can't see how far along they are without counting the ticked tasks themselves. This delivery adds a progress line under the 'To-do' title on the web and on the iPhone. It shows how many tasks are done as a count, a percentage and a bar. The work is done when the QA report shows every AC passing with its proof and the QA owner approves it. (source: `prd.md` Problem, Goal, Success measure)

## Design
- Files: To-do app design web and iOS (3).html
- Claude artifact: https://claude.ai/artifact/7iUZCWuKoQ67wizassdQYc

## Requirements
R1 to R13 use the PRD's numbers. In the sources, 'design' means the screens 'Web: progress' and 'iPhone: progress' in the file named above, and 'decision' means an entry in the delivery's list of decisions. 'The line' is the progress line: count, percentage and bar.

**Both apps**
- **R1:** The line sits right under the 'To-do' title and above the add controls. (source: `prd.md` Requirement 1; design)
- **R2:** The line shows the count on the left ('1 of 5 tasks done', or '1 of 1 task done' with one task), the percentage on the right ('20%'), and under them a bar in the accent colour. (source: `prd.md` Requirement 2; design)
- **R3:** Every task counts, done or open, in a group or in none. A task whose group no longer exists counts too. Groups don't count. (source: `prd.md` Requirement 3; decision from `relay-pilot/src/grouping.ts`)
- **R4:** The percentage is rounded down to a whole number, so 100% shows only when every task is done. The bar is filled to that rounded percentage. (source: `prd.md` Requirement 4; design; decision from PRD)
- **R5:** A search does not change the line. It also counts the tasks a search hides. (source: `prd.md` Requirement 5)
- **R6:** The line updates at once, without an animation, when a task is added, ticked, unticked or deleted, or when a group is deleted with its tasks. Unticking exists on the web only. (source: `prd.md` Requirement 6; decisions from PRD and `relay-pilot-ios/TodoApp/TodoListModel.swift`)
- **R7:** With no tasks the line is hidden and takes no space, also when there are empty groups. The current empty texts stay. (source: `prd.md` Requirement 7; decision from PRD)
- **R8:** Screen readers get the line as exactly one item, with the name 'Tasks done' and a value such as '20%, 1 of 5 tasks done'. Changes are not announced on their own. (source: `prd.md` Requirement 8; design; decision from PRD)
- **R9:** The line is for reading only. It is not a button, and a click or tap on it does nothing. (source: `prd.md` Requirement 9)

**Web (`relay-pilot`)**
- **R10:** The count comes from the task list the open page holds, which is loaded from and saved to the device. The storage keys and the saved format do not change. (source: `prd.md` Requirement 10; decision from `relay-pilot/src/App.tsx`)

**iOS (`relay-pilot-ios`)**
- **R11:** The count comes from the list the app got from the backend. It changes only after a `2xx` answer to a complete, an add, a task delete or a group delete, not while the request is in flight. The line shows only on the loaded screen. (source: `prd.md` Requirement 11; decisions from `relay-pilot-ios/TodoApp/TodoListModel.swift` and `relay-pilot-ios/TodoApp/TodoListView.swift`)
- **R12:** At larger text sizes the count and the percentage may wrap but are never cut off. The line stays fixed right under the title at every text size, and the list gets less room. (source: `prd.md` Requirement 12; answer on the largest text sizes)

**Backend**
- **R13:** The backend does not change. The apps work out the count themselves, with no new API call. (source: `prd.md` Requirement 13; decision from PRD)

**Look**
- **R14:** Web: the line is 24px below the title and 24px above the add card, as wide as the content. The count is 15px with line height 22px in #5F5F66. The percentage is 15px with line height 22px, weight 600, in #1A1A1A, right-aligned. The bar is 8px below them and 8px high, with radius 4px, track #DCDCD6 and fill #2F5BEA. The sizes and gaps are the same at 375px. (source: design; decisions from PRD and `relay-pilot/src/App.css`)
- **R15:** iOS: the line is 12 below the title and 12 above the controls, with side margins of 16. The count is Inter Regular 15 in #5F5F66 and the percentage is Inter SemiBold 15 in #1A1A1A. The bar is 6 below them and 6 high at every text size, with radius 3, track #DCDCE2 and fill #2F5BEA. (source: design; decisions from PRD and `relay-pilot-ios/TodoApp/Theme.swift`)
- **R16:** Only the line is taken from the design. Everything else keeps the look that is live today, logo included. (source: `prd.md` Delivery notes; decision from PRD)

**Delivery and proof**
- **R17:** Code goes in `relay-pilot` and `relay-pilot-ios` only, with no merge order and no new dependency. (source: `prd.md` Delivery notes; answer on repositories; decision from PRD)
- **R18:** Every new test names its AC, from AC232 on. The Vitest and Playwright suites pass on Chromium, Firefox and WebKit at 1280x800 and 375x667. Each iOS UI-test AC uses the in-process stub server and ends with a kept screenshot. The counting and rounding rules have unit tests in both apps. (source: `prd.md` Delivery notes; decisions from PRD and `relay-pilot-ios/README.md`)
- **R19:** In existing tests, only the title-to-controls gap check changes: in web AC147 and in iOS `testAC155TitleAndControlsAreInOrder`. Both keep their name, AC ID and other checks, and each PR lists its changed tests. (source: `prd.md` Delivery notes; decisions from `relay-pilot/e2e/look.spec.ts` and `relay-pilot-ios/TodoAppUITests/LookUITests.swift`)
- **R20:** The README of each app gets a short description of the line. (source: decision from `relay-pilot-ios/README.md`)
- **R21:** Out of scope: a percentage per group, counting by date, streaks, history, charts, a setting to hide the line, and syncing between the web and the iPhone. (source: `prd.md` Out of scope)

## Acceptance criteria
Each AC applies to both apps unless it names one, and a shared AC has the same number in each repo. Web sizes are in px and iPhone sizes in points at the default text size, each within 1 of the stated value.

Unless an example says otherwise, there are 5 tasks: 'Call mom' (open, no group), 'Buy milk' (open), 'Buy bread' (open) and 'Eggs' (done) in 'Groceries', and 'Email boss' (open) in 'Work'. A third group, 'Home', is empty.

**What the line shows**
- **AC232 (R1):** The line is between the title and the add controls.
  - Example: Open the app: from top to bottom there is the title 'To-do', the line, and then the 'New task' field.
- **AC233 (R2):** The line shows the count, the percentage and a bar filled to the percentage.
  - Example: With the 5 tasks, '1 of 5 tasks done' is on the left, '20%' is on the right, and one fifth of the bar is filled from the left.
- **AC234 (R2):** With one task the text is in the singular.
  - Example: With only 'Call mom', open: '0 of 1 task done', '0%' and an empty bar. After it is done: '1 of 1 task done', '100%' and a full bar.
- **AC235 (R3):** All tasks count, and groups do not.
  - Example: With the 5 tasks and 3 groups the total is 5. With a sixth, open task 'Rice' whose group no longer exists, the line says '1 of 6 tasks done' and '16%'.
- **AC236 (R4):** The percentage is rounded down.
  - Example: Unit tests give 33% for 1 of 3, 66% for 2 of 3, 58% for 29 of 50, 0% for 1 of 200, 99% for 199 of 200 and 100% for 200 of 200.
- **AC237 (R4):** The bar is filled to the rounded percentage and is full only at 100%.
  - Example: With 2 of 3 tasks done, 66% of the bar is filled. On the web at 1280x800 that is 475px of 720px, not 480px. With 3 of 3 done, the whole bar is filled.
- **AC238 (R5):** A search does not change the line.
  - Example: Search 'milk', so that only 'Buy milk' shows: the line still says '1 of 5 tasks done' and '20%'. Search 'zzz', which matches nothing: the line still says the same.

**Updates**
- **AC239 (R6):** Adding a task updates the line.
  - Example: Add 'Rice': the line says '1 of 6 tasks done' and '16%'.
- **AC240 (R6):** Ticking a task on the web, or completing it on iOS, updates the line.
  - Example: Tick 'Buy milk': the line says '2 of 5 tasks done' and '40%', and two fifths of the bar are filled.
- **AC241 (R6):** Web: unticking a task updates the line.
  - Example: Tick 'Buy milk' and untick it: the line says '1 of 5 tasks done' and '20%' again.
- **AC242 (R6):** Deleting an open or a done task updates the line.
  - Example: Delete 'Call mom': '1 of 4 tasks done' and '25%'. Then delete 'Eggs': '0 of 3 tasks done' and '0%'.
- **AC243 (R6):** Deleting a group with its tasks updates the line, and Cancel does not.
  - Example: Press 'Delete Groceries', then 'Cancel': still '1 of 5 tasks done'. Press 'Delete Groceries', then 'Delete group': '0 of 2 tasks done' and '0%'.

**No tasks**
- **AC244 (R7):** With no tasks the line is hidden, and the empty texts stay.
  - Example: With only the task 'Call mom' and the empty group 'Home', delete 'Call mom': the line is gone, and 'No tasks in this group.' still shows under 'Home'. Delete 'Home' too: 'Nothing to do. Add your first task.' shows, without the line. Add 'Rice': the line shows '0 of 1 task done'.
- **AC245 (R7):** The hidden line takes no space.
  - Example: With no tasks, the gap between the title and the add card is 24px on the web, with the top of the card at 112. On iOS the gap between the title and the add row is 12.

**Reading only**
- **AC246 (R8):** Screen readers get exactly one item for the line.
  - Example: With the 5 tasks there is one item with the name 'Tasks done' and the value '20%, 1 of 5 tasks done'. On the web it has the role `progressbar`. The texts '1 of 5 tasks done' and '20%' are not separate items, and nothing is named 'Progress'.
- **AC247 (R8):** Changes are not announced on their own.
  - Example: On the web, neither the line nor anything around it is a live region: there is no `aria-live` and no role `status` or `alert`. The iOS app posts no accessibility announcement when 'Buy milk' is completed.
- **AC248 (R9):** The line can't be used as a control.
  - Example: Click or tap the count, the percentage and the bar: the line and the list stay the same, and on iOS the stub receives no request. On the web, Tab from the top of the page goes to the 'New task' field first.

**Web: data**
- **AC249 (R10):** The line is right after a reload, and the saved data keeps its format.
  - Example: Tick 'Buy milk' and reload: the line says '2 of 5 tasks done' and '40%'. The only storage keys are `todo-list.v1` and `todo-list.groups.v1`, and no saved task or group has a new field.

**iOS: data and text size**
- **AC250 (R11):** The line changes only after the `2xx` answer.
  - Example: The stub delays the answer to completing 'Buy milk' by 5 s. During the wait the line says '1 of 5 tasks done'. After the `200` it says '2 of 5 tasks done'. Unit tests that hold the answer show the same for an add, a task delete and a group delete.
- **AC251 (R11):** The line shows only on the loaded screen, and a rejected add does not change it.
  - Example: While the lists load, and when "Can't reach the server" shows, there is no line. When the stub answers `POST /todos` with `400`, its message shows under the task field and the line still says '1 of 5 tasks done'.
- **AC252 (R12):** At large text sizes the texts grow and are never cut off.
  - Example: With 12 tasks, 10 of them done, at the sizes 'accessibility large' and 'accessibility extra-extra-extra-large': the line lies inside the window and is taller than at the default size. The kept screenshots show '10 of 12 tasks done' and '83%' in full, without '…', and the bar is still 6 high.
- **AC253 (R12):** The line stays in place at every text size, and only the list scrolls.
  - Example: With 20 tasks, at the default size and at both sizes of AC252, swipe the list up: the title and the line do not move, and the line is still between the title and the add row. At 'accessibility large', open the edit of a task with the keyboard showing: the line is still right under the title.

**Look**
- **AC254 (R14):** Web: at 1280x800 the line matches the stated values.
  - Example: With the 5 tasks, the line starts at 280, ends at 1000 and has its top at 112. The count is 15px, line height 22px, #5F5F66. The percentage is 15px, line height 22px, weight 600, #1A1A1A, and ends at 1000. The bar has its top at 142 and is 720px wide and 8px high, with radius 4px and track #DCDCD6. Its fill is 144px wide in #2F5BEA and has no transition or animation. The top of the add card is at 174.
- **AC255 (R14):** Web: at 375x667 the line has the same sizes and gaps.
  - Example: With the 5 tasks, the line starts at 24, ends at 351 and has its top at 112. The bar is 327px wide and 8px high, and its fill is 65px wide. The top of the add card is at 174, and nothing scrolls sideways.
- **AC256 (R15):** iOS: the line matches the stated values.
  - Example: With the 5 tasks, the line starts 12 below the title, 16 from the left screen edge, and ends 16 from the right one. The bar is 6 below the texts and 6 high, and the add row starts 12 below it. Pixels in the first fifth of the bar are #2F5BEA, and pixels in the rest are #DCDCE2. Unit tests check the fonts Inter Regular 15 and Inter SemiBold 15, the text colours #5F5F66 and #1A1A1A, and the radius 3.
- **AC257 (R16):** Nothing else changes its look.
  - Example: The other checks of the existing look and logo tests pass without a change. On the web the logo is still 40x40 with its top at 48, and task rows are still 64px high, not the design's 56px.

**Delivery and proof**
- **AC258 (R13, R17):** Only the two app repos change, and there is no new request or dependency.
  - Example: `relay-pilot-backend` has no PR for #27. The dependencies in `relay-pilot/package.json` and the packages in the iOS `project.yml` are the same as before. On iOS, after a launch and one completed task, the stub has received one `GET /todos`, one `GET /groups` and one `POST /todos/<id>/complete`, and nothing else.
- **AC259 (R18):** New tests follow the naming and proof rules and pass.
  - Example: A web test is titled 'AC233: …' and an iOS test is named `testAC233…`. `npx vitest run` passes, and `npx playwright test` passes on all 6 projects. Every new iOS UI test keeps a screenshot.
- **AC260 (R19):** Only the two named gap checks change in existing tests.
  - Example: Web AC147 now expects 24px from the title to the line and 24px from the line to the add card. iOS `testAC155TitleAndControlsAreInOrder` expects 12 and 12. Web AC222 is unchanged. Each PR lists its one changed test.
- **AC261 (R20):** The READMEs describe the line.
  - Example: Both READMEs say that the line shows the count, the percentage and a bar, that it rounds down, that a search does not change it and that it is hidden without tasks. The iOS README also adds the new UI-test ACs to its list.
- **AC262 (R21):** Nothing out of scope is added.
  - Example: With the 5 tasks there is exactly one progress line and one percentage on the screen, and none at a group heading. Neither app has a new button, switch or setting.

## Assumptions

**Unanswered questions**
- None. Both questions are answered. The artifact link was not opened; the attached file is what counts, and its two progress screens could be read.

**Conflicts and how they are settled**
- **Unticking:** the PRD's rule covers both apps, but the iOS app can't untick a task. The rule applies to the web only, and no untick is added to iOS.
- **Extra 'Progress' label:** the design wraps the line in a section named 'Progress'. It is left out, because screen readers would then get two items instead of one.
- **Older design boards:** boards without the line belong to earlier features and are not followed. Where a board differs from the live app, the live look stays.
- **Phone width on the web:** the design has no web screen at 375px. The values in AC255 come from the design's sizes and the page's 24px side padding.
- **Largest text sizes with the keyboard open:** the line stays fixed, as answered, so the list can become very small. This spec does not promise that a task row stays in view in that case.

**Smaller choices**
- The percentage is worked out in whole numbers (done x 100, divided by the total, rounded down). Dividing first can give 57% instead of 58% for 29 of 50.
- With many tasks and few done, the line can say '1 of 200 tasks done' with '0%' and an empty bar. This follows from the rounding rule.
- On iOS, the design's line height of 20 is not forced. The texts use the font's own line height, like the app's other texts. The gaps in R15 are what counts.
- The count and the percentage share a baseline and stay at least 12 apart, as in the design. When space is short, the count wraps first.
- On the web, the line is not a `<section>` element. Existing tests such as AC150 find the groups as the page's first `<section>` elements.
- While the web's delete question is open, the line is dimmed and out of reach with the rest of the page, as the title is today.
- With two web tabs open, a change in one tab shows in the other tab's line only after a reload, because the line counts the list the open page holds.
- A test can't see on iOS that a text is cut off, or read the two texts that are hidden from screen readers. The tests read the value of the one item, and QA checks the kept screenshots by eye.
- The existing iOS tests at large text sizes (AC156, AC158, AC160 and AC207) are expected to pass unchanged. If the lower list makes one of their checks impossible, only that check changes, and the PR lists it and says why.
- New web tests go in their own spec file, because a repo test allows only AC213 to AC231 in `e2e/logo.spec.ts`.
- iOS CI runs only the unit tests. The UI tests and their screenshots are run on a Mac for the QA report.
- AC258 to AC261 are partly process checks. QA confirms them from the PRs, test names, READMEs and test runs.

## Smoke checklist
- [ ] Web: in a new private window, add 5 tasks and tick one. Under the title the line says '1 of 5 tasks done' and '20%', and one fifth of the bar is blue.
- [ ] Web: in a new private window, add 5 tasks, tick two and untick one. The line goes from '2 of 5 tasks done' and '40%' back to '1 of 5 tasks done' and '20%'.
- [ ] Web: in a new private window, add 3 tasks and tick them one by one. The percentage goes 33%, 66%, 100%, and the bar is full only at 100%.
- [ ] Web: in a new private window, add 'Buy milk' and 'Call mom', tick 'Call mom' and search 'milk'. Only 'Buy milk' shows, and the line still says '1 of 2 tasks done' and '50%'.
- [ ] Web: in a new private window, create the group 'Groceries', add 3 tasks to it and 2 tasks without a group, and tick one task in the group. Delete the group and confirm. The line goes from '1 of 5 tasks done' to '0 of 2 tasks done' and '0%'.
- [ ] Web: in a new private window, create the group 'Home', add one task without a group and delete that task. The line is gone, 'Home' still says 'No tasks in this group.', and the add card moves up under the title.
- [ ] Web: in a new private window, add 2 tasks, tick one and reload the page. The line still says '1 of 2 tasks done' and '50%'.
- [ ] Web: in a new private window about 375px wide, add 5 tasks and tick one. The count is on the left, the percentage is on the right, the bar fills the content width, and nothing scrolls sideways.
- [ ] Web: in a new private window, add 5 tasks, tick one, turn on VoiceOver on the Mac and move from the title to the next item. The line is one item, read as 'Tasks done' with '20%, 1 of 5 tasks done'.
- [ ] iOS: with a freshly started backend, launch the app, add 5 tasks and tap one to complete it. The line says '1 of 5 tasks done' and '20%', and one fifth of the bar is blue. Tapping the line does nothing.
- [ ] iOS: with a freshly started backend, launch the app, create the group 'Groceries', add 3 tasks to it and 2 without a group, and complete one task in the group. Delete the group and confirm. The line goes from '1 of 5 tasks done' to '0 of 2 tasks done' and '0%'.
- [ ] iOS: with a freshly started backend, launch the app, add one task and delete it. The line shows '0 of 1 task done' and then goes away, and 'Nothing to do. Add your first task.' shows.
- [ ] iOS: with a freshly started backend, launch the app and add 2 tasks. Stop the backend and tap a task. "Can't reach the server" replaces the screen, and there is no line.
- [ ] iOS: with a freshly started backend, set the largest accessibility text size in the simulator's Settings, launch the app, add 12 tasks and scroll the list. The count and the percentage can be read in full, and the line stays under the title while the list scrolls.