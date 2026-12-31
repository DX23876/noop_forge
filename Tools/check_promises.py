#!/usr/bin/env python3
"""Every feature the release notes advertise must be shown to exist on BOTH phones, or the notes say which one has it.

The release notes of a version are `docs/fork/releases/v<version>.md`; every bullet that opens with bold words
(`- **Words.** …`) is a promise. Beside them lies `v<version>.promises.json`:

    { "Words": { "iphone":  ["StrandiOS/File.swift: text that stands there"],
                 "android": ["android/app/src/main/java/.../File.kt: text that stands there"] } }

or, for one phone alone, `{"only": "iphone" | "android", "<that phone>": [...]}`; the bullet must then name that phone.
Under a heading "Fixes" a change in the shared core counts for both: `{"core": ["Packages/...: text"]}`.

Limits: it shows that the code is there, not that it works or looks right. That takes a look at both phones.

    check_promises.py [--version X.Y.Z]     # default: MARKETING_VERSION in project.yml
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BULLET = re.compile(r"^- \*\*(.+?)\*\*(.*)$", re.DOTALL)
PLACES = {
    "iphone": ("Strand/", "StrandiOS/", "StrandiOSShared/", "StrandiOSWidgets/", "NOOPWatch"),
    "android": ("android/app/src/main/",),
    "core": ("Packages/",),
}
NAMES = {"iphone": "iPhone", "android": "Android"}


def promises(notes: str) -> list[tuple[str, str, str]]:
    """(title, whole bullet, section) of every advertised bullet, the front matter left out."""
    if notes.startswith("---"):
        notes = notes.split("\n---", 1)[1]
    found: list[tuple[str, str, str]] = []
    section, block = "", []

    def close() -> None:
        text = " ".join(line.strip() for line in block)
        match = BULLET.match(text)
        if match:
            found.append((match.group(1).strip().rstrip(".,:"), text, section))
        block.clear()

    for line in notes.splitlines():
        if line.startswith("#"):
            close()
            section = line.lstrip("#").strip()
        elif line.startswith("- "):
            close()
            block.append(line)
        elif block and line.startswith("  "):
            block.append(line)
        else:
            close()
    close()
    return found


def proof_problem(root: Path, side: str, proof: str) -> str | None:
    name, colon, needle = proof.partition(": ")
    if not colon or len(needle.strip()) < 4:
        return f"write it as 'file: text that stands there', not '{proof}'"
    if not name.startswith(PLACES[side]):
        return f"{name} does not belong to {side}"
    path = root / name
    if not path.is_file():
        return f"{name} does not exist"
    for line in path.read_text(encoding="utf-8").splitlines():
        if needle in line and not line.lstrip().startswith(("//", "*", "/*", "#")):
            return None
    return f"{name} holds no code line with '{needle}'"


def problems(root: Path, notes: str, proofs: dict) -> list[str]:
    result: list[str] = []
    found = promises(notes)
    for title, text, section in found:
        entry = proofs.get(title)
        if entry is None:
            result.append(f"'{title}': nothing shows that it exists on both phones")
            continue
        only = entry.get("only")
        if only is not None and only not in NAMES:
            result.append(f"'{title}': only is '{only}', it must be iphone or android")
            continue
        if only and NAMES[only] not in text:
            result.append(f"'{title}': the notes do not say that it is on the {NAMES[only]} alone")
        if "core" in entry and section != "Fixes":
            result.append(f"'{title}': a core file alone proves a fix, not a feature people are meant to see")
        sides = ["core"] if "core" in entry else [only] if only else ["iphone", "android"]
        for side in sides:
            if not entry.get(side):
                result.append(f"'{title}': no proof for {side}")
            for proof in entry.get(side) or []:
                problem = proof_problem(root, side, proof)
                if problem:
                    result.append(f"'{title}': {problem}")
    titles = {title for title, _, _ in found}
    result.extend(f"'{title}' is proven but no longer in the notes" for title in proofs if title not in titles)
    return result


def current_version(root: Path) -> str:
    match = re.search(r'MARKETING_VERSION:\s*"?([0-9.]+)', (root / "project.yml").read_text(encoding="utf-8"))
    if not match:
        sys.exit("check_promises: no MARKETING_VERSION in project.yml")
    return match.group(1)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--version")
    version = parser.parse_args().version or current_version(ROOT)
    folder = ROOT / "docs/fork/releases"
    notes, proofs = folder / f"v{version}.md", folder / f"v{version}.promises.json"
    if not notes.is_file():
        print(f"check_promises: {notes.relative_to(ROOT)} is missing")
        return 1
    known = json.loads(proofs.read_text(encoding="utf-8")) if proofs.is_file() else {}
    text = notes.read_text(encoding="utf-8")
    count = len(promises(text))
    if count == 0:
        print("check_promises: the notes hold no bullet with bold words, so nothing was checked")
        return 1
    found = problems(ROOT, text, known)
    for line in found:
        print(f"  {line}")
    print(f"check_promises: {count} promises in {version}, {len(found)} problem(s)")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
