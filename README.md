# relay-pilot-ios

A SwiftUI iPhone to-do app for the Relay pilot, built by Relay's dev agent. The app fetches `GET /todos` and `GET /groups` at launch and shows the tasks (open and done): ungrouped tasks first, then each group as a heading with its tasks under it (a group without tasks says "No tasks in this group."), an empty state when there are no tasks and no groups, or "Can't reach the server" when either fetch fails. You can add a task with the text field and Add button, filter the list with the search field below it (case-insensitive, in memory only), and tap an open row to complete it (a repeat tap while a request is in flight is ignored). If a launch fetch, Add or Complete fails, "Can't reach the server" replaces the screen until the next launch. The issue and the spec wiki live on `mamreezaa/relay-pilot`.

## Prerequisites

- Xcode with the iOS 27.2 SDK
- XcodeGen: `brew install xcodegen`

## Generate the project

The Xcode project is generated from `project.yml` and is not committed:

```sh
xcodegen generate
open TodoApp.xcodeproj
```

## Run against a local backend

1. In the `relay-pilot-backend` repo, run `go run .`. It listens on port 8090 (`PORT` overrides).
2. Run the `TodoApp` scheme on the iPhone 17 simulator.

The app calls `http://localhost:8090` by default. To use another URL, set the `API_BASE_URL` environment variable in the scheme (Edit Scheme, Run, Arguments, Environment Variables). An empty or non-http(s) value is ignored.

## Tests

The build agent cannot run the iOS Simulator (sandbox), so CI runs only the unit tests (`TodoAppTests`). `.github/workflows/ci.yml` runs `bash ci/test.sh` on `macos-latest` for every pull request. The script:

1. selects the newest `/Applications/Xcode_<version>.app`, if any, and prints `xcodebuild -version`;
2. runs `python3 ci/test_pick_simulator.py` and `python3 ci/test_check_merge_order.py`;
3. installs XcodeGen with Homebrew if missing;
4. picks an available iPhone simulator at run time (`ci/pick_simulator.py`): only iOS runtimes whose version (major.minor) is not newer than the selected Xcode's simulator SDK count (if none does, it falls back to the newest runtime and warns); on the newest of those, iPhone 17 if installed, else the first iPhone by name;
5. generates the project. If the runner's SDK or runtime is older than iOS 27.2, the deployment target becomes the lowest of 27.2, the SDK version and the runtime version: the script writes a git-ignored `.ci-project.yml` that includes `project.yml` and overrides `options.deploymentTarget.iOS`, runs `xcodegen generate --spec .ci-project.yml` and deletes the file on exit, and also passes `IPHONEOS_DEPLOYMENT_TARGET` to `xcodebuild` (CI-only override; `project.yml` stays at 27.2). Otherwise it runs plain `xcodegen generate`;
6. prints `xcodebuild -showdestinations` for diagnosis;
7. runs `xcodebuild test ... -destination 'platform=iOS Simulator,id=<udid>' -only-testing:TodoAppTests`.

### Merge order (AC2)

AC2 says the backend PR is merged before the iOS PR. That is a process fact, so QA checks it against GitHub with `ci/check_merge_order.py` (Python 3, stdlib only). It exits 0 when the backend merged first (an iOS PR that is still open also passes), 2 when a file can't be read or isn't JSON, and 1 for any other problem (wrong order, an unmerged backend PR, bad PR data):

```sh
gh pr list --repo mamreezaa/relay-pilot-backend --head feature/8-todo-api-and-ios-app --state all --json number,state,mergedAt > backend.json
gh pr list --repo mamreezaa/relay-pilot-ios --head feature/8-todo-api-and-ios-app --state all --json number,state,mergedAt > ios.json
python3 ci/check_merge_order.py backend.json ios.json
```

The rules are pinned by `ci/test_check_merge_order.py` (the `test_AC2_` tests), which `ci/test.sh` runs.

### UI tests (on a Mac)

The UI tests use an in-process stub server and run on a Mac with the simulator:

```sh
xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' \
  -only-testing:TodoAppUITests
```

The run must end with `** TEST SUCCEEDED **`. It covers AC22 to AC33, AC37 and the search ACs AC41 to AC43, AC45, AC47 to AC51, AC53 and AC56 to AC59, and the group ACs AC70, AC71, AC73 to AC78, AC94 and AC95 (AC44 and AC61 are unit tests). Each UI test keeps a screenshot, which you can find in the resulting `.xcresult` bundle.
