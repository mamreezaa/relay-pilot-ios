# relay-pilot-ios

A SwiftUI iPhone to-do app for the Relay pilot, built by Relay's dev agent. The app fetches `GET /todos` and `GET /groups` at launch and shows the tasks (open and done): ungrouped tasks first, then each group as a heading with its tasks under it (a group without tasks says "No tasks in this group."), an empty state when there are no tasks and no groups, or "Can't reach the server" when either fetch fails. You can add a task with the text field and Add button, and tap an open row to complete it (a repeat tap while a request is in flight is ignored). The Group picker next to the task field chooses the group for new tasks. It lists "No group" first, then every group, oldest first. It starts on "No group" and keeps your choice until the next launch.

The New group row is below the add-task row. Type a name and tap Create group: the new group appears below the others once the server has saved it. The app trims the name and checks it before sending anything. An empty name does nothing. A name over 50 characters shows "Group name must be 1-50 characters". A name already in use (ignoring case) shows "A group with this name already exists". If the server rejects a task or a group name, its own message shows under that field. In all these error cases your text stays.

Every task, open or done, and every group heading has a pencil at the right edge. Tap it to change the task title or the group name in place. The text becomes a field with the text selected, followed by × (Cancel) and Save. Save or Return saves the text without the spaces around it, and × keeps the old text. The new text shows once the server has saved it. The task or group keeps its place, a task also keeps its group and done state, and the Group picker and the search use the new text at once. While the app waits for the server, the field, ×, Save and the pencils do nothing. If the text has not changed, the field closes and nothing is sent. You can't save an empty text. Only one item can be edited at a time: tapping another pencil drops the text you have not saved.

A new group name gets the same checks and messages as in the New group row. Changing only upper and lower case, such as "groceries" to "Groceries", is allowed. The server checks the length of a task title. If the app or the server rejects the text, the message shows under the field and your text stays. The message hides when you change the text.

The search field is below the New group row, directly above the list. It filters the list by task title (case-insensitive, in memory only). If a launch fetch fails, or Add, Create group, Complete or Save fails for any reason other than such a rejection, "Can't reach the server" replaces the screen until the next launch.

Once the lists have loaded, the screen starts with the title "To-do". The app always has a light look, also in dark mode, and its text grows with the system text size. The font, Inter, is part of the app. Its licence is next to the font files in `TodoApp/Fonts`.

The issue and the spec wiki live on `mamreezaa/relay-pilot`.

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

### Merge order (AC2, AC104, AC163)

AC2 (to-do list, #8), AC104 (groups, #13) and AC163 (edit and new look, #17) say the backend PR is merged before the iOS PR. That is a process fact, so QA checks it against GitHub with `ci/check_merge_order.py` (Python 3, stdlib only). It exits 0 when the backend merged first (an iOS PR that is still open also passes), 2 when a file can't be read or isn't JSON, and 1 for any other problem (wrong order, an unmerged backend PR, bad PR data). Its output always says `AC2`, also for AC104 and AC163.

For AC2:

```sh
gh pr list --repo mamreezaa/relay-pilot-backend --head feature/8-todo-api-and-ios-app --state all --json number,state,mergedAt > backend.json
gh pr list --repo mamreezaa/relay-pilot-ios --head feature/8-todo-api-and-ios-app --state all --json number,state,mergedAt > ios.json
python3 ci/check_merge_order.py backend.json ios.json
```

For AC104:

```sh
gh pr list --repo mamreezaa/relay-pilot-backend --head feature/13-todo-groups --state all --json number,state,mergedAt > backend.json
gh pr list --repo mamreezaa/relay-pilot-ios --head feature/13-todo-groups --state all --json number,state,mergedAt > ios.json
python3 ci/check_merge_order.py backend.json ios.json
```

For AC163:

```sh
gh pr list --repo mamreezaa/relay-pilot-backend --head feature/17-edit-tasks-and-groups --state all --json number,state,mergedAt > backend.json
gh pr list --repo mamreezaa/relay-pilot-ios --head feature/17-edit-tasks-and-groups --state all --json number,state,mergedAt > ios.json
python3 ci/check_merge_order.py backend.json ios.json
```

The rules are pinned by `ci/test_check_merge_order.py` (the `test_AC2_`, `test_AC104_` and `test_AC163_` tests), which `ci/test.sh` runs.

### UI tests (on a Mac)

The UI tests use an in-process stub server and run on a Mac with the simulator:

```sh
xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' \
  -only-testing:TodoAppUITests
```

The run must end with `** TEST SUCCEEDED **`. It covers AC22 to AC33, AC37, the search ACs AC41 to AC43, AC45, AC47 to AC51, AC53 and AC56 to AC59, the group ACs AC62 to AC71, AC73 to AC79, AC94 to AC100, AC102 and AC108, the edit ACs AC109 to AC115, AC117 to AC119, AC121 to AC124, AC140 to AC142, AC144 to AC146 and AC166, and the look ACs AC155 to AC160 and AC162 (AC44, AC61, AC143 and AC161 are unit tests). Each UI test keeps a screenshot, which you can find in the resulting `.xcresult` bundle.
