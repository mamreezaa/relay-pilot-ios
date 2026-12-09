# relay-pilot-ios

A SwiftUI iPhone to-do app for the Relay pilot, built by Relay's dev agent. This slice is the walking skeleton: on launch it fetches `GET /todos` from the backend and shows the tasks (open and done), an empty state, or "Can't reach the server". The issue and the spec wiki live on `mamreezaa/relay-pilot`.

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

1. selects the newest `/Applications/Xcode_<version>.app`, if any;
2. runs `python3 ci/test_pick_simulator.py`;
3. installs XcodeGen with Homebrew if missing, then runs `xcodegen generate`;
4. picks an available iPhone simulator at run time (`ci/pick_simulator.py`): iPhone 17 on the newest iOS runtime if installed, else the first iPhone by name;
5. if the runner's SDK or runtime is older than iOS 27.2, builds with `IPHONEOS_DEPLOYMENT_TARGET` set to the lowest of 27.2, the SDK version and the runtime version (CI-only override; `project.yml` stays at 27.2);
6. runs `xcodebuild test ... -only-testing:TodoAppTests`.

### UI tests (on a Mac)

The UI tests use an in-process stub server and run on a Mac with the simulator:

```sh
xcodebuild test -project TodoApp.xcodeproj -scheme TodoApp \
  -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' \
  -only-testing:TodoAppUITests
```

Each UI test keeps a screenshot, which you can find in the resulting `.xcresult` bundle.
