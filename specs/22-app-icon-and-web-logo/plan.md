# Plan: app-icon-and-web-logo

- Status: approved
- Spec: `specs/app-icon-and-web-logo/spec.md`
- Branch: `feature/app-icon-and-web-logo`, one branch with this name in `relay-pilot` and one in `relay-pilot-ios`. Each slice is a PR stacked on its repo's branch; the branch merges to `main` when that repo's last slice is in. The two merges have no order (R11).

## Approach

| Option | How | Trade-off |
|---|---|---|
| **A. One slice per app, plain image files** | The web app gets a `public` folder with one SVG, used by both the logo and the tab icon, and a 32x32 PNG. The iOS app gets an asset catalog with one 1024x1024 PNG. Both PNGs are made once and committed. | Fewest fixed costs, and each slice can be shown working. The PNGs are not rebuilt if the mark changes, so tests check their pixels. |
| B. Split the web work: logo first, then tab icons | Two web PRs, one for the header and one for `index.html`. | Smaller PRs. But both use the same SVG file, and AC227 compares the two addresses, so it can only pass in the second slice. Not worth a second PR for this little code. |
| C. Import the SVG from `src`, or generate the PNGs in the build | Vite bundles the logo, and a script renders the PNGs. | Vite can inline or rename an imported SVG, so logo and tab icon could get different addresses (AC227). An image tool in the build is ruled out by R11. |

**Choice: A.** It is the smallest change that meets the spec, and one file in `public` gives the logo and the tab icon the same address without extra work.

**Effect on slices:**
- S1 is the web app, S2 is the iOS app. Neither uses anything from the other, because the spec holds the full SVG. They can be built at the same time and merge in any order.
- `relay-pilot-backend` has no slice, because the spec allows no code change there (R11, AC228).

**Design:** the look follows `To-do app design web and iOS (2).html`. Its screens can be read.
- Used from it: the boards 'Web: logo', 'iPhone: app icon' and 'Web: logo and tab icon'. Their square, tick path, colours and stroke match the spec.
- Not used: the inline SVG (R8 asks for an `<img>`), the 16 px sample, and the boards of earlier features that show the title without a logo.
- It has no 375 px web screen. That layout follows AC220.
- Where the design and the spec differ, the spec wins.

**Web design (S1):**
- New files: `public/favicon.svg` and `public/favicon-32.png`. The app has no `public` folder yet; Vite serves it from `/` by default.
- `App.tsx`: an `<img>` with `alt=""` and the address `/favicon.svg` goes inside the h1, before the text.
- `App.css`: the h1 becomes a flex row, centred vertically, with a 12px gap. The image is 40x40 and does not shrink. The line height is already 40px, so nothing below moves. The h1 stays 720 wide, which AC147 needs.
- `index.html`: two `rel="icon"` links. Suggested order: PNG first, SVG last, because the HTML standard prefers the last of equally suitable icons.
- New browser tests go in their own file, for example `e2e/logo.spec.ts`. They set the viewport named in the AC, as the AC147 test does, because every test runs in all 6 projects.
- Pixels are read without a new dependency: load the screenshot or the PNG into a canvas in the test page.
- Playwright's 'Desktop Safari' profile draws 2 device pixels per CSS pixel. The pixel test for AC213 must allow for that, for example with `scale: 'css'`.
- While the delete question is open, `<main>` is `inert`, so role queries may not find the title. The AC221 test finds the logo by selector.

**iOS design (S2):**
- New folder `TodoApp/Assets.xcassets` with one `AppIcon.appiconset`: one `Contents.json` that lists one universal 1024x1024 image for iOS, and the PNG. `project.yml` already takes everything in `TodoApp` as a source.
- The PNG is drawn with square corners (corner radius 0), as on the design's app icon board. With the SVG's radius of 230, the corners would be transparent or have the wrong colour. iOS rounds the icon itself.
- The PNG is saved in sRGB without an alpha channel. Many tools add an alpha channel even when every pixel is solid, so check the file before committing it.
- `Info.plist` does not change. The build adds the `CFBundleIcons` entry when the target names the icon set.
- First check whether the generated project already names `AppIcon` as its icon. Only if it does not, `project.yml` gets `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`. This was not checked while planning.
- Unit tests in `TodoAppTests` cover AC215, AC217 and AC218. They read the PNG and `Contents.json` from the repo through `RepoRoot`, as `RepoLayoutTests.swift` does.
- AC216 gets no UI test. QA takes the home screen screenshot on a Mac.

**Clash recorded (not resolved silently): ACs that cover both apps**
- Every AC must sit in exactly one slice and every slice changes one repo, so shared ACs cannot be split. The #21 plan had the same clash; this plan handles it the same way.
- AC228, AC229 and AC231 are listed under S1 for tracing. **S2 must also build and prove their iOS side, with the same AC numbers:**
  - AC228: `project.yml` has no new package or build script.
  - AC229: every new iOS test is named `testAC<n>...` with an AC from this spec.
  - AC231: a unit test checks that the AppIcon set has no dark or tinted version and that `UILaunchScreen` is still empty.
- A shared AC passes only when both apps are done. AC228 can only be confirmed when both PRs exist.

**Existing tests that change:**
- **S1:** only AC212 in `e2e/delete.spec.ts`, and only its logo check: exactly one `<img>` on the page, inside the h1. The `<svg>` check, button names, delete step and undo check stay. The PR lists it as the only changed test (AC230).
- **S2:** none.
- If any other existing test fails, the code is wrong, not the test (R13).

**Risks:**
- The dev server answers a missing file with 200 and the HTML page, so a wrong icon path looks fine. AC225 checks content type and body for this reason.
- A dev server that was already running may not see the new `public` folder. Restart it before running Playwright locally.
- Playwright cannot see the browser tab. A person checks it in Chrome, Firefox and Safari with the smoke checklist. Browsers keep old tab icons, so use a private window.
- iOS CI runs unit tests only. The existing UI tests (AC218) and the home screen screenshot (AC216) need a run on a Mac.
- The simulator can keep an old icon. Delete the app before installing it for the AC216 screenshot.

## Slices

### S1: Recognise the web app by its logo and browser tab icon
- ACs: AC213, AC214, AC219, AC220, AC221, AC222, AC223, AC224, AC225, AC226, AC227, AC228, AC229, AC230, AC231
- Repo: mamreezaa/relay-pilot
- Design: To-do app design web and iOS (2).html
- Depends on: none
- Why here: risk. It has no dependency, and it holds most of the unknowns: pixel checks in three browsers, icon files served by the dev server, and a signed-off test that changes. Logo and tab icon stay together because they are the same file (AC227).
- Size: M (~350 lines: SVG and PNG file, `index.html`, a small change in `App.tsx` and `App.css`, a new Playwright file, the AC212 logo check, a short README note)

### S2: Recognise the iPhone app by its icon on the home screen
- ACs: AC215, AC216, AC217, AC218
- Repo: mamreezaa/relay-pilot-ios
- Design: To-do app design web and iOS (2).html
- Depends on: none
- Why here: value, among slices without dependencies. It replaces the blank placeholder. It needs nothing from S1, so it can be built at the same time; it is second only because S1 has more unknowns. It also carries the iOS side of AC228, AC229 and AC231 named in the Approach.
- Size: S (~150 lines: asset catalog with one PNG, at most one build setting in `project.yml`, unit tests for the icon name, the image, the app name and the scope, a short README note)
