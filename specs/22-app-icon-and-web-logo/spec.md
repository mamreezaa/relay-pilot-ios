# Spec: App icon and web logo (#22)

## Intent
The iPhone app shows a blank placeholder on the home screen, and the web app has no logo and no browser tab icon. Both are hard to spot, and nothing shows that they are the same product. This delivery puts one mark, a white tick on a blue square, in all three places, so a person recognises the to-do app at a glance. The work is done when the QA report shows every AC passing with its proof and the QA owner approves it. (source: `prd.md` Problem, Goal, Success measure)

## Design
- Files: To-do app design web and iOS (2).html
- Claude artifact: https://claude.ai/artifact/7iUZCWuKoQ67wizassdQYc

## Requirements
R1 to R10 use the PRD's numbers. In the sources, 'design' means the file named above, and 'decision' means an entry in the delivery's list of decisions.

**The mark (both apps)**
- **R1:** There is one mark: a white (#FFFFFF) tick with rounded ends, centred on a solid #2F5BEA square, with no text, gradient or shadow. (source: `prd.md` Requirement 1; design, 'iPhone: app icon' and 'Web: logo and tab icon')
- **R2:** Every size is made from the PRD's SVG, used exactly as written: view box 0 0 1024 1024, a 1024x1024 square with corner radius 230, and the tick path `M268 536L440 708L764 336` with stroke width 112 and round caps and joins. (source: `prd.md` Requirement 2; design, 'Web: logo and tab icon')

**iOS app (`relay-pilot-ios`)**
- **R3:** The mark is the app's icon on the home screen and everywhere else iOS shows it, such as Search and Settings. (source: `prd.md` Requirement 3)
- **R4:** The icon is an asset catalog with one AppIcon set that holds a single 1024x1024 PNG, with no transparency and with square corners. (source: `prd.md` Requirement 4; design, 'iPhone: app icon'; decision from `relay-pilot-ios/project.yml`)
- **R5:** The screens inside the app do not change, and the name under the icon stays 'TodoApp'. (source: `prd.md` Requirement 5, Out of scope)

**Web app (`relay-pilot`)**
- **R6:** The mark, with its rounded corners, shows at 40x40 px to the left of the 'To-do' title, 12 px from it and centred on it vertically. This is the same on desktop and phone width, and in every state of the page. (source: `prd.md` Requirement 6; design, 'Web: logo'; decision from `relay-pilot/src/App.tsx`)
- **R7:** The title keeps its text, font and size, and nothing below it moves. (source: `prd.md` Requirement 7; decision from `relay-pilot/src/App.css`)
- **R8:** The logo is decoration. Screen readers read the heading as 'To-do' only, and the logo is not a link or a button. It is an `<img>` with an empty alt text inside the h1. (source: `prd.md` Requirement 8; decision from PRD)
- **R9:** The browser tab shows the mark next to the page title 'To-do'. `index.html` links the SVG icon and a 32x32 PNG fallback with the same mark and transparent corners. (source: `prd.md` Requirement 9; design, 'Web: logo and tab icon'; decision from `relay-pilot/index.html`)
- **R10:** The logo and the tab icons are files in the web app itself, and nothing is loaded from another site. The logo and the SVG tab icon are the same file. (source: `prd.md` Requirement 10; decision from PRD)

**Delivery and proof**
- **R11:** Code changes go in `relay-pilot` and `relay-pilot-ios` only, and the two PRs have no merge order. The PNG files are made once and committed, and no image tool is added to either app's build or dependencies. (source: `prd.md` Delivery notes, Out of scope; decision from PRD)
- **R12:** Every new test names its AC, from AC213 on. The Vitest and Playwright suites pass on Chromium, Firefox and WebKit at 1280x800 and 375x667, with screenshots of the web header. (source: `prd.md` Delivery notes, Success measure; decisions from `relay-pilot/specs/21-delete-tasks-and-groups/spec.md` and `relay-pilot/playwright.config.ts`)
- **R13:** The web test for AC212 changes only in its logo check: it now expects the logo as the only `<img>` on the page and still no `<svg>` in or before the title. No other existing test changes. (source: answer on AC212; decision from `relay-pilot/e2e/delete.spec.ts`)
- **R14:** A unit test in `TodoAppTests`, which runs in CI, checks that the built app names its icon. QA adds a simulator screenshot of the home screen, taken on a Mac. (source: `prd.md` Delivery notes; decisions from `relay-pilot-ios/TodoAppTests/InfoPlistTests.swift` and `relay-pilot-ios/README.md`)
- **R15:** Out of scope: a logo inside the iPhone app, a launch screen, a new app name, custom dark or tinted icons, a web manifest, an Apple touch icon, a logo with lettering, and images for social media or the App Store page. (source: `prd.md` Out of scope)

## Acceptance criteria
Web sizes and positions are in px, measured from the top left of an unscrolled page, each within 1 px of the stated value. Colours read from a screenshot may differ by up to 5 per channel. Image pixels are given as (x, y), counted from 0 at the top left.

**The mark**
- **AC213 (R1):** Web: the logo on the page shows a white tick on blue with rounded corners.
  - Example: In a screenshot at 1280x800, inside the 40x40 logo, pixel (17, 27) is #FFFFFF, pixel (4, 20) is #2F5BEA and the corner pixel (0, 0) is the page colour #F6F6F3.
- **AC214 (R2):** Web: the SVG file holds exactly the PRD's mark.
  - Example: The file has the view box `0 0 1024 1024` and exactly two shapes: a `rect` of 1024x1024 with `rx` 230 and fill #2F5BEA, and a `path` `M268 536L440 708L764 336` with no fill, stroke #FFFFFF, stroke width 112, and round line caps and joins. It has no text, gradient or filter.

**iOS**
- **AC215 (R3, R14):** The built app names its icon.
  - Example: A unit test reads `Bundle.main`: `CFBundleIcons`, then `CFBundlePrimaryIcon`, then `CFBundleIconName` is 'AppIcon'. Without the icon set the test fails.
- **AC216 (R3, R14):** The home screen shows the mark, not a blank placeholder.
  - Example: Install the app on the iPhone 17 simulator and go to the home screen: a blue icon with a white tick shows above the name 'TodoApp'. QA adds this screenshot to the report.
- **AC217 (R1, R2, R4):** The icon image is a 1024x1024 PNG with no transparency, square corners and the same mark.
  - Example: The AppIcon set lists one image file. It is 1024x1024 and has no alpha channel. Pixels (0, 0), (1023, 0), (0, 1023), (1023, 1023) and (512, 100) are #2F5BEA, and pixels (268, 536), (440, 708) and (764, 336) are #FFFFFF.
- **AC218 (R5):** The app's name and its screens stay the same.
  - Example: In the built app `CFBundleName` is 'TodoApp' and there is no `CFBundleDisplayName`. The existing iOS unit and UI tests, AC212 included, pass without a change.

**Web: logo**
- **AC219 (R6):** At 1280x800 the logo is left of the title, 12 px from it and centred on it.
  - Example: Open the page: the logo is 40x40 with its left edge at 280 and its top at 48. The text 'To-do' starts at 332, and both have their vertical centre at 68.
- **AC220 (R6):** At 375x667 the logo has the same size and gap, on one line with the title, and nothing scrolls sideways.
  - Example: Open the page: the logo is 40x40 with its left edge at 24 and its top at 48. The text 'To-do' starts at 76, and both have their vertical centre at 68. The page's scroll width is not larger than its visible width.
- **AC221 (R6):** The logo shows in every state of the page.
  - Example: With no tasks and no groups, while 'Buy milk' is edited, while the question `Delete "Groceries"?` is open, and with the search 'zzz' that matches nothing, the page has exactly one logo, 40x40, left of 'To-do' in the same place.
- **AC222 (R7):** The title keeps its look, and nothing below it moves.
  - Example: The h1 has the text 'To-do' in Inter, 32px, weight 700, line height 40px and colour #1A1A1A. The top of the add card is at 112, at 1280x800 and at 375x667. The existing test for AC147 passes without a change: the h1 is 720 wide and starts at 280, and the gaps between title, card, search field and list are 24.
- **AC223 (R8):** Screen readers get only 'To-do', and the logo can't be used as a control.
  - Example: The level 1 heading has exactly the accessible name 'To-do'. The page has no element with the role `img` for the logo, whose alt text is empty. The logo is not inside a link or a button, and pressing Tab from the top of the page focuses the 'New task' field first.

**Web: tab icon and files**
- **AC224 (R9):** The page links both icons and keeps its title.
  - Example: The document title is 'To-do'. The head has exactly two links with `rel="icon"`: one of type `image/svg+xml`, and one of type `image/png` with sizes `32x32`.
- **AC225 (R9, R10):** Each icon link returns a real image, not the HTML page.
  - Example: A request to the SVG link returns 200 with content type `image/svg+xml` and a body with the mark from AC214. A request to the PNG link returns 200 with content type `image/png` and a body that starts with the PNG signature. A link to a missing file, which the dev server answers with 200 and `text/html`, fails this test.
- **AC226 (R2, R9):** The PNG fallback is 32x32, shows the same mark and has transparent corners.
  - Example: The image is 32x32. Its four corner pixels are fully transparent, pixel (4, 16) is #2F5BEA and pixel (13, 22) is #FFFFFF.
- **AC227 (R10):** The logo and the icons come from the web app itself, and the logo is the same file as the SVG tab icon.
  - Example: The address of the logo `<img>` and of the SVG icon link are the same, and all three addresses have the host of the page. The existing test for AC161 passes without a change: no request goes to another host.

**Delivery and proof**
- **AC228 (R11):** Only the two app repos change, and no dependency is added.
  - Example: There is a PR for #22 in `relay-pilot` and one in `relay-pilot-ios`, and none with a code change in `relay-pilot-backend`. The `dependencies` and `devDependencies` in `relay-pilot/package.json` are the same as before, and `project.yml` has no new package or build script. Either PR can merge first.
- **AC229 (R12):** New tests name their AC, and the web suites pass in all browsers and sizes.
  - Example: Each new test title starts with an AC from this spec, such as 'AC219: …' on the web or `testAC215…` on iOS. `npx vitest run` passes, and `npx playwright test` passes on all 6 projects. The run attaches screenshots of the web header named `qa-AC219` (1280x800) and `qa-AC220` (375x667).
- **AC230 (R13):** The web test for AC212 allows the logo and nothing else new.
  - Example: With 'Buy milk' in 'Groceries', the test finds exactly one `<img>` on the page, inside the h1, and 0 `<svg>` in or before the title. Its button names, its delete step and its check for no undo or restore text are the same as before, and the PR lists it as the only changed test.
- **AC231 (R15):** Nothing that is out of scope is added.
  - Example: The web page has no `rel="manifest"` and no `rel="apple-touch-icon"` link. The AppIcon set has no dark or tinted version, and the `UILaunchScreen` entry in the iOS `Info.plist` is still empty.

## Assumptions

**Unanswered questions**
- None. Both blocking questions are answered: the design is attached, and the test for AC212 can change. The artifact link was not opened; the attached file is what counts.

**Conflicts and how they are settled**
- **AC212 from #21:** the PRD says no existing test needs to change, but the web test for AC212 fails on any logo. Following the answer, only its logo check changes. This also replaces the words 'without a logo' in the #21 spec (R29 and AC212). The #21 spec file itself is not edited.
- **Inline SVG or image file:** the design draws the logo as an inline SVG. The PRD asks for a file in the web app, so the logo is an `<img>` that loads the SVG file. It looks the same.
- **Boards without the logo:** several design boards show the page without a logo because they belong to earlier features. They are not followed on this point.
- **Phone width on the web:** the design has no web screen at 375 px. The values in AC220 come from the PRD and from the page's 24 px side padding in `relay-pilot/src/App.css`.
- **16 px mark:** the design shows the mark at 16 px only to show how it looks when small. No 16x16 file is made.

**Smaller choices**
- Suggested web file names are `favicon.svg` and `favicon-32.png` in a new `public` folder, which the web app does not have yet. The names may differ; the tests read them from the page's links.
- The SVG has no width or height of its own, so the page sets the logo to 40x40. Tests check the drawn pixels, because browsers report different natural sizes for such a file.
- The builder chooses the order of the two icon links so that browsers that can show the SVG use it. Playwright can't see the browser tab, so the tests check the links and files, and a person checks the tab itself.
- If the generated Xcode project does not already use the AppIcon set as the app icon, `project.yml` gets the one build setting that names it.
- The colour tolerance of 5 per channel allows for small differences in how browsers and image tools draw colours. The PRD gives no number.
- The pixel positions in AC213, AC217 and AC226 were worked out from the PRD's SVG. They lie clear of edges, so smoothing does not affect them.
- While the delete question is open, the logo is dimmed with the rest of the page, as the title is today.
- The iOS PNG can be checked by a unit test that reads it from the repo, as `RepoLayoutTests.swift` already does for other files.
- iOS shows its own version of the icon in dark and tinted mode. That look is not checked.
- AC216 and AC228 are manual or process checks. QA confirms them from the simulator and from the PRs.

## Smoke checklist
- [ ] iOS: install the app and go to the home screen. The blue icon with the white tick shows, with 'TodoApp' under it. Keep the screenshot for the QA report.
- [ ] iOS: search for 'TodoApp' on the iPhone and open the list of apps in Settings. The same icon shows in both.
- [ ] iOS: open the app. The screens look the same as before, with no logo and no new launch screen.
- [ ] Web: open the page in a wide window. The logo is left of 'To-do' and centred on it, and the add card is where it was before.
- [ ] Web: open the page at phone width. The logo and 'To-do' are on one line, and nothing scrolls sideways.
- [ ] Web: look at the browser tab in Chrome, Firefox and Safari. The mark shows next to 'To-do'. If an old or blank icon shows, try a private window first.
- [ ] Web: with a screen reader on, the page heading is read as 'To-do' only.
- [ ] Web: click the logo. Nothing happens.
- [ ] Web: edit a task, then open the delete question for a group with tasks. The logo stays in place both times.
- [ ] Compare the web logo, the tab icon and the iPhone icon side by side. They show the same tick and the same blue.
- [ ] Both PRs pass CI, the web PR lists AC212 as its only changed test, and `relay-pilot-backend` has no change.