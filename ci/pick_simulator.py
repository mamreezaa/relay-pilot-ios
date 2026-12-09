#!/usr/bin/env python3
"""Pick an iPhone simulator from `xcrun simctl list devices available --json` (stdin).

Prints: <udid>\t<name>\t<runtime version>\t<deployment target>
"""
import argparse
import json
import re
import sys

RUNTIME_RE = re.compile(r"SimRuntime\.iOS-(\d+(?:-\d+)*)$")


def parse_version(text):
    return tuple(int(p) for p in text.split("."))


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

    _, runtime, iphones = max(candidates, key=lambda c: c[0])
    iphones.sort(key=lambda d: d["name"])
    chosen = next((d for d in iphones if d["name"] == "iPhone 17"), iphones[0])
    target = min([args.want, args.sdk, runtime], key=parse_version)
    print("\t".join([chosen["udid"], chosen["name"], runtime, target]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
