# Q1-1: fix(qa) AC2 — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give AC2 ("The backend PR is merged before the iOS PR") a named, passing test and a checker QA can run against GitHub.

**Spec:** `specs/8-todo-api-and-ios-app/spec.md` (R2, AC2). QA fix round 1; not a slice of `plan.md`.

**QA finding:** `AC2: no test`.

**Architecture:** AC2 is a process AC: its proof is two GitHub merge times, which no unit test can read at build time. The repo gets a small, dependency-free checker `ci/check_merge_order.py` that reads the `gh pr list/view --json number,state,mergedAt` output for the backend and iOS PRs and exits 0 only when the order satisfies AC2. `ci/test_check_merge_order.py` (stdlib `unittest`, Python 3.9-compatible) pins the rules with tests named `test_AC2_…`. `ci/test.sh` runs those tests next to the existing picker tests, so CI runs them on every PR. The README documents the QA command.

**Tech Stack:** Python 3.9+ stdlib only (local host has 3.9.6), bash.

## Global Constraints

- R2: backend first, then iOS.
- AC2 example: the `relay-pilot-backend` PR for #8 shows an earlier merge time than the `relay-pilot-ios` PR for #8.
- Test names carry the AC ID (`test_AC2_…`), matching the existing `test_AC35_…` style in `ci/test_pick_simulator.py`.
- No network access in tests; no new dependencies; must run on Python 3.9 (`datetime.fromisoformat` there does not accept a trailing `Z`).
- Do not touch app code, Swift tests or `project.yml`.

## Task 1: AC2 merge-order checker and its tests

**Files:**
- Create: `ci/check_merge_order.py`
- Create: `ci/test_check_merge_order.py`
- Modify: `ci/test.sh` (run the new tests right after `python3 ci/test_pick_simulator.py`, with a `+ python3 ci/test_check_merge_order.py` echo)
- Modify: `README.md` (short "Merge order (AC2)" section with the QA command)

**Checker contract** — `python3 ci/check_merge_order.py BACKEND_JSON IOS_JSON`:
- Each argument is a path to a file holding `gh` JSON: either one PR object or a list of PR objects (from `gh pr list --json`), each with `number`, `state`, `mergedAt` (ISO-8601, e.g. `2026-12-07T16:16:48Z`, or `null`/`""`).
- Pick the PR for each repo: from a list, the merged PR (state `MERGED`); if none is merged, the first entry. An empty list → fail `no <repo> PR found`.
- Backend not merged → fail `backend PR #<n> is not merged`.
- iOS merged → pass only if backend `mergedAt` < iOS `mergedAt` (strictly). Equal or later → fail naming both times.
- iOS open (not merged) → pass with a note that the backend merged first and the iOS PR is still open (any later merge keeps the order).
- iOS closed without merge → fail `ios PR #<n> was closed without merging`.
- Unreadable file, bad JSON, missing/unparseable `mergedAt` on a merged PR → fail with a clear message (exit 2 for usage/input errors, exit 1 for order failures), never a traceback.
- On pass print `AC2 OK: backend #<n> merged <t> before ios #<m> <merged <t>|still open>`; on fail print `AC2 FAIL: <reason>` to stderr.
- Expose a pure function `check(backend, ios) -> (ok: bool, message: str)` taking the parsed JSON, so tests need no files.

**Tests** (`ci/test_check_merge_order.py`, each name starts `test_AC2_`): backend merged before iOS → pass (also via the CLI on temp files, checking exit 0 and the `AC2 OK` line); iOS merged first → fail; equal times → fail; backend open → fail; iOS open, backend merged → pass; iOS closed unmerged → fail; list input picks the merged entry; empty list → fail; `Z` and `+00:00` offsets compare correctly (e.g. `2026-12-09T10:00:00+04:00` is before `2026-12-09T07:00:00Z`); bad JSON file → exit 2 with no traceback.

- [ ] Write the failing tests; run `python3 ci/test_check_merge_order.py` and see them fail.
- [ ] Implement `ci/check_merge_order.py`; run the tests until they pass.
- [ ] Wire into `ci/test.sh`; run `bash -n ci/test.sh`.
- [ ] README section; commit.

## Verification commands (sandbox: no simulator)

- `python3 ci/test_check_merge_order.py -v` → all `test_AC2_…` OK.
- `python3 ci/test_pick_simulator.py` → still OK.
- `bash -n ci/test.sh`.
- `grep -rn "def test_AC2_" ci/`.
