#!/usr/bin/env bash
# CI entry point: unit tests only, on an iPhone simulator picked at run time.
set -euo pipefail
cd "$(dirname "$0")/.."

WANT_TARGET="27.2"

# 1. Newest installed Xcode_<digits.dots>.app (skips beta etc.)
XCODE=$(python3 - <<'PY'
import glob, re
best = None
for p in glob.glob("/Applications/Xcode_*.app"):
    m = re.fullmatch(r"/Applications/Xcode_(\d+(?:\.\d+)*)\.app", p)
    if m:
        v = tuple(int(x) for x in m.group(1).split("."))
        if best is None or v > best[0]:
            best = (v, p)
print(best[1] if best else "")
PY
)
if [ -n "$XCODE" ]; then
  export DEVELOPER_DIR="$XCODE/Contents/Developer"
  echo "+ DEVELOPER_DIR=$DEVELOPER_DIR"
fi

echo "+ xcodebuild -version"
xcodebuild -version

# 2. Python unit tests (picker, AC2 merge order)
echo "+ python3 ci/test_pick_simulator.py"
python3 ci/test_pick_simulator.py
echo "+ python3 ci/test_check_merge_order.py"
python3 ci/test_check_merge_order.py

# 3. XcodeGen
if ! command -v xcodegen >/dev/null 2>&1; then
  echo "+ brew install xcodegen"
  brew install xcodegen
fi

# 4. Pick the simulator (newest iOS runtime not newer than the selected Xcode's SDK)
SDK=$(xcrun --sdk iphonesimulator --show-sdk-version)
echo "+ iphonesimulator SDK $SDK"
PICK=$(xcrun simctl list devices available --json | python3 ci/pick_simulator.py --sdk "$SDK" --want "$WANT_TARGET")
IFS=$'\t' read -r UDID NAME RUNTIME TARGET <<< "$PICK"
echo "+ simulator: $NAME ($UDID) iOS $RUNTIME"

# 5. Generate the project. If the runner is older than iOS 27.2, bake the CI deployment
#    target into the generated project via a git-ignored spec that includes project.yml.
OVERRIDE=()
if [ "$TARGET" != "$WANT_TARGET" ]; then
  echo "+ IPHONEOS_DEPLOYMENT_TARGET=$TARGET (overriding $WANT_TARGET for this CI run)"
  OVERRIDE=("IPHONEOS_DEPLOYMENT_TARGET=$TARGET")
  trap 'rm -f .ci-project.yml' EXIT
  printf 'include: [project.yml]\noptions:\n  deploymentTarget:\n    iOS: "%s"\n' "$TARGET" > .ci-project.yml
  echo "+ xcodegen generate --spec .ci-project.yml"
  xcodegen generate --spec .ci-project.yml
else
  echo "+ xcodegen generate"
  xcodegen generate
fi

DESTINATION="platform=iOS Simulator,id=$UDID"

# 6. Diagnostics: what xcodebuild considers eligible
echo "+ xcodebuild -showdestinations"
xcodebuild -showdestinations \
  -project TodoApp.xcodeproj \
  -scheme TodoApp \
  ${OVERRIDE[@]+"${OVERRIDE[@]}"} || true

# 7. Unit tests only
echo "+ xcodebuild test -only-testing:TodoAppTests on $DESTINATION"
xcodebuild test \
  -project TodoApp.xcodeproj \
  -scheme TodoApp \
  -destination "$DESTINATION" \
  -only-testing:TodoAppTests \
  CODE_SIGNING_ALLOWED=NO \
  ${OVERRIDE[@]+"${OVERRIDE[@]}"}
