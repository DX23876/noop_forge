#!/usr/bin/env python3
"""Finds a SwiftUI view that shows a setting without following it.

`@AppStorage` is `StoredSetting` in both apps: a view is rebuilt only when a setting it DECLARES has changed. Before, any
save anywhere rebuilt every open page, so a body that read `UserDefaults` straight away, or through a helper such as
`UnitPrefs.currentEffortScale()`, happened to be right. Now such a page keeps the old value for as long as it is open.

What is looked at: every `struct ...: View`. In it, what a rebuild evaluates: computed properties and functions that
return something. Left out: actions and lifecycle closures (`Button`, `.onAppear`, `.task`, ...), stored properties (read
once on purpose), functions without a result. A read counts as followed when the same view names the
key in `@AppStorage` or `@FollowsSettings`, directly or through a constant with the same text. The settings in
`FollowsSettings.everywhere` (units, clock, ...) reach every view that has one of the two at all.

What it cannot see: a value a parent hands down, and a read in a model (an `ObservableObject` has to publish it itself).
Run `python3 Tools/settings_followed.py` for the list.
"""
from __future__ import annotations

import collections
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VIEW_DIRS = ("Strand", "StrandiOS")
HELPER_DIRS = VIEW_DIRS + ("Packages/StrandDesign/Sources", "Packages/StrandCore/Sources", "Packages/StrandTraining/Sources",
                           "Packages/WhoopStore/Sources", "Packages/StrandAnalytics/Sources")

GETTER = r"\.(?:bool|string|integer|double|object|data|stringArray|dictionary|array)\(forKey:\s*"
KEY = r"((?:[^()]|\([^()]*\))+?)\)"
READ = re.compile(r"\b(?:UserDefaults|GoalPreferences)\.standard" + GETTER + KEY)
HELPER_READ = re.compile(r"\b(?:\w+\.standard|defaults|store|d)" + GETTER + KEY)
STORAGE = re.compile(r"@AppStorage\(\s*(?:wrappedValue:[^,]+,\s*)?((?:[^(),]|\([^()]*\))+)")
TYPE = re.compile(r"^[ \t]*(?:@\w+(?:\([^)\n]*\))?\s+)*(?:(?:public|private|fileprivate|internal|final|indirect)\s+)*"
                  r"(enum|struct|class|extension|actor)\s+([\w.]+)([^{\n]*(?:\n[^{\n]*)?)\{", re.M)
CONSTANTS = re.compile(r"\bstatic (?:let|var) \w+(?:\s*:\s*String)?\s*=\s*\"[^\n]*")
CONSTANT = re.compile(r"\b(\w+)(?:\s*:\s*String)?\s*=\s*(\"[^\"\\\n]*\")")
FOLLOWS = re.compile(r"@FollowsSettings(?:\(((?:[^()]|\([^()]*\))*)\))?")
# The settings every page with a declared setting follows (`FollowsSettings.everywhere`).
EVERYWHERE = re.compile(r"\beverywhere\(\[(.*?)\]\)", re.S)
MEMBER = re.compile(r"^[ \t]*(?:@\w+(?:\([^)\n]*\))?\s+)*(?:(?:public|private|fileprivate|internal|static|nonisolated|override)\s+)*"
                    r"(?:(var)\s+(\w+)\s*:\s*[^={\n]+|(func)\s+(\w+)[^{]*?->[^{\n]+)\{", re.M)
# A closure that runs later, not while the page is built.
LATER = re.compile(r"(?:\bButton(?:\((?!action)[^{}\n]*\))?|\baction:|\bperform:|\bset:|\bonCommit:|\bTask(?:\([^)\n]*\))?|\bDispatchQueue\.main\.async"
                   r"|\.(?:onAppear|onDisappear|onTapGesture|onSubmit|refreshable|onEnded|onDrop|onDismiss|simultaneousGesture|onLongPressGesture|taskEvenWhileEmpty)"
                   r"(?:\([^{}\n]*\))?|\.(?:task|onChange|onReceive|onOpenURL|fileImporter|fileExporter)(?:\([^{}\n]*\))?)\s*\{")

# Strings are passed over whole, so a brace in a text does not count.
BRACES = re.compile(r'"""|"(?:[^"\\\n]|\\.)*"|[{}]')

COMMENT = re.compile(r'"""[\s\S]*?"""|"(?:[^"\\\n]|\\.)*"|//[^\n]*|/\*[\s\S]*?\*/')


def strip_comments(source: str) -> str:
    """Comments become blanks of the same length, so offsets and line numbers stay."""
    return COMMENT.sub(lambda m: m.group() if m.group()[0] == '"' else re.sub(r"[^\n]", " ", m.group()), source)


def block_end(source: str, start: int) -> int:
    """The offset after the brace that closes the one just before `start`."""
    depth = 1
    for part in BRACES.finditer(source, start):
        if part.group() == "{":
            depth += 1
        elif part.group() == "}":
            depth -= 1
            if not depth:
                return part.end()
    return len(source)


# `let key = pounds ? plateKeyLb : plateKeyKg`: the reader depends on both.
CHOSEN = re.compile(r"\blet (\w+)\s*=[^\n?]*\?\s*(\"[^\"\n]*\"|[\w.]+)\s*:\s*(\"[^\"\n]*\"|[\w.]+)")
CALL = re.compile(r"(?<![\w.])(?<!await )([A-Z]\w*\.\w+)\b(?!\s*=[^=])")
# A helper that stores something is no reading of it, though it may look first.
WRITES = re.compile(r"\.(?:set|save|change|record|mark|refresh|note|migrate|clear|reset)(?:[A-Z]\w*)?$")

# Shown settings nobody has to follow, by (view, key); "*" stands for every view or every key. Each with its reason.
EXEMPT = {
    ("SelfHostedPushSettingsView", "*"): "reads its status again every second while it is open",
    ("GoalsSettingsView", "*"): "its switches keep what was chosen in @State",
    ("TrainingPlanPDFPage", "*"): "drawn once into a file, never open on a screen",
    ("TestModeRow", "startedPrefix + d.id"): "written together with the switch the row holds in @State",
    ("*", "activePrefix + $0.id"): "a Test Centre mode is switched on on its own page, before this one is opened",
    ("*", "activePrefix + d.id"): "a Test Centre mode is switched on on its own page, before this one is opened",
    ("*", "activePrefix + master.id"): "a Test Centre mode is switched on on its own page, before this one is opened",
    ("DevicesContent", "$0"): "the firmware of a strap is saved when it connects, which rebuilds the page through LiveState",
    ("*", '"forge.today.ringsCache"'): "today's figures as an example in a preview, read when the page opens",
    ("*", "MomentumWords.key"): "a parameter; the page names MomentumWords.wordsKey, the templates are written by the read itself",
}


class Settings:
    """The constants that name a setting and the static helpers that read one."""

    def __init__(self, sources: dict[str, str]):
        self.texts: dict[str, str] = {}
        # Many types keep their keys in a private `enum K`, so the file it stands in decides first.
        self.own: dict[tuple[str, str], str] = {}
        self.helpers: dict[str, set[str]] = collections.defaultdict(set)
        blocks = [(file, name, source[m.end():block_end(source, m.end())])
                  for file, source in sources.items() for m in TYPE.finditer(source)
                  for name in [m.group(2).split(".")[-1]]]
        for file, name, body in blocks:
            for constant in (c for line in CONSTANTS.findall(body) for c in CONSTANT.finditer(line)):
                self.texts.setdefault(f"{name}.{constant.group(1)}", constant.group(2))
                self.own.setdefault((file, f"{name}.{constant.group(1)}"), constant.group(2))
        members: dict[str, set[str]] = collections.defaultdict(set)
        values: set[str] = set()
        for file, name, body in blocks:
            for member in MEMBER.finditer(body):
                if not re.search(r"\bstatic\b", member.group(0)):
                    continue
                text, helper = body[member.end():block_end(body, member.end())], f"{name}.{member.group(2) or member.group(4)}"
                if member.group(1):
                    values.add(helper)
                members[helper] |= {f"{name}.{word}" for word in re.findall(r"(?<!\.)\b(\w+)\(", text)}
                members[helper] |= {f"{name}.{word}=" for word in re.findall(r"(?<!\.)\b(\w+)\b", text)}
                members[helper] |= {f"{owner if owner != 'Self' else name}.{word}"
                                    for owner, word in re.findall(r"\b([A-Z]\w*)\.(\w+)", text)}
                if WRITES.search(helper):
                    continue
                chosen = {c.group(1): c.groups()[1:] for c in CHOSEN.finditer(text)}
                for read in HELPER_READ.finditer(text):
                    self.helpers[helper] |= {self.key(k, name, file) for k in chosen.get(read.group(1), (read.group(1),))}
        # A bare name only means the helper when that is a property; a function is called.
        members = {helper: {w.rstrip("=") for w in words if not w.endswith("=") or w[:-1] in values}
                   for helper, words in members.items()}
        # A helper that asks another helper reads what that one reads.
        grown = True
        while grown:
            grown = False
            for helper, words in members.items():
                if WRITES.search(helper):
                    continue
                more = set().union(*(self.helpers[w] for w in words if w in self.helpers and w != helper), set())
                if more - self.helpers.get(helper, set()):
                    self.helpers[helper] |= more
                    grown = True

    def key(self, expression: str, owner: str, file: str = "") -> str:
        """The text of the key when it is a constant, else the expression."""
        name = re.sub(r"\s+", " ", expression.strip())
        if name.startswith('"'):
            return name
        name = re.sub(r"^Self\.", f"{owner}.", name)
        if re.fullmatch(r"\w+", name):
            name = f"{owner}.{name}"
        short = ".".join(name.split(".")[-2:])
        return self.own.get((file, short)) or self.texts.get(short, short)


def findings(sources: dict[str, str], views: set[str] | None = None) -> list[tuple[str, int, str, str]]:
    """(file, line, view, key) of every shown setting its view does not follow."""
    sources = {name: strip_comments(source) for name, source in sources.items()}
    settings = Settings(sources)
    everywhere = {settings.key(key, "", file) for file, source in sources.items() for found in EVERYWHERE.findall(source)
                  for key in found.split(",") if key.strip()}
    # `extension Page { ... }` is part of the page, wherever it is written.
    parts: dict[str, list[tuple[str, int, int]]] = collections.defaultdict(list)
    is_view: set[str] = set()
    for file, source in sources.items():
        if views is not None and file not in views:
            continue
        for m in TYPE.finditer(source):
            name = m.group(2).split(".")[-1]
            if m.group(1) in ("struct", "extension"):
                parts[name].append((file, m.end(), block_end(source, m.end())))
            if m.group(1) == "struct" and re.search(r"[:,]\s*(?:SwiftUI\.)?(?:View|ViewModifier|ButtonStyle)\b", m.group(3)):
                is_view.add(name)
    found = set()
    for name in is_view:
        followed = set()
        for file, start, end in parts[name]:
            body = sources[file][start:end]
            followed |= {settings.key(k.group(1), name, file) for k in STORAGE.finditer(body)}
            for line in FOLLOWS.finditer(body):
                followed |= {settings.key(k, name, file) for k in (line.group(1) or "").split(",") if k.strip()} | everywhere
        if followed:
            followed |= everywhere
        for file, start, end in parts[name]:
            body = sources[file][start:end]
            nested = [(m.start(), block_end(body, m.end())) for m in TYPE.finditer(body)]
            for member in MEMBER.finditer(body):
                if any(a <= member.start() < b for a, b in nested) or " static " in f" {member.group(0)} ":
                    continue
                stop = block_end(body, member.end())
                text = body[member.end():stop]
                for later in LATER.finditer(text):
                    close = block_end(text, later.end())
                    text = text[:later.end()] + re.sub(r"[^\n]", " ", text[later.end():close]) + text[close:]
                reads = [(r.start(), {settings.key(r.group(1), name, file)}) for r in READ.finditer(text)]
                calls = re.sub(r"\bSelf\.", f"{name}.", text)
                reads += [(text_at(text, calls, r.start(), name), settings.helpers[r.group(1)])
                          for r in CALL.finditer(calls) if r.group(1) in settings.helpers]
                for at, keys in reads:
                    line = sources[file].count("\n", 0, start + member.end() + at) + 1
                    found |= {(file, line, name, key) for key in keys - followed
                              if not EXEMPT.keys() & {(name, key), (name, "*"), ("*", key)}}
    return sorted(found)


def text_at(text: str, calls: str, at: int, name: str) -> int:
    """Where offset `at` of `calls` lies in `text`; `Self` was written out as the view's name there."""
    return at - calls[:at].count(f"{name}.") * (len(name) - 4) if "Self." in text else at


def load(root: Path = ROOT) -> tuple[dict[str, str], set[str]]:
    sources, views = {}, set()
    for folder in HELPER_DIRS:
        for path in sorted((root / folder).rglob("*.swift")):
            name = path.relative_to(root).as_posix()
            sources[name] = path.read_text(encoding="utf-8")
            if folder in VIEW_DIRS:
                views.add(name)
    return sources, views


if __name__ == "__main__":
    rows = findings(*load())
    for file, line, view, key in rows:
        print(f"{file}:{line}: {view} shows {key} without following it")
    sys.exit(1 if rows else 0)
