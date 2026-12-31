#!/usr/bin/env python3
"""Per-commit gate: a change to an iOS screen brings its Android counterpart along, or says why not.

Why: Android ends 1:1 with iOS in this fork, and over and over an iOS change shipped while the Android twin was
forgotten, found weeks later by a tester. `test_android_ios_parity.py` checks the INVENTORY (every iOS screen
has a counterpart); this checks each CHANGE. It reads `docs/fork/android/screen-map.json`, which groups iOS
screen files with their Android files.

A commit that changes a file in a group's `ios` globs passes when it also changes a file in that group's
`android` globs, or when its message carries one of these lines:

    Android: <why there is nothing to do on Android>
    Android-follow-up: <what Android still needs>

Follow-ups are debt. A later commit settles one with `Android-closes: <sha of the follow-up commit>`.
`--debt` lists the open ones since the last release tag; `--debt --strict` fails while any is open, and a
release is cut only when it passes.

A commit that was made without its line and cannot be changed any more (others build on it) is answered by a later
commit of the same range, by name and with the reason; it answers for that one commit and never for itself:

    Android-for: <sha, at least 7 characters> <why there is nothing to do on Android>

`--claims` lists every "Android:" line since the last release tag with the iOS files of its commit, to be read
before a release. Such a line is somebody's judgement and nothing checks it here: a text missing on Android is a
question, not an answer, so look at what Android shows in that state. `check_screen_texts.py` compares the texts
themselves and no line in a message silences it.

Limits, said here so the person holding a failure can tell whose it is: the gate sees file paths only, so it
cannot tell whether the Android file got the SAME change, and it knows only the files the map names (a new
iOS screen outside every group is refused by the commit hook; `--unmapped` lists the older ones). Merge commits are not checked; their
parents are. One exception: a commit somebody else wrote, merged from their pull request as submitted, cannot get
a line of ours, so the merge that brings it in may carry it. Commits committed before the map's `enforced_from` are not checked.

Usage:
    check_platform_parity.py --commit-msg FILE    # commit-msg hook: staged files + the message
    check_platform_parity.py --range A..B         # CI: every non-merge commit in the range
    check_platform_parity.py --debt [--since REF] [--tip REF] [--strict]
    check_platform_parity.py --claims [--since REF]
    check_platform_parity.py --check-map          # every glob matches a tracked file
    check_platform_parity.py --unmapped           # iOS screen files in no group
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MAP_PATH = ROOT / "docs/fork/android/screen-map.json"
IOS_SCREEN_ROOTS = ("StrandiOS/Forge/", "Strand/Screens/")

#: Commits of the fork itself; everybody else's come in through a merged pull request (AGENT_RULES, Commit identity).
OWN_EMAIL = "176692557+DX23876@users.noreply.github.com"

TRAILER_RE = re.compile(r"^\s*(android|android-follow-up|android-closes|android-for)\s*:\s*(\S.*)$", re.IGNORECASE)


def glob_to_regex(pattern: str) -> re.Pattern[str]:
    """'**' crosses folders, '*' and '?' stay inside one path segment."""
    out = []
    i = 0
    while i < len(pattern):
        if pattern.startswith("**", i):
            out.append(".*")
            i += 2
        elif pattern[i] == "*":
            out.append("[^/]*")
            i += 1
        elif pattern[i] == "?":
            out.append("[^/]")
            i += 1
        else:
            out.append(re.escape(pattern[i]))
            i += 1
    return re.compile("".join(out) + r"\Z")


def load_map(path: Path = MAP_PATH) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    for name, group in data["groups"].items():
        group["_ios"] = [glob_to_regex(g) for g in group["ios"]]
        group["_android"] = [glob_to_regex(g) for g in group["android"]]
    return data


def _matches(path: str, regexes) -> bool:
    return any(r.match(path) for r in regexes)


def groups_touched(files, screen_map: dict, side: str) -> set[str]:
    key = "_ios" if side == "ios" else "_android"
    return {name for name, g in screen_map["groups"].items() if any(_matches(f, g[key]) for f in files)}


def trailers(message: str) -> dict[str, list[str]]:
    found: dict[str, list[str]] = {"android": [], "android-follow-up": [], "android-closes": [], "android-for": []}
    for line in message.splitlines():
        if line.startswith("#"):
            continue
        m = TRAILER_RE.match(line)
        if m:
            found[m.group(1).lower()].append(m.group(2).strip())
    return found


def evaluate(files, message: str, screen_map: dict) -> list[str]:
    """Groups whose iOS side changed with neither an Android change nor an explaining line."""
    t = trailers(message)
    if t["android"] or t["android-follow-up"]:
        return []
    ios = groups_touched(files, screen_map, "ios")
    android = groups_touched(files, screen_map, "android")
    return sorted(name for name in ios - android if not screen_map["groups"][name].get("iphone_only"))


def failure_text(missing: list[str], screen_map: dict, where: str) -> str:
    lines = [f"platform parity: {where} changes iOS screens without their Android side:"]
    for name in missing:
        android = ", ".join(screen_map["groups"][name]["android"])
        lines.append(f"  - {name}: Android files are {android}")
    lines += [
        "",
        "Change the Android side in the same commit, or add one line to the message:",
        "  Android: <why Android needs nothing>",
        "  Android-follow-up: <what Android still needs>   (listed by --debt, must be closed before a release)",
        "",
        "This gate sees file paths only (docs/fork/android/screen-map.json); it cannot judge whether the",
        "Android file carries the same change. A wrong map entry is fixed in that file, not by bypassing.",
    ]
    return "\n".join(lines)


def git(*args: str) -> str:
    return subprocess.run(["git", *args], cwd=ROOT, check=True, capture_output=True, text=True).stdout


def _enforced_from(screen_map: dict) -> dt.datetime:
    return dt.datetime.fromisoformat(screen_map["enforced_from"].replace("Z", "+00:00"))


def check_commit_msg(msg_file: str, screen_map: dict) -> int:
    git_dir = Path(git("rev-parse", "--git-dir").strip())
    if not git_dir.is_absolute():
        git_dir = ROOT / git_dir
    if (git_dir / "MERGE_HEAD").exists():
        return 0
    message = Path(msg_file).read_text(encoding="utf-8")
    files = [f for f in git("diff", "--cached", "--name-only").splitlines() if f]
    missing = evaluate(files, message, screen_map)
    if missing:
        print(failure_text(missing, screen_map, "this commit"), file=sys.stderr)
        return 1
    new = [f for f in git("diff", "--cached", "--name-only", "--no-renames", "--diff-filter=A").splitlines() if f]
    homeless = unmapped_ios(screen_map, new)
    if homeless:
        print(homeless_text(homeless), file=sys.stderr)
        return 1
    return 0


def homeless_text(files: list[str]) -> str:
    """A new screen file outside every group is seen by no other parity check, so it is stopped where it is born."""
    return "\n".join(["platform parity: new iOS screen file(s) in no group of docs/fork/android/screen-map.json:"]
                     + [f"  - {f}" for f in files]
                     + ["", "Add each to the group of its page, with the Android files that carry it. No line in the message settles this."])


def commits_in(rev_range: str) -> list[tuple[str, int, int]]:
    """(sha, committer unix time, parent count) for each commit in the range, oldest first."""
    out = git("log", "--reverse", "--format=%H %ct %P", rev_range)
    rows = []
    for line in out.splitlines():
        parts = line.split()
        if parts:
            rows.append((parts[0], int(parts[1]), len(parts) - 2))
    return rows


def merge_answering(sha: str, tip: str) -> str:
    """The message of the merge that brought in an outside author's commit; empty for a commit of our own."""
    if git("log", "-1", "--format=%ae", sha).strip() == OWN_EMAIL:
        return ""
    for merge in git("log", "--merges", "--ancestry-path", "--reverse", "--format=%H", f"{sha}..{tip}").split():
        if sha not in git("rev-list", f"{sha}~1..{merge}^1").split():
            return git("log", "-1", "--format=%B", merge)
    return ""


def late_answers(shas: list[str]) -> dict[str, str]:
    """What later commits say about earlier ones (`Android-for: <sha> <why>`): short sha -> reason."""
    found = {}
    for sha in shas:
        for text in trailers(git("log", "-1", "--format=%B", sha))["android-for"]:
            name, _, why = text.partition(" ")
            if re.fullmatch(r"[0-9a-f]{7,40}", name.lower()) and why.strip():
                found[name.lower()] = why.strip()
    return found


def check_range(rev_range: str, screen_map: dict) -> int:
    since = _enforced_from(screen_map).timestamp()
    bad = 0
    checked = 0
    tip = rev_range.rpartition("..")[2] or "HEAD"
    commits = commits_in(rev_range)
    late = late_answers([sha for sha, _when, _parents in commits])
    born = []
    for sha, when, parents in commits:
        if parents > 1 or when < since:
            continue
        checked += 1
        files = [f for f in git("diff-tree", "--no-commit-id", "--name-only", "-r", sha).splitlines() if f]
        born += git("diff-tree", "--no-commit-id", "--name-only", "-r", "--no-renames", "--diff-filter=A", sha).splitlines()
        message = git("log", "-1", "--format=%B", sha)
        missing = evaluate(files, message, screen_map)
        if missing:
            missing = evaluate(files, merge_answering(sha, tip), screen_map)
        if missing and any(sha.startswith(name) for name in late):
            missing = []
        if missing:
            bad += 1
            print(failure_text(missing, screen_map, f"commit {sha[:10]}"), file=sys.stderr)
            print("", file=sys.stderr)
    # What the commit hook asks of a new screen, for a clone without the hooks. A file that got its group later in the
    # range, or is gone again at its end, is settled.
    alive = set(git("ls-tree", "-r", "--name-only", tip).splitlines()) if born else set()
    homeless = unmapped_ios(screen_map, sorted(alive.intersection(born)))
    if homeless:
        print(homeless_text(homeless), file=sys.stderr)
    print(f"platform parity: checked {checked} commit(s) in {rev_range}, {bad} without their Android side, "
          f"{len(homeless)} new screen(s) in no group")
    return 1 if bad or homeless else 0


def last_release_tag() -> str | None:
    tags = [t for t in git("tag", "--list", "v*-dx", "--sort=-creatordate").splitlines() if t]
    return tags[0] if tags else None


def open_debt(rev_range: str) -> list[tuple[str, str]]:
    follow_ups: dict[str, list[str]] = {}
    closed: set[str] = set()
    for sha, _when, _parents in commits_in(rev_range):
        t = trailers(git("log", "-1", "--format=%B", sha))
        if t["android-follow-up"]:
            follow_ups[sha] = t["android-follow-up"]
        for ref in t["android-closes"]:
            closed.add(ref.split()[0].lower())
    result = []
    for sha, texts in follow_ups.items():
        if any(sha.startswith(c) for c in closed if len(c) >= 7):
            continue
        result.extend((sha, text) for text in texts)
    return result


def check_debt(since: str | None, strict: bool, tip: str = "HEAD") -> int:
    since = since or last_release_tag()
    rev_range = f"{since}..{tip}" if since else tip
    debt = open_debt(rev_range)
    if not debt:
        print(f"platform parity: no open Android follow-ups in {rev_range}")
        return 0
    print(f"platform parity: {len(debt)} open Android follow-up(s) in {rev_range}:")
    for sha, text in debt:
        print(f"  {sha[:10]}  {text}")
    print("Close one with a commit carrying 'Android-closes: <sha>'.")
    return 1 if strict else 0


def claims(rev_range: str, screen_map: dict) -> list[tuple[str, str, str, list[str]]]:
    """(sha, subject, claim, iOS screen files) for each "Android:" line of a commit that touches a mapped screen."""
    result = []
    for sha, _when, parents in commits_in(rev_range):
        message = git("log", "-1", "--format=%B", sha)
        t = trailers(message)
        # A late answer is a claim too, about the commit it names.
        result.extend((sha, message.splitlines()[0], f"for {line}", []) for line in t["android-for"])
        lines = t["android"]
        if parents > 1 or not lines:
            continue
        changed = git("diff-tree", "--no-commit-id", "--name-only", "-r", sha).splitlines()
        screens = [f for f in changed if groups_touched([f], screen_map, "ios")]
        if screens:
            result.extend((sha, message.splitlines()[0], line, screens) for line in lines)
    return result


def list_claims(since: str | None, screen_map: dict) -> int:
    since = since or last_release_tag()
    rev_range = f"{since}..HEAD" if since else "HEAD"
    found = claims(rev_range, screen_map)
    print(f"platform parity: {len(found)} 'Android:' line(s) on iOS screen changes in {rev_range}, to be read before a release:")
    for sha, subject, line, screens in found:
        names = ", ".join(Path(f).name for f in screens[:4]) + (f" and {len(screens) - 4} more" if len(screens) > 4 else "")
        print(f"  {sha[:10]}  {subject}\n              Android: {line}\n              screens: {names}")
    return 0


def tracked_files() -> list[str]:
    return [f for f in git("ls-files").splitlines() if f]


def map_problems(screen_map: dict, files: list[str]) -> list[str]:
    problems = []
    for name, group in screen_map["groups"].items():
        for side in ("ios", "android"):
            if not group[side] and not (side == "android" and group.get("iphone_only")):
                problems.append(f"{name}: no {side} globs")
            for pattern, regex in zip(group[side], group["_" + side]):
                if not any(regex.match(f) for f in files):
                    problems.append(f"{name}: {side} glob matches no tracked file: {pattern}")
    return problems


def unmapped_ios(screen_map: dict, files: list[str]) -> list[str]:
    regexes = [r for g in screen_map["groups"].values() for r in g["_ios"]]
    return [f for f in files if f.endswith(".swift") and f.startswith(IOS_SCREEN_ROOTS) and not _matches(f, regexes)]


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    mode = p.add_mutually_exclusive_group(required=True)
    mode.add_argument("--commit-msg", metavar="FILE")
    mode.add_argument("--range", metavar="A..B")
    mode.add_argument("--debt", action="store_true")
    mode.add_argument("--claims", action="store_true")
    mode.add_argument("--check-map", action="store_true")
    mode.add_argument("--unmapped", action="store_true")
    p.add_argument("--since", metavar="REF")
    p.add_argument("--strict", action="store_true")
    p.add_argument("--tip", metavar="REF", default="HEAD", help="with --debt: the commit that is about to be pushed")
    p.add_argument("--root", metavar="DIR", help="with --debt: another repository (the push hook names the one it runs in)")
    args = p.parse_args(argv)
    if args.debt:
        global ROOT
        ROOT = Path(args.root) if args.root else ROOT
        return check_debt(args.since, args.strict, args.tip)
    screen_map = load_map()
    if args.commit_msg:
        return check_commit_msg(args.commit_msg, screen_map)
    if args.range:
        return check_range(args.range, screen_map)
    if args.claims:
        return list_claims(args.since, screen_map)
    files = tracked_files()
    if args.check_map:
        problems = map_problems(screen_map, files)
        for line in problems:
            print(line, file=sys.stderr)
        return 1 if problems else 0
    for f in unmapped_ios(screen_map, files):
        print(f)
    return 0


if __name__ == "__main__":
    sys.exit(main())
