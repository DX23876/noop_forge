#!/usr/bin/env python3
"""Walks both apps from their start screen, in the source, and names every page nothing leads to.

Why this exists: screens are rebuilt often, and a page can lose its last link while everything else about it stays. It
still compiles, the parity test still finds it, and the photo rounds still show it, because they open pages directly
(docs/fork/pages.json). In 13.2.0 that left Android's list of plans reachable by a back button only.

How it walks: a node is a screen (a composable, a SwiftUI view) or one page of a page list (`MoreDest.Food`,
`ForgeRoute.food`). Naming a screen or a page in code leads there. Three things do not count:
- the branch that DRAWS a page (`MoreDest.Food -> FoodScreen()`): it hangs on the page, not on the screen hosting it;
- a way out (`onBack`, `onClose`, `onDismiss`): going back to a page is no way in;
- a comparison, previews, the demo start and debug builds.

What it cannot see: whether a condition around a link holds. A row shown only `if (routines.isNotEmpty())` counts as a way
in, and with nothing saved there is none; that needs a look at the page while it is empty. Runs in seconds, needs no build.

    python3 Tools/page_doors.py                       # both apps, exit 1 when something has no way in
    python3 Tools/page_doors.py --into MoreDest.Food  # what leads to one page
    python3 Tools/page_doors.py --staged              # the commit hook: only when a screen is staged
"""
from __future__ import annotations

import argparse
import re
import subprocess
import sys
from bisect import bisect_right
from collections import defaultdict
from dataclasses import dataclass, field
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

#: Pages without a way in on purpose, each with its reason. The list may only shrink: `test_page_doors.py` fails on an
#: entry that has a way in again or no longer exists.
KNOWN = {
    "Android": {
        "JournalNotificationDestination": "replaced: the reminder opens the journal page (`JournalNavigation`)",
        "MoreDest.AddDevice": "an action of the search (`HelpTarget`), no page",
        "MoreDest.ArrangeToday": "an action of the search (`HelpTarget`), no page",
        "MoreDest.StartWorkout": "an action of the search (`HelpTarget`), no page",
        "MoreDest.Status": "an action of the search (`HelpTarget`), no page",
        # The page itself is a page of the settings; the search opens it there.
        "MoreDest.Devices": "ForgeSettingsSub.Devices", "MoreDest.IntervalsICU": "ForgeSettingsSub.IntervalsICU",
        "MoreDest.PowerSaving": "ForgeSettingsPage.BatteryRecording",
        "MoreDest.SelfHostedPush": "ForgeSettingsSub.SelfHostedPush", "MoreDest.TestCentre": "ForgeSettingsSub.TestCentre",
    },
    "iPhone": {
        "AgeLessScreen": "kept: `ForgeRoute.ageless` can be put back to it",
        "WeeklyDigestView": "replaced by `ForgeWeeklyReportView`",
    },
}


# --- reading source ---------------------------------------------------------------------------------------

_TOKEN = re.compile(r'//[^\n]*|/\*.*?\*/|"""(?:.*?)"""|"(?:\\.|[^"\\\n])*"', re.S)


@lru_cache(maxsize=None)
def bare(text: str) -> str:
    """The source without comments and empty lines and with emptied strings: what is left names code only."""
    text = _TOKEN.sub(lambda m: '""' if m.group()[0] == '"' else "", text)
    return re.sub(r"[ \t]*\n(?:[ \t]*\n)*", "\n", text)


def closing(text: str, at: int) -> int:
    """The index after the bracket that closes the one at `at`."""
    pairs = {"{": "}", "(": ")", "[": "]"}
    opened, closed, depth = text[at], pairs[text[at]], 0
    for m in re.compile("[" + re.escape(opened + closed) + "]").finditer(text, at):
        depth += 1 if m.group() == opened else -1
        if depth == 0:
            return m.end()
    return len(text)


def cut(text: str, start: int, end: int) -> str:
    return text[:start] + " " + text[end:]


WAY_OUT = re.compile(r"\b(?:onBack|onClose|onDismiss|onDismissRequest)\s*(?:=|:)\s*\{|\bBackHandler\s*(?:\([^)]*\))?\s*\{")


@lru_cache(maxsize=None)
def without_ways_out(text: str) -> str:
    for m in reversed(list(WAY_OUT.finditer(text))):
        text = cut(text, m.end() - 1, closing(text, m.end() - 1))
    return text


class Names:
    """Whose declaration a name means: the file's own first, else the only one there is. A name that several files
    declare and this one does not (`title`, `row`) says nothing, so it leads nowhere. A type (capital letter) is one
    thing however many files extend it."""

    def __init__(self):
        self.files: dict[str, set[str]] = defaultdict(set)

    def add(self, name: str, rel: str):
        self.files[name].add(rel)

    def node(self, name: str, rel: str) -> str:
        return name if len(self.files[name]) == 1 or name[0].isupper() else f"{name} ({rel})"

    def meant(self, body: str, rel: str) -> set[str]:
        found = set()
        for name in set(_WORD.findall(body)):
            files = self.files.get(name)
            if files and (rel in files or len(files) == 1 or name[0].isupper()):
                found.add(self.node(name, rel))
        return found


_WORD = re.compile(r"\b[A-Za-z_]\w*\b")


@dataclass
class App:
    name: str
    pages: dict[str, list[str]] = field(default_factory=dict)      # page list -> its pages
    screens: dict[str, str] = field(default_factory=dict)           # screen -> file
    edges: dict[str, set[str]] = field(default_factory=lambda: defaultdict(set))
    files: dict[str, set[str]] = field(default_factory=lambda: defaultdict(set))  # file -> pages it links to
    roots: set[str] = field(default_factory=set)
    not_ready: set[str] = field(default_factory=set)               # shared pages hidden until they are finished

    def reached(self) -> set[str]:
        seen, waiting = set(), list(self.roots)
        while waiting:
            node = waiting.pop()
            if node not in seen:
                seen.add(node)
                waiting.extend(self.edges.get(node, ()))
        return seen

    def closed_off(self) -> list[str]:
        """The pages and screens no way leads to. A list's page whose screen is opened directly elsewhere has one."""
        seen, screens = self.reached(), set(self.screens)
        pages = [f"{owner}.{page}" for owner, pages in self.pages.items() for page in pages]
        return sorted([n for n in pages if n not in seen and not self.edges.get(n, set()) & screens & seen]
                      + [n for n in screens if n not in seen])

    def unexplained(self) -> list[str]:
        """`closed_off` without the pages that are not ready yet (`PageReady`) and the known ones."""
        waiting = {node for page in self.not_ready for row in [f"row.{page}"]
                   for node in self.edges.get(row, set()) | {s for t in self.edges.get(row, ()) for s in self.edges.get(t, ())}}
        return [n for n in self.closed_off() if n not in waiting and n not in KNOWN[self.name]]

    def explained_in_vain(self) -> list[str]:
        """Known pages that have a way in again, are gone, or whose named other page is closed off itself."""
        closed, seen = set(self.closed_off()), self.reached()
        return sorted(n for n, why in KNOWN[self.name].items()
                      if n not in closed or (re.fullmatch(r"\w+\.\w+", why) and why not in seen))


# --- switches -------------------------------------------------------------------------------------------------

_KT_SWITCH = re.compile(r"\bva[rl] (\w+) by (?:\w+\.)*remember\w*(?:\([^)\n]*\))? *\{ *(?:\w+\.)*mutableStateOf\(false\)")
_SW_SWITCH = re.compile(r"@State\s+(?:private\s+)?var (\w+)(?:: Bool)? = false\b")


def switches(piece: str, declared: re.Pattern, opened: str) -> tuple[str, list[tuple[str, str]]]:
    """Takes what stands behind a switch (`if (showsPlan) PlanPage()`, `.sheet(isPresented: $showsPlan) { ... }`) out of
    the screen, and returns it by switch: it is reached from where the switch is turned on, not from the screen itself."""
    behind = []
    for name in set(declared.findall(piece)):
        for m in reversed(list(re.finditer(opened.replace("NAME", name), piece))):
            at = m.end()
            while at < len(piece) and piece[at].isspace():
                at += 1
            if piece[at:at + 1] == "{":
                end = closing(piece, at)
            elif call := re.compile(r"(?:\w+\.)*\w+\(").match(piece, at):
                end = closing(piece, call.end() - 1)
            else:
                continue
            behind.append((name, piece[at:end]))
            piece = cut(piece, m.start(), end)
        # Every other mention can turn it on, except turning it off and its own declaration.
        piece = re.sub(rf"(?:\bva[rl] {name}\b|\b{name} = false\b|\bif \(!?{name}\b|![ ]?{name}\b)", " ", piece)
        piece = re.sub(rf"(?<![\w.])\$?{name}\b(?!\s*[:(])", f"switch_{name}", piece)
        behind = [(n, re.sub(rf"\b{name} = false\b", " ", body)) for n, body in behind]
        behind = [(n, re.sub(rf"(?<![\w.])\$?{name}\b(?!\s*[:(])", f"switch_{name}", body)) for n, body in behind]
    return piece, behind


# --- Android ----------------------------------------------------------------------------------------------

KOTLIN = "android/app/src/main/java/com/noop"
#: The lists whose entries are pages. `test_page_doors.py` fails when a new one that a screen hosts is missing here.
ANDROID_PAGES = {
    "MoreDest": "ui/forge/ForgeMoreIndex.kt", "TrainingPage": "ui/forge/ForgeTraining.kt",
    "GoalsPage": "ui/forge/ForgeGoals.kt", "FoodMorePage": "ui/forge/ForgeFoodMore.kt",
    "ForgeSettingsPage": "ui/forge/ForgeSettings.kt", "ForgeSettingsSub": "ui/forge/ForgeSettings.kt",
    "StartPage": "ui/forge/studio/ForgeStudioStart.kt", "PlanPage": "ui/forge/studio/ForgeStudioPlan.kt",
    "CycleSub": "ui/forge/ForgeCycle.kt", "LoggerSheet": "ui/forge/ForgeTraining.kt",
    "ForgeTab": "ui/forge/ForgeShell.kt", "CoachSettingsSection": "ui/CoachSettingsScreen.kt",
    "TestCentreSection": "ui/TestCentreScreen.kt", "MealPlanSheet": "ui/forge/ForgeMealPlan.kt",
}
_KT_DECL = re.compile(r"^(?:@\w+(?:\([^\n]*\))?\s+)*(?:(?:private|internal|public|override|suspend|inline|data|sealed|abstract|open|enum|const|annotation)\s+)*"
                      r"(?:fun|class|object|interface|val|var)\s+(?:<[^>\n]*>\s*)?(?:[\w<>?, *]+\.)?(\w+)", re.M)


def kotlin_pages(text: str, owner: str) -> list[str]:
    m = re.search(rf"\b(sealed interface|sealed class|enum class) {owner}\b", text)
    if not m:
        raise SystemExit(f"page_doors: {owner} is no longer declared where ANDROID_PAGES says")
    at = text.index("{", closing(text, text.index("(", m.end())) if re.match(r"\s*\(", text[m.end():]) else m.end())
    body = text[at + 1:closing(text, at) - 1]
    if m.group(1).startswith("sealed"):
        return re.findall(r"data (?:object|class) (\w+)", body)
    flat = re.sub(r"\{[^{}]*\}", "", body.split(";")[0])
    while (less := re.sub(r"\([^()]*\)", "", flat)) != flat:
        flat = less
    return re.findall(r"\b([A-Z]\w*)\b(?=\s*(?:,|$))", flat.strip())


def android(root: Path = ROOT, override: dict[str, str] | None = None) -> App:
    app, sources = App("Android"), {}
    for path in sorted((root / KOTLIN).rglob("*.kt")):
        rel = path.relative_to(root / KOTLIN).as_posix()
        if "DemoStart" not in path.name:
            sources[rel] = (override or {}).get(rel) or path.read_text(encoding="utf-8")
    raw = dict(sources)
    sources = {rel: bare(text) for rel, text in sources.items()}
    for owner, rel in ANDROID_PAGES.items():
        app.pages[owner] = kotlin_pages(sources[rel], owner)
    mention = re.compile(r"\b(" + "|".join(ANDROID_PAGES) + r")\.(\w+)\b")
    pieces: list[tuple[str, str, str]] = []
    declared = Names()
    for rel, text in sources.items():
        whole = without_ways_out(text)
        marks = [m for m in _KT_DECL.finditer(whole)]
        for m, following in zip(marks, marks[1:] + [None]):
            name, piece = m.group(1), whole[m.start():following.start() if following else len(whole)]
            declared.add(name, rel)
            pieces.append((rel, name, piece))
            if "@Composable" in m.group().split("fun ")[0] and "@Preview" not in m.group() and name[0].isupper() \
                    and re.search(r"(Page|Screen|Sheet|View|Editor|Destination|Route)$", name):
                app.screens[(name, rel)] = rel
    for rel, name, piece in pieces:
        if name in ANDROID_PAGES:
            continue
        node = declared.node(name, rel)
        piece, behind = switches(piece, _KT_SWITCH, r"(?:\bif \(NAME(?: && [^()\n]*)?\)|(?<![\w.])(?=[A-Z]\w+\(NAME[,)]))")
        on = {n for n, _ in behind}
        for switch, body in behind:
            body = _branches_kotlin(app, body, mention, declared, rel, node, on)
            _link(app, f"{node}#{switch}", body, mention, declared, rel, node, on)
        piece = _branches_kotlin(app, piece, mention, declared, rel, node, on)
        _link(app, node, piece, mention, declared, rel, node, on)
        if re.search(r":\s*(?:ComponentActivity|FragmentActivity|AppCompatActivity|Application|\w*Service|\w*Receiver|\w*Worker|GlanceAppWidget)\b", piece):
            app.roots.add(declared.node(name, rel))
    _settle(app, declared)
    # A page of the shared table: its row leads to the page, on the tab whose list it stands in.
    rows = raw["ui/forge/ForgeMoreIndex.kt"].split("enum class MoreDest(")[1]
    for entry in re.split(r"\n    (?=[A-Z]\w*\()", rows):
        if (page := re.search(r"\bpage = \"(\w+)\"", entry)) and (dest := re.match(r"(\w+)\(", entry)):
            app.edges[f"row.{page.group(1)}"].add(f"MoreDest.{dest.group(1)}")
    _shared_rows(app, root, "ForgeAllInGroups")
    return app


def _settle(app: App, declared: Names):
    """Names the screens and roots found while the files were still being read."""
    app.screens = {declared.node(name, rel): rel for name, rel in app.screens}
    app.roots = {declared.node(*r) if isinstance(r, tuple) else r for r in app.roots}


def _branches_kotlin(app, piece, mention, declared, rel, home, on) -> str:
    """Hangs each `Page -> screen` branch on its page, and takes it out of the screen that hosts it."""
    head = re.compile(r"(?:^|(?<=\n))[ \t]*(?:is\s+)?(?:\w+\.)*(?:" + mention.pattern + r"(?:\s*,\s*(?:is\s+)?)?)+[ \t]*->", re.M)
    for m in reversed(list(head.finditer(piece))):
        at = m.end()
        while at < len(piece) and piece[at] in " \t\n":
            at += 1
        if at < len(piece) and piece[at] == "{":
            end = closing(piece, at)
        else:
            end, i = None, at
            while end is None:
                n = re.compile(r"[({\[\n]").search(piece, i)
                if not n:
                    end = len(piece)
                elif n.group() == "\n":
                    end = n.start()
                else:
                    i = closing(piece, n.start())
        body = piece[at:end]
        for owner, page in mention.findall(m.group()):
            _link(app, f"{owner}.{page}", body, mention, declared, rel, home, on)
        piece = cut(piece, m.start(), end)
    return piece


def _link(app, node, body, mention, declared, rel, home, on):
    body = re.sub(r"(?:[!=]=|\bis|\bin)\s*(?:\w+\.)*" + mention.pattern + r"\b", " ", body)
    for owner, page in mention.findall(body):
        # The search lists every page (`MoreDest.entries`). It finds what is already lost, so it is no way in.
        if page == "entries" and owner != "MoreDest":
            for each in app.pages[owner]:
                app.edges[f"{owner}.entries"].add(f"{owner}.{each}")
        app.edges[node].add(f"{owner}.{page}")
        app.files[rel].add(f"{owner}.{page}")
    app.edges[node].update(declared.meant(body, rel) - {node})
    app.edges[node].update(f"{home}#{n}" for n in re.findall(r"\bswitch_(\w+)", body) if n in on)


# --- the table both phones share ----------------------------------------------------------------------------

def shared_lists(root: Path = ROOT) -> dict[str, list[str]]:
    text = bare((root / "Strand/Data/AppPages.swift").read_text(encoding="utf-8"))
    at = text.index("{", text.index("func groups(_ tab: Tab)"))
    body = text[at:closing(text, at)]
    found: dict[str, list[str]] = {}
    marks = list(re.finditer(r"\bcase \.(\w+):", body))
    for m, following in zip(marks, marks[1:] + [None]):
        found[m.group(1)] = re.findall(r"Row\(id: \.(\w+)", body[m.end():following.start() if following else None])
    return found


def _shared_rows(app: App, root: Path, host: str):
    for path in (root / "Strand/Data/PageReady").glob("*.swift"):
        app.not_ready.update(re.findall(r"static let (\w+)(?:: Bool)? = false", path.read_text(encoding="utf-8")))
    for rows in shared_lists(root).values():
        app.edges[host].update(f"row.{r}" for r in rows)


# --- iPhone -----------------------------------------------------------------------------------------------

IPHONE_PAGES = {
    "ForgeRoute": "StrandiOS/Forge/ForgeChargeDetailView.swift", "MoreDestination": "StrandiOS/App/RootTabView.swift",
    "TabRoute": "Strand/App/TabRoute.swift", "GoalsRoute": "Strand/Screens/Goals/GoalsOverviewView.swift",
    "SettingsPage": "Strand/Screens/SettingsSearchCatalog.swift", "SettingsSubpage": "Strand/Screens/SettingsSubpage.swift",
    "SettingsSheet": "Strand/Screens/SettingsSheet.swift", "ForgeYouRoute": "StrandiOS/Forge/ForgeYouView.swift",
    "ForgeSettingsRoute": "StrandiOS/Forge/ForgeSettingsView.swift", "SoberSheet": "StrandiOS/Forge/Sober/SoberSheets.swift",
    "MedicationSheet": "StrandiOS/Forge/Medication/MedicationSheets.swift",
}
_SW_DECL = re.compile(r"^(?:@\w+(?:\([^\n]*\))?\s+)*(?:(?:private|fileprivate|internal|public|final|indirect)\s+)*"
                      r"(struct|class|enum|actor|extension|func|let|var|protocol)\s+(\w+)", re.M)


def swift_pages(text: str, owner: str) -> list[str]:
    m = re.search(rf"\benum {owner}\b[^{{]*\{{", text)
    if not m:
        raise SystemExit(f"page_doors: {owner} is no longer declared where IPHONE_PAGES says")
    names: list[str] = []
    for line in re.findall(r"^    case ([^:\n]+(?:\([^\n]*\))?[^:\n]*)$", text[m.end():closing(text, m.end() - 1)], flags=re.M):
        while (less := re.sub(r"\([^()]*\)", "", line)) != line:
            line = less
        names += [n.group(1) for part in line.split(",") if (n := re.match(r"\s*`?(\w+)", part))]
    return names


class Shorts:
    """Which list a short `.food` means. SwiftUI has a `.body` and a `.data` of its own, so a short name counts only where
    the source says that a page is expected: an argument, a variable or a result declared with that list's type. A place
    this misses shows up as a page without a way in, which is loud, rather than as a way that is not there."""

    def __init__(self, sources: dict[str, str]):
        lists = "|".join(IPHONE_PAGES)
        self.takes: dict[str, set[str]] = defaultdict(set)
        typed = [rf"\b(\w+)\s*:\s*(?:@\w+\s+)*\[?(?:\w+\s*:\s*)?(?:Binding<)?({lists})\b(?!\s*\.)",  # route: ForgeRoute, $sheet
                 rf"\bfunc (\w+)(?:<[^>]*>)?\(\s*_ \w+: ({lists})\b", rf"\bcase (\w+)\(({lists})\b",
                 rf"\b(\w+)\s*:\s*(?:@\w+\s+)*\(*(?:_ \w+: )?({lists})\)? *(?:, *[\w: ]+)*\)? *->"]          # open: (ForgeRoute) -> Void
        for text in sources.values():
            for pattern in typed:
                for name, owner in re.findall(pattern, text):
                    self.takes[name].add(owner)
            # `Row(_ title: String, _ page: ForgeRoute)`: a later argument without a label
            for name, args in re.findall(r"\bfunc (\w+)(?:<[^>]*>)?\(([^{]*?)\)(?=[^)]*\{)", text):
                self.takes[name].update(re.findall(rf"\b_ \w+: \[?({lists})\b", args))
            for struct in re.finditer(r"\bstruct (\w+)[^{\n]*\{", text):
                body = text[struct.end():closing(text, struct.end() - 1)]
                for args in re.findall(r"\binit\(([^{]*)\{", body):
                    self.takes[struct.group(1)].update(re.findall(rf"\b_ \w+: \[?({lists})\b", args))
        self.result = re.compile(rf"\b(?:var \w+|func [^{{\n]*?\)[^{{\n]*?->|let \w+)\s*:?\s*\[?(?:\w+\s*:\s*)?({lists})\b[^{{\n=.]*(?:=\s*)?([{{\[])")

    def regions(self, text: str) -> list[tuple[int, int, str]]:
        return [(m.end() - 1, closing(text, m.end() - 1), m.group(1)) for m in self.result.finditer(text)]

    def owners(self, text: str, at: int, regions) -> set[str]:
        depth, i, stop = 0, at - 1, max(0, at - 1500)
        end_of_label = at
        while i >= stop:
            c = text[i]
            if c in ")]}":
                depth += 1
            elif c in "([{":
                if depth:
                    depth -= 1
                elif c == "{":
                    break
                else:
                    label = re.match(r"\s*(\w+)\s*:", text[i + 1:end_of_label])
                    if label and self.takes.get(label.group(1)):
                        return self.takes[label.group(1)]
                    name = re.search(r"(\w+)(?:<\w+>)?$", text[max(0, i - 60):i])
                    if c == "(" and name:
                        return self.takes.get(name.group(1), set()) if not label else set()
                    end_of_label = i
            elif not depth and c == "," :
                label = re.match(r"\s*(\w+)\s*:", text[i + 1:end_of_label])
                if label:
                    return self.takes.get(label.group(1), set())
                end_of_label = i
            elif not depth and c == "=" and text[i - 1] not in "=!<>" and text[i + 1] not in "=":
                before = text[max(0, i - 80):i]
                name = re.search(r"\b(?:let|var) (\w+)\s*:[^=\n]*$", before) or re.search(r"(\w+)\s*$", before)
                return self.takes.get(name.group(1), set()) if name else set()
            elif not depth and c == "\n" and (label := re.match(r"\s*(\w+)\s*:", text[i + 1:end_of_label])):
                return self.takes.get(label.group(1), set())
            elif not depth and c == "\n" and not re.match(r"\s*[?:.&|]", text[i + 1:at + 2]):
                break
            i -= 1
        return {owner for start, end, owner in regions if start <= at < end}


def iphone(root: Path = ROOT, override: dict[str, str] | None = None) -> App:
    app, sources = App("iPhone"), {}
    for top in ("StrandiOS", "Strand"):
        for path in sorted((root / top).rglob("*.swift")):
            rel = path.relative_to(root).as_posix()
            if "Demo" not in path.name:
                sources[rel] = (override or {}).get(rel) or path.read_text(encoding="utf-8")
    sources = {rel: _shipping(bare(text)) for rel, text in sources.items()}
    # Where a row of the shared table goes. The table itself opens nothing, so it is taken out of the walk.
    rows, navigation = re.compile(r"case \.(\w+): return \.(forge|tab|more)\(\.(\w+)[^\n]*"), "StrandiOS/Forge/ForgeNavigation.swift"
    table = rows.findall(sources[navigation])
    sources[navigation] = rows.sub("", sources[navigation])
    for owner, rel in IPHONE_PAGES.items():
        app.pages[owner] = swift_pages(sources[rel], owner)
    owners = defaultdict(list)
    for owner, pages in app.pages.items():
        for page in pages:
            owners[page].append(owner)
    pieces, declared = [], Names()
    for rel, text in sources.items():
        whole = without_ways_out(text)
        marks = list(_SW_DECL.finditer(whole))
        for m, following in zip(marks, marks[1:] + [None]):
            kind, name = m.groups()
            piece = whole[m.start():following.start() if following else len(whole)]
            pieces.append((rel, name, piece))
            declared.add(name, rel)
            if kind == "struct" and re.search(r":.*\bView\b", piece[:piece.find("{")], re.S) \
                    and re.search(r"(Page|Screen|Sheet|View|Editor|Host)$", name):
                app.screens[(name, rel)] = rel
            if re.search(r"@main|@UIApplicationDelegateAdaptor", whole[max(0, m.start() - 40):m.end()]):
                app.roots.add((name, rel))
    short = re.compile(r"(?<![\w)\]?!])\.(" + "|".join(sorted(owners, key=len, reverse=True)) + r")\b")
    long = re.compile(r"\b(" + "|".join(IPHONE_PAGES) + r")\.(\w+)\b")

    shorts = Shorts(sources)

    def link(node, body, rel, home, on):
        body = re.sub(r"[!=]=\s*(?:\w+)?\.\w+", " ", body)
        for owner, page in long.findall(body):
            if page == "allCases":
                app.edges[f"{owner}.allCases"].update(f"{owner}.{p}" for p in app.pages[owner])
            app.edges[node].add(f"{owner}.{page}")
            app.files[rel].add(f"{owner}.{page}")
        regions = shorts.regions(body)
        for m in short.finditer(body):
            page = m.group(1)
            for owner in shorts.owners(body, m.start(), regions):
                if page in app.pages[owner]:
                    app.edges[node].add(f"{owner}.{page}")
                    app.files[rel].add(f"{owner}.{page}")
        app.edges[node].update(declared.meant(body, rel) - {node})
        app.edges[node].update(f"{home}#{n}" for n in re.findall(r"\bswitch_(\w+)", body) if n in on)

    case = re.compile(r"\bcase\s+((?:let\s+)?\.[^:\n]*(?:,\s*\n\s*\.[^:\n]*)*):")
    after_case = re.compile(r"\n\s*(?:case\b[^\n]*:|default:|@unknown default:|\})")
    presented = r"\.(?:sheet|fullScreenCover|navigationDestination|popover)\(isPresented: \$NAME(?:, onDismiss: [^{}\n]*)?\)"
    for rel, name, piece in pieces:
        home = declared.node(name, rel)
        piece, behind = switches(piece, _SW_SWITCH, presented)
        on = {n for n, _ in behind}
        for switch, body in behind:
            link(f"{home}#{switch}", body, rel, home, on)
        hosts = {o for o in IPHONE_PAGES if o == name or re.search(rf"\b{o}\b", piece)}
        # The branches of a switch over a page list belong to the page they draw.
        for m in reversed(list(case.finditer(piece))):
            named = [p for p in re.findall(r"\.(\w+)", re.sub(r"\([^()]*\)", "", m.group(1))) if p in owners]
            if not any(owner in hosts for page in named for owner in owners[page]):
                continue
            after = after_case.search(piece, m.end())
            end = after.start() if after else len(piece)
            for page in named:
                for owner in owners[page]:
                    if owner in hosts:
                        link(f"{owner}.{page}", piece[m.end():end], rel, home, on)
            piece = cut(piece, m.start(), end)
        link(home, piece, rel, home, on)
    _settle(app, declared)
    for page, kind, target in table:
        app.edges[f"row.{page}"].add({"forge": "ForgeRoute", "tab": "TabRoute", "more": "MoreDestination"}[kind] + "." + target)
    _shared_rows(app, root, "ForgeAllIn")
    return app


@lru_cache(maxsize=None)
def _shipping(text: str) -> str:
    """Without the code only a debug build has."""
    return re.sub(r"#if DEBUG\b.*?(?:#else|#endif)", "", text, flags=re.S)


def ways_to_shared(app: App) -> dict[str, bool]:
    """For every page of the table both phones share: does a way lead to it, the search aside?"""
    closed = set(app.closed_off()) - {n for n, why in KNOWN[app.name].items() if re.fullmatch(r"\w+\.\w+", why)}
    return {node[4:]: not targets <= closed for node, targets in app.edges.items() if node.startswith("row.") and targets}


#: Pages of the shared table that one phone does not have, with the reason.
ONE_PHONE = {
    "automations": "iPhone: Shortcuts automations", "siri": "iPhone: Siri", "shortcutsExport": "iPhone: Shortcuts",
}


def differences(a: App, b: App) -> list[str]:
    """The shared pages a wearer can reach on one phone and not on the other."""
    one, two = ways_to_shared(a), ways_to_shared(b)
    actions = {"addDevice", "addSleep", "arrangeToday", "startWorkout", "status"}
    return [f"{page}: {a.name} {_said(one.get(page))}, {b.name} {_said(two.get(page))}"
            for page in sorted((set(one) | set(two)) - actions - set(ONE_PHONE)) if one.get(page) != two.get(page)]


def _said(way: bool | None) -> str:
    return {True: "has a way in", False: "only by search", None: "has no such page"}[way]


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--into", help="only list what leads to this page or screen, e.g. MoreDest.Food")
    ap.add_argument("--staged", action="store_true", help="return at once unless a screen or the shared table is staged")
    args = ap.parse_args()
    if args.staged:
        staged = subprocess.run(["git", "diff", "--cached", "--name-only"], cwd=ROOT, capture_output=True, text=True).stdout
        if not re.search(rf"^(?:Strand/|StrandiOS/|{KOTLIN}/).*\.(?:swift|kt)$|^Tools/page_doors\.py$", staged, re.M):
            return 0
    phones = (android(), iphone())
    if args.into:
        for app in phones:
            print(app.name, sorted(n for n, to in app.edges.items() if args.into in to))
        return 0
    failed = 0
    for app in phones:
        lost, vain = app.unexplained(), app.explained_in_vain()
        print(f"{app.name}: {len(app.screens) + sum(map(len, app.pages.values()))} pages and screens, "
              f"{len(lost)} without a way in, {len(KNOWN[app.name])} known")
        for name in lost:
            print(f"  no way in: {name}  {app.screens.get(name, '')}")
        for name in vain:
            print(f"  take it out of KNOWN: {name}")
        failed += len(lost) + len(vain)
    unequal = differences(*phones)
    print(f"both phones: {len(unequal)} pages reachable on one only")
    for line in unequal:
        print("  " + line)
    if failed or unequal:
        print("Link the page again, or remove it with its last link. An intended exception goes into KNOWN or ONE_PHONE "
              "in Tools/page_doors.py, with its reason.")
    return 1 if failed or unequal else 0


if __name__ == "__main__":
    sys.exit(main())
