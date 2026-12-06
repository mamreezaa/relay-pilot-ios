# relay-pilot-ios

iOS app for the Relay pilot (to-do list). Built by Relay's dev agent.
The issue and the spec wiki live on `mamreezaa/relay-pilot`.

The agent can't run the iOS Simulator locally (sandbox), so tests run in CI only.
CI (`.github/workflows/ci.yml`) runs on macOS for every pull request:
- `ci/test.sh` if it exists (use it for an Xcode project: `xcodebuild test ...`);
- else `swift test` if there is a `Package.swift`;
- else it passes with "no tests yet".
