#!/usr/bin/env python3
"""Pick an iPhone simulator from `xcrun simctl list devices available --json` (stdin).

Considers only iOS runtimes whose (major, minor) is <= the SDK's (the selected Xcode
cannot run newer ones); if none qualifies, falls back to the newest runtime with a warning.

Prints: <udid>\t<name>\t<runtime version>\t<deployment target>
"""
import argparse
import json
import re
import sys

RUNTIME_RE = re.compile(r"SimRuntime\.iOS-(\d+(?:-\d+)*)$")


def parse_version(text):
    return tuple(int(p) for p in text.split("."))


def major_minor(version):
    return (version + (0, 0))[:2]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sdk", required=True)
    ap.add_argument("--want", required=True)
    args = ap.parse_args()

    data = json.load(sys.stdin)
    candidates = []  # (runtime version tuple, runtime text, [devices])
    for key, devices in data.get("devices", {}).items():
        m = RUNTIME_RE.search(key)
        if not m:
            continue
        iphones = [
            d for d in devices
            if d.get("name", "").startswith("iPhone") and d.get("isAvailable", True)
        ]
        if iphones:
            text = m.group(1).replace("-", ".")
            candidates.append((parse_version(text), text, iphones))

    if not candidates:
        print("no available iPhone simulator on any iOS runtime", file=sys.stderr)
        return 1

    # The selected Xcode can only run runtimes up to its own SDK (major, minor).
    sdk_mm = major_minor(parse_version(args.sdk))
    runnable = [c for c in candidates if major_minor(c[0]) <= sdk_mm]
    if not runnable:
        newest = max(candidates, key=lambda c: c[0])[1]
        print(
            f"warning: no iOS runtime <= SDK {args.sdk}; falling back to newest runtime {newest}",
            file=sys.stderr,
        )
        runnable = candidates

    _, runtime, iphones = max(runnable, key=lambda c: c[0])
    iphones.sort(key=lambda d: d["name"])
    chosen = next((d for d in iphones if d["name"] == "iPhone 17"), iphones[0])
    target = min([args.want, args.sdk, runtime], key=parse_version)
    print("\t".join([chosen["udid"], chosen["name"], runtime, target]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
