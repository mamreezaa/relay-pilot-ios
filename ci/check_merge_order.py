#!/usr/bin/env python3
"""Check AC2 of #8: the backend PR is merged before the iOS PR.

AC104 of #13 and AC163 of #17 ask for the same order. The output says AC2 for them too.

Usage: check_merge_order.py BACKEND_JSON IOS_JSON

Each file holds `gh pr list/view --json number,state,mergedAt` output: one PR object or
a list of them. Exit 0 when the order satisfies AC2; 2 on a usage error or when a file
can't be read or isn't JSON; 1 (AC2 FAIL) for any other problem, including a wrong order
or bad PR data such as a missing mergedAt.
"""
import json
import sys
from datetime import datetime, timezone


class InputError(Exception):
    pass


def parse_time(text):
    """Parse an ISO-8601 timestamp (a trailing Z is allowed on Python 3.9) to aware UTC."""
    if not isinstance(text, str) or not text.strip():
        raise ValueError("empty")
    text = text.strip()
    if text.endswith(("Z", "z")):
        text = text[:-1] + "+00:00"
    when = datetime.fromisoformat(text)
    if when.tzinfo is None:
        when = when.replace(tzinfo=timezone.utc)
    return when.astimezone(timezone.utc)


def pick(data, repo):
    """Return the PR object for a repo: the merged one if present, else the first."""
    if isinstance(data, dict):
        return data
    if isinstance(data, list):
        prs = [p for p in data if isinstance(p, dict)]
        if not prs:
            raise InputError(f"no {repo} PR found")
        return next((p for p in prs if p.get("state") == "MERGED"), prs[0])
    raise InputError(f"{repo} JSON must be a PR object or a list of PR objects")


def merged_time(pr, repo):
    try:
        return parse_time(pr.get("mergedAt"))
    except (ValueError, TypeError):
        raise InputError(
            f"{repo} PR #{pr.get('number')} is merged but has a missing or invalid "
            f"mergedAt: {pr.get('mergedAt')!r}"
        )


def check(backend, ios):
    """Return (ok, message) for parsed gh JSON of the backend and iOS PRs."""
    try:
        b = pick(backend, "backend")
        i = pick(ios, "ios")
        if b.get("state") != "MERGED":
            return False, f"backend PR #{b.get('number')} is not merged"
        b_time = merged_time(b, "backend")
        b_text = b.get("mergedAt")

        if i.get("state") == "MERGED":
            i_time = merged_time(i, "ios")
            i_text = i.get("mergedAt")
            if b_time < i_time:
                return True, (
                    f"backend #{b.get('number')} merged {b_text} before "
                    f"ios #{i.get('number')} merged {i_text}"
                )
            return False, (
                f"backend PR #{b.get('number')} merged {b_text}, which is not before "
                f"ios PR #{i.get('number')} merged {i_text}"
            )
        if i.get("state") == "CLOSED":
            return False, f"ios PR #{i.get('number')} was closed without merging"
        return True, (
            f"backend #{b.get('number')} merged {b_text} before "
            f"ios #{i.get('number')} still open (backend merged first; "
            f"any later iOS merge keeps the order)"
        )
    except InputError as exc:
        return False, str(exc)


def load(path):
    try:
        with open(path) as fh:
            return json.load(fh)
    except OSError as exc:
        raise InputError(f"cannot read {path}: {exc.strerror or exc}")
    except ValueError as exc:
        raise InputError(f"{path} is not valid JSON: {exc}")


def main(argv):
    if len(argv) != 3:
        print("usage: check_merge_order.py BACKEND_JSON IOS_JSON", file=sys.stderr)
        return 2
    try:
        backend = load(argv[1])
        ios = load(argv[2])
    except InputError as exc:
        print(f"AC2 error: {exc}", file=sys.stderr)
        return 2
    ok, message = check(backend, ios)
    if ok:
        print(f"AC2 OK: {message}")
        return 0
    print(f"AC2 FAIL: {message}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
