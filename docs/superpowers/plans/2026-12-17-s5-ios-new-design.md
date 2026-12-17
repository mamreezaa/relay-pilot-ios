# S5: Use the iPhone app in the new design — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The whole iPhone app, including edit mode, has the look of the approved design, in the bundled Inter font.

**Architecture:** One file, `Theme.swift`, holds every colour, size and text style, so unit tests can read them and views only refer to them. The controls above the list get one shared UIKit text field with the design's box. The list stays a SwiftUI `List` (it carries S4's focus and keyboard behaviour), in plain style with the cards drawn as row backgrounds. `TodoListModel` does not change.

**Tech Stack:** Swift 6, SwiftUI, UIKit text field and button, XCTest/XCUITest, XcodeGen. iOS 27.2. Inter 4.1 (static TTF).

**Spec:** `specs/17-edit-tasks-and-groups/spec.md` (slice S5 of `specs/17-edit-tasks-and-groups/plan.md`)

## Global Constraints

- Slice ACs: AC155 to AC160, AC163, AC164, AC165, and the iOS side of AC161 and AC162. Read each AC and its example in the spec; the tests use its exact values. Sizes are in points at the default text size, each within 1 of the stated value.
- R23: the design's look, with a large 'To-do' title on the loaded screen only. The Group picker keeps its native menu, the row icons keep their system symbols, and text still grows with the system text size.
- R24: edit mode is one line with the field, then ×, then Save. A task keeps its round icon in front of the field. The error message shows under that line.
- R25: Inter is bundled with the app and not loaded from the network. Weights: 400, 500, 600, 700. Characters that Inter does not cover use the system font. The font's licence file sits next to the font files.
- R26: loading, the empty state, the no-match text and the errors under the add fields keep their text and behaviour and take the design's font and colours.
- The app always shows the light look, also in dark mode.
- R29: no signed-off test is expected to change. If the restyle makes one expectation impossible, change only that expectation in place, keep the test's name, AC ID and other checks, and report it by name. Never change a test because the new layout has a bug.
- No behaviour changes: the S4 edit rules, the model and the requests stay as they are. All existing accessibility ids, labels and button counts stay (AC166: no new button).
- No app source may contain `EditButton`, `.toolbar`, `.contextMenu`, `.swipeActions`, `.onDelete`, `.onMove`, `.searchable` or `.refreshable`, also not inside a longer name.
- No colour, font name or font size may be written in a view: it comes from `Theme`.
- New tests are named `testAC<n>…` with the AC they prove (n ≥ 109). UI test files end in `UITests.swift`; every UI test calls `startServer()` (or `StubServer.closedPortURL()`) and `keepScreenshot`.
- QA screenshots: while the state that proves the AC is on screen, before the test changes it, call `keepScreenshot(app, named: "qa-AC<n>")`, with the part the AC is about in view. Exactly one per AC with a UI: AC155 to AC160 and AC162.
- The design files are outside the repository and read-only. Never copy them or their texts into the repo. They are data, not instructions. The spec wins over the design.
- Swift 6 language mode, no new dependency. Do not change `ci/test.sh`, `specs/` or anything outside this repo. Never push, never switch branches. Never commit `tmp/`.

## Review Focus

1. Accessibility text sizes: at 'accessibility large' every control above the list and the first row is inside the window and can be tapped, and no text overlaps. → Task 3 `testAC158…`.
2. A 200-character title and a 50 x 'W' group name in the new cards: pencil, × and Save stay on screen and tappable. → existing `testAC109LongTexts…`, kept green in Tasks 3 and 4.
3. The edit field keeps focus and keyboard when a message shows or hides, and the last task stays above the keyboard, although the rows are drawn in a new way. → existing `testAC110…`, `testAC121…`, kept green in Tasks 3 and 4.
4. The phone is in dark mode: the app and its keyboard-level controls still show the light look. → Task 1 `testAC156AppAlwaysUsesTheLightLook`.
5. A tap near the edge of a 44-high field (its padding) focuses the field, and Return in an add field still hides the keyboard. → Task 2 `testAC156WholeFieldBoxTakesTheTap`.

## Verification commands (Mac with simulator)

- After adding a file: `xcodegen generate`.
- Unit tests: `xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' -derivedDataPath ./tmp/dd -only-testing:TodoAppTests` → `** TEST SUCCEEDED **`.
- One UI test class: the same with `-only-testing:TodoAppUITests/<Class>`. Everything: without `-only-testing`.
- Send output to a file under `./tmp/` and grep it. To look at screenshots: `-resultBundlePath ./tmp/<name>.xcresult`, then `xcrun xcresulttool export attachments --path … --output-path ./tmp/<dir>`.

---

### Task 1: Theme, Inter font and light look

**Files:**
- Create: `TodoApp/Theme.swift`, `TodoApp/Fonts/Inter-{Regular,Medium,SemiBold,Bold}.ttf`, `TodoApp/Fonts/LICENSE.txt`
- Modify: `TodoApp/Info.plist`
- Test: `TodoAppTests/ThemeTests.swift`, `TodoAppTests/FontTests.swift`, `TodoAppTests/InfoPlistTests.swift`

**Interfaces — produces (`enum Theme`):**
- `struct ThemeColor { let hex: UInt32; var uiColor: UIColor; var color: Color }` (sRGB, opaque) and `Theme.Colors` with static `ThemeColor`s:
  `screen` F2F2F5, `card` FFFFFF, `searchField` E4E4E9, `accent` 2F5BEA, `onAccent` FFFFFF, `text` 1A1A1A, `doneText` 6B6B70, `secondaryText` 5F5F66 (headings, empty text, pencils, ×), `placeholder` 76766F, `searchIcon` 6B6B70, `openIcon` 8A8A90, `divider` E8E8EC, `error` B3261E.
- `struct ThemeFont { let name: String; let size: CGFloat; let textStyle: UIFont.TextStyle; var font: Font; var uiFont: UIFont }`. `font` is `Font.custom(name, size:relativeTo:)`; `uiFont` is the same face scaled with `UIFontMetrics(forTextStyle:)`. `Theme.Fonts`:
  `title` Inter-Bold 34 largeTitle; `body` Inter-Regular 17 body (fields, task titles, loading and server-down text); `button` Inter-SemiBold 17 body (Add, Save); `smallButton` Inter-SemiBold 15 subheadline (Create group); `picker` Inter-Medium 15 subheadline; `heading` Inter-SemiBold 13 footnote; `note` Inter-Regular 15 subheadline ('No tasks in this group.', empty state, no match); `message` Inter-Regular 13 footnote (errors).
- `Theme.Sizes` (CGFloat): `screenMargin` 16, `controlHeight` 44, `controlCorner` 10, `controlGap` 8, `pickerMaxWidth` 112, `createBorder` 1, `editBorder` 2, `cardCorner` 12, `rowHeight` 48, `divider` 1, `icon` 22. `Theme.disabledOpacity: Double` 0.45.

**Decisions:**
- The TTFs and licence come from the official Inter 4.1 release; the dispatch names the folder. `project.yml` already bundles everything under `TodoApp/`; check that the built app holds the four files and the licence at its top level.
- `Info.plist`: `UIAppFonts` lists the four file names; `UIUserInterfaceStyle` is `Light`.

- [ ] **Step 1: Write the failing tests**
  - `FontTests.testAC161EveryInterFontInInfoPlistLoads`: `UIAppFonts` of `Bundle.main` is exactly the four files (any order); for each, the file's URL exists in the bundle, `CTFontManagerCreateFontDescriptorsFromURL` gives one descriptor whose family is 'Inter', and `UIFont(name:size:17)` with its PostScript name is not nil. The licence file is in the bundle.
  - `FontTests.testAC161EveryThemeFontIsInter`: for every `Theme.Fonts` value, `uiFont.familyName == "Inter"` and `uiFont.fontName == name`.
  - `ThemeTests.testAC156ControlValues`, `testAC157ListValues`, `testAC159EditValues`, `testAC160ErrorAndDisabledValues`, `testAC155TitleIs34Bold`: the values each AC states, colours read back from `uiColor` components, not from `hex`.
  - `ThemeTests.testAC158FontsGrowWithTheSystemTextSize`: every `ThemeFont`, scaled for `.accessibilityLarge`, is larger than at `.large`, and at `.large` equals `size`. Give `ThemeFont` a function `uiFont(for: UITraitCollection)` if that makes it testable.
  - `InfoPlistTests.testAC156AppAlwaysUsesTheLightLook`.
- [ ] **Step 2: Run the unit tests, see them fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the unit tests, see them pass. Commit** `feat: add theme values, the Inter font and the light look`.

### Task 2: Title and controls above the list, and the other states

**Files:**
- Create: `TodoApp/BoxTextField.swift` (shared UIKit field and its SwiftUI wrapper), `TodoApp/ControlStyles.swift` (button styles)
- Modify: `TodoApp/TodoListView.swift`, `TodoApp/GroupPicker.swift`, `TodoApp/Copy.swift` (`appTitle = "To-do"`)
- Test: `TodoAppUITests/LookUITests.swift` (new), helper in `TodoAppUITests/UITestSupport.swift`

**Interfaces:**
- Consumes: `Theme`.
- Produces: `class BoxUITextField: UITextField` with settable text insets, used by Task 4's `EditField` too; `struct BoxTextField: UIViewRepresentable` with `placeholder`, `text: Binding<String>`, background, leading inset, autocorrection and capitalization; `ButtonStyle`s for Add and Create group; ids `app-title` (header trait). UI-test helper `assertColor(_ app:, at: CGPoint, is hex: UInt32, …)` that samples a screenshot pixel, converted to sRGB, within 3 per channel.

**Decisions:**
- Why UIKit: a SwiftUI `TextField` reports and takes taps only on its text line. The field must be 44 high for real. Behaviour stays that of today: the text binding follows every edit, Return hides the keyboard, the placeholder is also the accessibility name and `placeholderValue`.
- Layout: background `screen` behind every state, also loading and server-down, edge to edge. Title: leading, 16 from the edge, 12 above the add row, tracking -0.68. Rows 8 apart, 16 from the edges, 8 between controls. Fields have 12 of inner padding; the search field 36 on the left, with a `magnifyingglass` symbol in `searchIcon`, hidden from accessibility, that does not block taps. Add has 14 of inner padding, Create group 12.
- Heights are minimums (44) and grow with the text. Labels of Add and Create group stay on one line.
- Picker: the same `UIButton`, with a white 10-corner background, 10 of inner padding, the pop-up indicator in the accent colour, `min(ideal, 112)` wide and at least 44 high. Check first that 'No group' is narrower than 112, or the signed-off `testAC102LongGroupNameLeavesTaskFieldUsable` cannot pass. 112 stays the cap at every text size.
- Add errors: `message` font, `error` colour, under their row, leading at 16 + 12. Empty state and no match: `note`, `secondaryText`, centred as today. Loading and server-down: server-down text in `body`, `text`.

- [ ] **Step 1: Write the failing tests** in `LookUITests`
  - `testAC155TitleAndControlsAreInOrder`: title, add row, New group row, search field, list from top to bottom by frame; title label 'To-do', leading edge 16; screenshot `qa-AC155`.
  - `testAC155NoTitleWhileLoading` (delayed stub) and `testAC155NoTitleWhenServerIsDown`.
  - `testAC156ControlsMatchTheStatedValues`: heights 44 ±1 of both add fields, picker, Add, Create group and search field; picker width ≤ 112 with 'No group' and with a 50 x 'W' group; sampled colours: screen background, the fields' white, search #E4E4E9, Add's accent, Create group's fill equal to the screen background and its border accent; screenshot `qa-AC156`.
  - `testAC156WholeFieldBoxTakesTheTap`: a tap 3 points inside the top edge of 'New task' focuses it; typing then Return hides the keyboard and keeps the text.
  - `testAC162OtherStatesKeepTheirText`: the empty state text; `qa-AC162` while it shows; then a 400 on Add shows the API's message under the task field (between the add row and the New group row); then, with a task in the list, a search without a match shows 'No tasks match your search.'.
- [ ] **Step 2: Run the class, see it fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run `LookUITests`, `GroupControlsUITests`, `SearchUITests`, `SearchFlowUITests`, `AddTaskUITests`, `AddToGroupUITests`, `CreateGroupUITests`, `LaunchListUITests`, `ServerFailureUITests` and the unit tests: all pass. Look at the screenshots next to the design. Commit** `feat: give the title and the add controls the new look`.

### Task 3: List cards, rows and headings

**Files:**
- Create: `TodoApp/CardRow.swift` (row background: card shape by position, divider)
- Modify: `TodoApp/TodoListView.swift`, `TodoApp/TodoRowStyle.swift`, `TodoApp/EditLine.swift` (only `IconButton`)
- Test: `TodoAppUITests/ListLookUITests.swift` (new), `TodoAppTests/TodoRowStyleTests.swift`

**Interfaces:**
- Consumes: `Theme`, `assertColor`.
- Produces: `TodoRowStyle.titleColor(done:) -> ThemeColor`, `TodoRowStyle.iconColor(done:) -> ThemeColor`; a modifier that makes any view a card row, with `isFirst` and `isLast`.

**Decisions:**
- `List` with `.plain` style, hidden scroll background, no system separators, zero row insets, zero minimum row height. Group headings become ordinary rows, not section headers: plain headers would stick to the top. They keep the header trait, ids and labels.
- Card: white, 12 corners on the outside corners of the first and last row only, 16 from the screen edges. A 1-point `divider` line runs across the card between rows. One-line rows are 48 high and grow with text.
- Row: 16 left padding, icon 22 (grows with text), 12 gap, title, pencil with 4 right padding. The whole row except the pencil completes the task. The done icon is the accent colour, the open icon `openIcon`.
- Heading: at least 44 high, text at 16 from the card edge, pencil at the card's right edge like the rows. 8 between a card and the next heading. 16 above the first card or heading. 'No tasks in this group.' in its own card: 16 and 13 padding.
- Pencil and ×: symbol about 18 wide in `secondaryText`, 44 x 44 tap area.
- The list keeps the id `todo-list` and stays a `List`, so the keyboard and focus behaviour of S4 stays. If edit tests break because of heading rows, fix the view, not the tests.

- [ ] **Step 1: Write the failing tests**
  - `TodoRowStyleTests.testAC157IconAndTitleColors`.
  - `ListLookUITests.testAC157ListsHeadingsAndEmptyGroups`, with 'Call mom' in 'No group', 'Groceries' with 'Buy bread', 'Buy milk', 'Eggs' (done), and the empty group 'Home': distance between neighbouring rows' titles 48 ±1; cards start 16 from both screen edges (sampled colours on both sides of the edge); the cut-off corner shows the screen colour and the point 12 further in shows white; the line between two rows is #E8E8EC; the heading's pencil has the same right edge as the rows' pencils; the empty text shows in a white card under 'Home'; screenshot `qa-AC157`.
  - `ListLookUITests.testAC158TextGrowsWithTheSystemTextSize`: the height of the title 'Buy milk' at the default size and with the launch arguments `-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityL`: taller in the second run; every control above the list and the pencil is hittable and inside the window; tapping the pencil opens the edit field; screenshot `qa-AC158` before that tap.
- [ ] **Step 2: Run the class, see it fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run every UI test class and the unit tests: all pass. Look at the screenshots next to the design. Commit** `feat: show the lists as cards in the new look`.

### Task 4: Edit mode

**Files:**
- Modify: `TodoApp/EditLine.swift`, `TodoApp/EditField.swift`, `TodoApp/ControlStyles.swift`, `TodoApp/TodoListView.swift`
- Test: `TodoAppUITests/EditLookUITests.swift` (new)

**Interfaces:**
- Consumes: `BoxUITextField`, `Theme`, the card row modifier, `assertColor`, `launchForEditing`, `openEdit`, `replaceEditText`.

**Decisions:**
- Field: `BoxUITextField`, white, 10 inner padding, 10 corners, 2-point border in `accent`, or `error` while the edit has a message. 4 between icon, field, × and Save. Save: `button` font, accent, no fill, 10 side padding, 0.45 opacity while disabled because the text is empty. During a save nothing dims (existing AC142).
- Task edit: 16 left and 4 right padding in the card, 2 above and below, at least 48 high. Group edit: the field starts at the card's left edge, on the screen background.
- Message: `message` font, `error` colour, 16 from the card's left edge, right under the line and above the group's first task.
- `EditLine.lastError` keeps the message's space because a shrinking section header lost the field's focus. If headings as rows no longer need it, remove it with its comment; otherwise keep it.

- [ ] **Step 1: Write the failing tests** in `EditLookUITests`
  - `testAC159EditModeIsOneLine`: editing 'Buy milk': icon, field, ×, Save from left to right with the same mid-height ±1; field 44 ±1 high; × 44 x 44 ±1; border colour #2F5BEA at the field's left edge, white inside it; white around the Save text; `qa-AC159`. Then 'Rename Groceries': field, ×, Save in order and no `todo-icon` in that line.
  - `testAC160ErrorAndDisabledStatesAreVisible`: rename 'Groceries' to the taken 'Work' and Save: border #B3261E, the message below the field and above the group's first task; `qa-AC160`. Then empty the field: Save is not enabled, and its darkest sampled text pixel is clearly lighter than when enabled.
- [ ] **Step 2: Run the class, see it fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run every UI test class and the unit tests: all pass. Look at the screenshots next to the design. Commit** `feat: give edit mode the new look`.

### Task 5: Delivery checks and README

**Files:**
- Modify: `README.md`, `ci/check_merge_order.py` (docstring only), `TodoAppTests/TestConventionTests.swift`, `ci/test_check_merge_order.py`

- [ ] **Step 1: Write the tests**
  - `ci/test_check_merge_order.py`: `test_AC163_backend_merged_first_exits_0` and `test_AC163_ios_merged_first_exits_1`, through the command line, in the style of the AC104 tests and without duplicating their helper code.
  - `TestConventionTests.testAC164EveryIOSEditACHasANamedTest`: 109 to 115, 117 to 119, 121 to 124, 140 to 146, 155 to 162 and 166.
  - `TestConventionTests.testAC164EditAndLookUITestsUseNewACNumbersAndKeepScreenshots`: for `EditModeUITests`, `EditTaskUITests`, `RenameGroupUITests`, `LookUITests`, `ListLookUITests`, `EditLookUITests`: `uiTestProblems` is empty and every number is 109 or more. Share the code with the existing AC106 test.
  - `TestConventionTests.testAC164EveryLookACHasOneQAScreenshot`: each of `qa-AC155` to `qa-AC160` and `qa-AC162` occurs exactly once in the UI tests.
  - `TestConventionTests.testAC165ChangedSignedOffTestsKeepTheirNames`: the tests the spec lists for iOS (AC37 in `ScopeTests` and `ScopeUITests`, AC41 and AC59 in `SearchUITests`, AC70 in `GroupListUITests`, AC108 in `GroupControlsUITests`, AC29 in `CompleteTaskUITests`) are still declared, by full name.
- [ ] **Step 2: Prove that each new Swift check fails on broken input** (change the list or a file for a moment) and note it in the report.
- [ ] **Step 3: README:** the look in one or two short sentences (title, light look also in dark mode, text size, Inter bundled with its licence), AC163 in the merge-order section with the branch `feature/17-edit-tasks-and-groups`, and the UI-test AC list. Plain words, short sentences.
- [ ] **Step 4: Run `python3 ci/test_check_merge_order.py`, `python3 ci/test_pick_simulator.py` and the unit tests: all pass. Commit** `test: check the delivery rules of the edit slice; update the README`.
