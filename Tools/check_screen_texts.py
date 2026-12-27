#!/usr/bin/env python3
"""Content gate: what the iPhone says on a screen, Android says too, or a reviewed entry explains the difference.

Why: `check_platform_parity.py` sees which FILES a commit touches and believes the line "Android: nothing to do".
Twice a state of an iPhone page was missing on Android that way (the count of nights before the first AgeLess age,
the sentence under the weight step): somebody searched Android for the sentence, did not find it and took that for
an answer. A missing text on Android is a question: open the Android page and look at what it shows in that state.

For each group of `docs/fork/android/screen-map.json` this compares the texts the group's iPhone files can show
(string literals that are keys of the text catalogue, and literals given straight to `Text`, `Label`, `Button`,
`String(localized:)` and the like) with the texts the group's Android side can show: the literals and the English
values of the resources in the group's Kotlin files and in the files whose functions those call, and the sentences
of the shared core. Matching forgives case, punctuation, placeholders, plural endings and small differences in a
longer sentence; a short text has to say the same words.

What has no counterpart must stand in `docs/fork/android/screen-texts/<group>.json`, one entry a line:

    {"text": "Set as goal", "file": "ForgeAgeLessView.swift", "why": "open"}

`why` is one of
    open                      nobody has looked at it yet (only ever fewer: "open_at_most" is the ceiling)
    words: <Android's text>   Android says the same in other words
    iphone: <reason>          belongs to the iPhone alone (Siri, Apple Health, a widget kind)
    unshown: <reason>         the iPhone code is there, no iPhone page reaches it
    gap: <what is missing>    a person on Android does not get this; to be built (counts against the ceiling)

A text that gets its counterpart leaves the file with `--prune`, which also lowers the ceiling.

Usage:
    check_screen_texts.py                      # every group: new texts without a counterpart, stale entries
    check_screen_texts.py --staged             # commit-msg hook: only the groups whose files are staged
    check_screen_texts.py --list [GROUP ...]   # group, why, file:line, text, nearest Android text (tab separated)
    check_screen_texts.py --prune [GROUP ...]  # drop entries that are settled, lower the ceilings
    check_screen_texts.py --counts             # entries by kind and group

Limits, said here so the person holding a failure can tell whose it is: it compares what the files CAN show, not
when they show it, so a sentence Android shows in another state passes; a sentence the core holds counts for Android
even if no Kotlin file asks for it; a text built from pieces is seen piece by piece. An Android change alone can make
an entry stale or bring a missing text to light, because the counterpart it had is gone.
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from functools import lru_cache
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_platform_parity as parity  # noqa: E402

ROOT = parity.ROOT
CATALOGUE = "Strand/Resources/Localizable.xcstrings"
BASELINE = "docs/fork/android/screen-texts"
KOTLIN = "android/app/src/main/java/"
RESOURCES = "android/app/src/main/res/values/"
#: Swift packages Android's core does not carry (SwiftUI, the watch, the Mac's helper).
NOT_ON_ANDROID = ("Packages/StrandDesign/", "Packages/StrandWatchLink/", "Packages/NoopLocalAccess/")
KINDS = ("open", "words", "iphone", "unshown", "gap")
OWED = ("open", "gap")

#: A placeholder while comparing, and as the reviewed list writes it.
HOLE, WRITTEN_HOLE = "\x00", "{}"
SPEC = re.compile(r"%(?:\d+\$)?(?:#@\w+@|[-+#0,]*\d*(?:\.\d+)?(?:lld|llu|ld|lu|lf|d|@|f|s|u))")

# MARK: reading source

_TOKEN = {
    False: re.compile(r'//[^\n]*|/\*.*?(?:\*/|\Z)|"""|"((?:[^"\\\n]|\\[^(u])*)"|"', re.S),
    True: re.compile(r'//[^\n]*|/\*.*?(?:\*/|\Z)|"""|"((?:[^"\\\n$]|\\[^u])*)"|"|' r"'(?:\\u....|\\.|[^\\'\n])'", re.S),
}
_ESCAPE = {"n": "\n", "t": "\t", "r": "", "0": ""}


def _unescape(text: str) -> str:
    return re.sub(r"\\(.)", lambda m: _ESCAPE.get(m.group(1), m.group(1)), text, flags=re.S) if "\\" in text else text


def _after_code(source: str, i: int, close: str, kotlin: bool) -> int:
    """The index after the bracket that closes the interpolation starting before `i`."""
    depth, opening = 1, {")": "(", "}": "{"}[close]
    while i < len(source) and depth:
        c = source[i]
        if c == '"':
            i = _string(source, i, kotlin)[1]
            continue
        depth += (c == opening) - (c == close)
        i += 1
    return i


def _string(source: str, i: int, kotlin: bool) -> tuple[str, int]:
    """The literal that opens at `i`, an interpolation written as HOLE, and the index after it."""
    multi = source.startswith('"""', i)
    i += 3 if multi else 1
    out: list[str] = []
    while i < len(source):
        c = source[i]
        if multi and source.startswith('"""', i):
            return "".join(out), i + 3
        if not multi and c in '"\n':
            return "".join(out), i + (c == '"')
        if c == "\\" and not (kotlin and multi):
            d = source[i + 1:i + 2]
            if d == "(" and not kotlin:
                out.append(HOLE)
                i = _after_code(source, i + 2, ")", kotlin)
                continue
            if d == "u":
                m = re.compile(r"\\u(?:\{([0-9a-fA-F]+)\}|([0-9a-fA-F]{4}))").match(source, i)
                if m:
                    out.append(chr(int(m.group(1) or m.group(2), 16)))
                    i = m.end()
                    continue
            out.append("" if d == "\n" else _ESCAPE.get(d, d))
            i += 2
            continue
        if kotlin and c == "$":
            if source.startswith("${", i):
                out.append(HOLE)
                i = _after_code(source, i + 2, "}", kotlin)
                continue
            m = re.compile(r"\$[A-Za-z_]\w*").match(source, i)
            if m:
                out.append(HOLE)
                i = m.end()
                continue
        out.append(c)
        i += 1
    return "".join(out), i


def literals(source: str, kotlin: bool = False) -> list[tuple[int, str]]:
    """(offset, text) of each string literal outside comments, interpolations as HOLE, `"a" + "b"` as one."""
    out: list[tuple[int, str]] = []
    token, i, end = _TOKEN[kotlin], 0, -1
    while True:
        m = token.search(source, i)
        if not m:
            return out
        start, i = m.start(), m.end()
        if source[start] != '"':
            continue
        if m.group(1) is not None:
            text = _unescape(m.group(1))
        else:
            text, i = _string(source, start, kotlin)
        between = source[end:start] if 0 <= end and start - end < 80 else "x"
        if out and between.strip() == "+":
            out[-1] = (out[-1][0], out[-1][1] + text)
        else:
            out.append((start, text))
        end = i


_MAC = re.compile(r"(os\(macOS\)|canImport\(AppKit\)|!\s*os\(iOS\)|!\s*canImport\(UIKit\))(?!.*\|\|)")
_IOS = re.compile(r"(os\(iOS\)|canImport\(UIKit\)|!\s*os\(macOS\)|!\s*canImport\(AppKit\))\s*(//.*)?$")


def iphone_only_source(source: str) -> str:
    """The Swift source with everything the iPhone never compiles or shows blanked, line for line: the Mac's side of
    an `#if`, and `#Preview` blocks."""
    lines, stack, preview = source.split("\n"), [], False
    for n, line in enumerate(lines):
        word = line.strip()
        if word.startswith("#if "):
            stack.append([bool(_MAC.match(word[4:])), bool(_IOS.match(word[4:]))])
        elif word.startswith("#elseif ") and stack:
            taken = stack[-1][1]
            stack[-1] = [taken or bool(_MAC.match(word[8:])), taken or bool(_IOS.match(word[8:]))]
        elif word.startswith("#else") and stack:
            stack[-1] = [stack[-1][1], True]
        elif word.startswith("#endif") and stack:
            stack.pop()
        elif line.startswith("#Preview"):
            preview = not line.rstrip().endswith("}")
            lines[n] = ""
        elif preview:
            preview = line.rstrip() != "}"
            lines[n] = ""
        elif any(hidden for hidden, _ in stack):
            lines[n] = ""
    return "\n".join(lines)


# MARK: comparing words

_SAME = ((re.compile(r"\b(?:iphone|ipad|android phone|device)\b"), "phone"),
         (re.compile(r"\b(?:apple health|health connect)\b"), "healthstore"),
         (re.compile(r"\b(?:voiceover|talkback)\b"), "screenreader"),
         (re.compile(r"\beffort\b"), "strain"))
_SMALL = frozenset("a an the of to in on for and or is are be it its this that your you with at by from as".split())


@lru_cache(maxsize=None)
def words(text: str) -> tuple[str, ...]:
    """The words of a text for comparing: no case, no punctuation, no plural s, a placeholder or number as '#'."""
    text = SPEC.sub(HOLE, text).replace(WRITTEN_HOLE, HOLE).replace("’", "'").replace("'", "").lower()
    for pattern, one in _SAME:
        text = pattern.sub(one, text)
    text = re.sub(r"\x00|\d+(?:[.,]\d+)*", " # ", text)
    return tuple(w[:-1] if len(w) > 3 and w.endswith("s") and not w.endswith("ss") else w
                 for w in re.findall(r"#|[^\W_]+", text))


def core_words(key: tuple[str, ...]) -> frozenset[str]:
    return frozenset(w for w in key if w != "#" and w not in _SMALL)


def trimmed(key: tuple[str, ...]) -> tuple[str, ...]:
    """Without placeholders at either end: "# years younger" reads as "years younger"."""
    start, end = 0, len(key)
    while start < end and key[start] == "#":
        start += 1
    while end > start and key[end - 1] == "#":
        end -= 1
    return key[start:end]


def is_text(text: str) -> bool:
    return any(len(w) > 1 and not w.isdigit() for w in words(text) if w != "#")


class Pool:
    """The texts one side can show, asked for a counterpart."""

    def __init__(self, keys):
        self.exact = {trimmed(k) for k in keys if k}
        self.by_word: dict[str, list[frozenset[str]]] = {}
        self._keys = keys

    def _index(self) -> None:
        if self.by_word or not self._keys:
            return
        for bag in {core_words(k) for k in self._keys if len(k) > 3}:
            for w in bag:
                self.by_word.setdefault(w, []).append(bag)

    def has(self, key: tuple[str, ...]) -> bool:
        if trimmed(key) in self.exact:
            return True
        bag = core_words(key)
        # Short texts must say the same words; "12 of 30 nights" is not "from 12 of your nights".
        if len(bag) < 4:
            return False
        self._index()
        counts: dict[frozenset[str], int] = {}
        for w in bag:
            for other in self.by_word.get(w, ()):
                counts[other] = counts.get(other, 0) + 1
        return any(n >= 0.75 * len(bag | other) for other, n in counts.items() if n >= 3)


# MARK: the two sides

#: A literal given straight to one of these is a text on the screen even before the catalogue knows it.
_SHOWN = re.compile(r"(?:\b(?:Text|Label|Button|Toggle|Picker|Stepper|Section|Menu|Link|DisclosureGroup"
                    r"|LocalizedStringKey|LocalizedStringResource)\(|\blocalized:|\.navigationTitle\(|\.accessibilityLabel\()\s*$")
_DECLARED = re.compile(r"^(?:(?:internal|public|data|sealed|enum|const|suspend|inline|@\w+(?:\([^)\n]*\))?)\s+)*"
                       r"(?:fun|object|class|val|interface)\s+(?:<[^>\n]*>\s*)?(?:[\w.<>]+\.)?(\w+)", re.M)
_CALLED = re.compile(r"\b([A-Za-z]\w+)(?=[(.])")
_RESOURCE = re.compile(r"\bR\.(?:string|plurals|array)\.(\w+)")


class Tree:
    """Everything read from the working tree, once."""

    def __init__(self, root: Path = ROOT, files: list[str] | None = None, screen_map: dict | None = None):
        self.root = root
        self.files = files if files is not None else parity.tracked_files()
        self.map = screen_map or parity.load_map()
        self._text: dict[str, str] = {}
        self._kotlin: dict[str, set] = {}
        self._catalogue = None
        self._resources = None
        self._declared = None
        self._core = None

    def read(self, path: str) -> str:
        if path not in self._text:
            try:
                self._text[path] = (self.root / path).read_text(encoding="utf-8")
            except FileNotFoundError:  # deleted, not staged yet
                self._text[path] = ""
        return self._text[path]

    @property
    def catalogue(self) -> dict[str, list[str]]:
        """Each key, placeholders as HOLE, with its English wording (plural forms each)."""
        if self._catalogue is None:
            self._catalogue = {}
            path = self.root / CATALOGUE
            strings = json.loads(path.read_text(encoding="utf-8"))["strings"] if path.exists() else {}
            for key, entry in strings.items():
                found: list[str] = []
                stack = [entry.get("localizations", {}).get("en")] if isinstance(entry, dict) else []
                while stack:
                    node = stack.pop()
                    if isinstance(node, dict):
                        for k, v in node.items():
                            if k == "value" and isinstance(v, str):
                                found.append(v)
                            else:
                                stack.append(v)
                self._catalogue.setdefault(SPEC.sub(HOLE, key).replace("%%", "%"), []).extend(found)
        return self._catalogue

    @property
    def resources(self) -> dict[str, list[str]]:
        if self._resources is None:
            self._resources = {}
            for f in self.files:
                if f.startswith(RESOURCES) and f.endswith(".xml") and (self.root / f).exists():
                    for e in ET.fromstring(self.read(f)):
                        if e.tag in ("string", "plurals", "string-array"):
                            parts = [e] if e.tag == "string" else list(e)
                            self._resources[e.get("name").replace(".", "_")] = [_unescape("".join(p.itertext())) for p in parts]
        return self._resources

    @property
    def kotlin_files(self) -> list[str]:
        return [f for f in self.files if f.startswith(KOTLIN) and f.endswith(".kt")]

    @property
    def declared(self) -> dict[str, set[str]]:
        if self._declared is None:
            self._declared = {}
            for f in self.kotlin_files:
                for name in _DECLARED.findall(self.read(f)):
                    self._declared.setdefault(name, set()).add(f)
        return self._declared

    def kotlin_texts(self, path: str) -> set[tuple[str, ...]]:
        if path not in self._kotlin:
            source = self.read(path)
            found = [t for _, t in literals(source, kotlin=True)]
            for name in _RESOURCE.findall(source):
                found += self.resources.get(name, [])
            self._kotlin[path] = {words(t) for t in found if is_text(t)}
        return self._kotlin[path]

    @property
    def core(self) -> set[tuple[str, ...]]:
        """The sentences of the shared core: its literals that are catalogue keys."""
        if self._core is None:
            self._core = set()
            for f in self.files:
                if f.startswith("Packages/") and "/Sources/" in f and f.endswith(".swift") and not f.startswith(NOT_ON_ANDROID):
                    self._core |= {words(t) for _, t in literals(self.read(f)) if t in self.catalogue}
        return self._core

    def ios_files(self, group: str) -> list[str]:
        g = self.map["groups"][group]
        return [f for f in self.files if f.endswith(".swift") and parity._matches(f, g["_ios"])]

    def android_files(self, group: str) -> set[str]:
        """The group's Kotlin files and the ones whose declarations they use."""
        own = {f for f in self.files if f.endswith(".kt") and parity._matches(f, self.map["groups"][group]["_android"])}
        near = set(own)
        for f in own:
            for name in set(_CALLED.findall(self.read(f))):
                homes = self.declared.get(name, ())
                if len(homes) == 1:
                    near |= homes
        return near

    def ios_texts(self, path: str) -> list[tuple[int, str]]:
        """(line, text) of each text the iPhone file can show, once per text, placeholders as HOLE."""
        source, seen, out = iphone_only_source(self.read(path)), set(), []
        for offset, text in literals(source):
            if text in seen or not is_text(text):
                continue
            if text in self.catalogue or _SHOWN.search(source, max(0, offset - 60), offset):
                seen.add(text)
                out.append((source.count("\n", 0, offset) + 1, text))
        return out

    def missing(self, group: str) -> list[dict]:
        """The group's iPhone texts without a counterpart: file, line, text, key."""
        if self.map["groups"][group].get("iphone_only"):
            return []
        keys = set(self.core)
        for f in self.android_files(group):
            keys |= self.kotlin_texts(f)
        pool, out, seen = Pool(keys), [], set()
        for f in self.ios_files(group):
            for line, text in self.ios_texts(f):
                key = words(text)
                if key in seen:
                    continue
                seen.add(key)
                if not any(pool.has(words(t)) for t in [text, *self.catalogue.get(text, [])]):
                    out.append({"file": f, "line": line, "text": text.replace(HOLE, WRITTEN_HOLE), "key": key})
        return out

    def nearest(self, wanted: list[tuple[str, ...]]) -> dict:
        """For each key the closest text anywhere on Android: (share of common words, text, file)."""
        homes: dict[tuple[str, ...], str] = {k: "core" for k in self.core}
        for f in self.kotlin_files:
            for k in self.kotlin_texts(f):
                homes[k] = f.rsplit("/", 1)[-1]
        index: dict[str, list[tuple[str, ...]]] = {}
        bags = {k: core_words(k) for k in homes}
        for k, bag in bags.items():
            for w in bag:
                index.setdefault(w, []).append(k)
        result = {}
        for key in wanted:
            bag, counts = core_words(key), {}
            for w in bag:
                for other in index.get(w, ()):
                    counts[other] = counts.get(other, 0) + 1
            best = max(counts, key=lambda k: (counts[k] / len(bag | bags[k]), -len(k)), default=None)
            if best:
                result[key] = (counts[best] / len(bag | bags[best]), " ".join(best), homes[best])
        return result


# MARK: the reviewed list

def load_baseline(root: Path, group: str) -> dict:
    path = root / BASELINE / f"{group}.json"
    if not path.exists():
        return {"open_at_most": 0, "texts": []}
    return json.loads(path.read_text(encoding="utf-8"))


def dump_baseline(data: dict) -> str:
    rows = ",\n".join("  " + json.dumps(e, ensure_ascii=False) for e in data["texts"])
    return f'{{"open_at_most": {data["open_at_most"]}, "texts": [\n{rows}\n]}}\n'


def kind(entry: dict) -> str:
    return entry["why"].split(":", 1)[0].strip()


def entry_problems(group: str, data: dict) -> list[str]:
    out = []
    for e in data["texts"]:
        k = kind(e)
        if k not in KINDS or (k != "open" and not e["why"].partition(":")[2].strip()):
            out.append(f'{group}: "{e["text"]}": why must be open, or words/iphone/unshown/gap with a reason after the colon')
    owed = sum(1 for e in data["texts"] if kind(e) in OWED)
    if owed > data["open_at_most"]:
        out.append(f"{group}: {owed} texts are open or a gap, the ceiling is {data['open_at_most']}. "
                   "The ceiling only goes down: build the text on Android or say why it needs none")
    return out


def check(tree: Tree, groups: list[str], stale_too: bool = True) -> list[str]:
    problems = []
    for group in groups:
        data = load_baseline(tree.root, group)
        problems += entry_problems(group, data)
        known = {words(e["text"]): e for e in data["texts"]}
        found = tree.missing(group)
        for m in found:
            if m["key"] not in known:
                problems.append(f'{group}: Android does not say "{m["text"]}" ({m["file"]}:{m["line"]})')
        if stale_too:
            gone = known.keys() - {m["key"] for m in found}
            problems += [f'{group}: settled, remove with --prune {group}: "{known[k]["text"]}"' for k in gone]
    return problems


def prune(tree: Tree, group: str) -> int:
    data = load_baseline(tree.root, group)
    found = {m["key"]: m for m in tree.missing(group)}
    kept = [e for e in data["texts"] if words(e["text"]) in found]
    dropped = len(data["texts"]) - len(kept)
    owed = sum(1 for e in kept if kind(e) in OWED)
    data = {"open_at_most": min(data["open_at_most"], owed), "texts": kept}
    path = tree.root / BASELINE / f"{group}.json"
    if kept:
        path.write_text(dump_baseline(data), encoding="utf-8")
    elif path.exists():
        path.unlink()
    return dropped


ADVICE = """
A missing text on Android is a question, not an answer: open the Android page and look at what it shows in that
state. Then build it there (reuse the iPhone's key through StudioText.t), or add an entry to
docs/fork/android/screen-texts/<group>.json saying in which words Android says it or why it needs none.
An "Android:" line in the commit message does not settle this check. If the page's Android file is not in the
group, correct docs/fork/android/screen-map.json. `Tools/check_screen_texts.py --list <group>` shows the nearest
Android text for each."""


def staged_groups(tree: Tree) -> list[str]:
    out = subprocess.run(["git", "diff", "--cached", "--name-only"], cwd=tree.root, check=True, capture_output=True, text=True)
    files = [f for f in out.stdout.splitlines() if f]
    return sorted(parity.groups_touched(files, tree.map, "ios"))


def staged_ceiling_problem(root: Path) -> list[str]:
    """The ceilings of all groups together may not rise in a commit (a text may move from one group to another)."""
    def git(*args: str) -> str:
        return subprocess.run(["git", *args], cwd=root, capture_output=True, text=True).stdout

    if not git("diff", "--cached", "--name-only", "--", BASELINE).strip():
        return []
    totals = []
    for files, where in ((git("ls-tree", "-r", "--name-only", "HEAD", "--", BASELINE), "HEAD:"), (git("ls-files", "--", BASELINE), ":")):
        totals.append(sum(max(map(int, re.findall(r'"open_at_most": (\d+)', git("show", where + f))), default=0) for f in files.splitlines() if f.endswith(".json")))
    before, after = totals
    if before and after > before:
        return [f"the reviewed lists allow {after} open texts, before this commit {before}: that number only goes down"]
    return []


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    mode = p.add_mutually_exclusive_group()
    mode.add_argument("--staged", action="store_true")
    mode.add_argument("--list", action="store_true")
    mode.add_argument("--prune", action="store_true")
    mode.add_argument("--counts", action="store_true")
    p.add_argument("groups", nargs="*")
    args = p.parse_args(argv)
    if args.staged and (Path(parity.git("rev-parse", "--absolute-git-dir").strip()) / "MERGE_HEAD").exists():
        return 0
    tree = Tree()
    unknown = [g for g in args.groups if g not in tree.map["groups"]]
    if unknown:
        p.error(f"no such group: {', '.join(unknown)}")
    groups = args.groups or sorted(tree.map["groups"])
    if args.staged:
        problems = check(tree, staged_groups(tree), stale_too=False) + staged_ceiling_problem(tree.root)
    elif args.list:
        rows = [(g, m) for g in groups for m in tree.missing(g)]
        near = tree.nearest([m["key"] for _, m in rows])
        for g, m in rows:
            why = {words(e["text"]): e["why"] for e in load_baseline(tree.root, g)["texts"]}.get(m["key"], "NEW")
            share, text, home = near.get(m["key"], (0, "", ""))
            print("\t".join([g, why, f'{m["file"]}:{m["line"]}', m["text"].replace("\n", "\\n"), f"{share:.0%} {text} ({home})" if text else "-"]))
        return 0
    elif args.prune:
        for g in groups:
            n = prune(tree, g)
            if n:
                print(f"{g}: {n} settled")
        return 0
    elif args.counts:
        print(f"{'group':24}" + "".join(f"{k:>9}" for k in KINDS))
        total = dict.fromkeys(KINDS, 0)
        for g in groups:
            n = dict.fromkeys(KINDS, 0)
            for e in load_baseline(tree.root, g)["texts"]:
                n[kind(e)] += 1
                total[kind(e)] += 1
            if any(n.values()):
                print(f"{g:24}" + "".join(f"{n[k]:9}" for k in KINDS))
        print(f"{'all':24}" + "".join(f"{total[k]:9}" for k in KINDS))
        return 0
    else:
        problems = check(tree, groups)
    if problems:
        print("screen texts: the iPhone says something Android does not:", file=sys.stderr)
        for line in problems:
            print("  - " + line, file=sys.stderr)
        print(ADVICE, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
