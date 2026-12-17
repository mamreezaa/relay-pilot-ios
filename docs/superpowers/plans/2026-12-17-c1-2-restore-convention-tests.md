# C1-2: Restore three signed-off convention tests — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Only the signed-off tests that the spec lists differ from before #17 (R29, AC165).

**Architecture:** The bodies of two AC106 tests and one AC107 test in `TestConventionTests.swift` go back to their text in commit `d16024f` (the state before S4 and S5). The shared helpers stay, for the new AC164 and AC165 tests only. A new AC165 test fails when one of the three calls a shared helper again.

**Tech Stack:** Swift 6, XCTest, XcodeGen.

**Spec:** `specs/17-edit-tasks-and-groups/spec.md` (check fix slice, not in `plan.md`)

## Global Constraints

- R29: "In signed-off tests, only the expectations that the pencil or the restyle makes impossible are updated. Each test keeps its AC ID and its other checks, and every changed test is listed in this spec and in the PR."
- AC165: "Only the signed-off tests listed under Assumptions change, and each keeps its AC ID."
- Change only `TodoAppTests/TestConventionTests.swift`. No app code, no `specs/`, no `ci/`.
- Do not change any other existing test.
- Never push, never switch branches. Never commit `tmp/`.

## Review Focus

None open: the change is in test code only and its one failure mode (a signed-off test moves to a shared helper again) has a test in Task 1.

### Task 1: Restore the three tests and guard them

**Files:**
- Modify: `TodoAppTests/TestConventionTests.swift`

**Interfaces:**
- Consumes: `Self.testBody(_ name: String, in text: String) -> String?`, `read(_:)`, `RepoRoot.url` (all exist).
- Produces: nothing for other tasks.

- [ ] **Step 1: Write the failing test** `testAC165SignedOffConventionTestsKeepTheirOwnChecks`, after `testAC165ChangedSignedOffTestsKeepTheirNames`. It reads `TodoAppTests/TestConventionTests.swift`. For each of `testAC106EveryGroupACHasANamedTest`, `testAC106GroupUITestsUseNewACNumbersAndKeepScreenshots` and `testAC107ChangedSignedOffTestsKeepTheirNames` it unwraps `testBody` and asserts that the body:
  - contains `XCTAssert`;
  - contains none of `assertNamedTests(`, `assertUITestConvention(`, `assertDeclared(`.

  Each failure message names the test and, for a helper, the helper.

- [ ] **Step 2: Run it and see it fail**, for all three tests.

```bash
xcodegen generate
xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath ./tmp/dd -only-testing:TodoAppTests/TestConventionTests CODE_SIGNING_ALLOWED=NO
```

- [ ] **Step 3: Restore the three test functions** exactly, byte for byte, from `git show d16024f:TodoAppTests/TestConventionTests.swift`. Do not retype them. Keep the helpers, `testBody` and the AC164 and AC165 tests as they are.

- [ ] **Step 4: Run the same command**: all of `TestConventionTests` passes. Then run `-only-testing:TodoAppTests` once: all pass. `git diff d16024f -- TodoAppTests/TestConventionTests.swift` shows no hunk inside the three tests.

- [ ] **Step 5: Commit** the one file: `fix(check): restore three signed-off convention tests`
