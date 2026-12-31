"""Every view that reads something of `Repository` follows it.

`Repository` publishes its caches; the counters that move many times during a strap sync live in `RepositoryRevisions`
and redraw only the views that name them with `@WatchedRepository`. Reading a counter without naming it compiles and
then shows an old value until something else redraws the view, so this test reads the sources and compares, per view,
the signals it names with the members it reads. Behaviour of the relay itself: `StrandTests/RepositoryWatchTests.swift`.
"""
import re
import unittest
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REFRESH = {"refresh"}
MOVED = {"analysis", "energy"}  # plus every `data.<kind>`: never seen through `@EnvironmentObject`

# Members a body can read, and the signal that says they changed. A method that reads the database is not listed: it
# runs in a task, and the task's key is what has to be followed.
MEMBERS = {
    **{name: REFRESH for name in (
        "days", "today", "sleeps", "importedSleep", "restTraits", "chargeBaselines", "vitalRows", "freshness", "loaded",
        "refreshSeq", "habitualMidsleepSec", "effortRestingHRToday", "cachedTodayRings", "vitalMetricRows",
        "scoreProvenanceTag", "scoreProvenanceTags", "appleHealthLoadedSeq", "insightsLoadedSeq", "sleepPresentation")},
    "trainingGuidance": {"guidance"},
    "readinessLoadContext": {"loads"},
    "sessionTitles": {"titles"},
    "sleepPresentationRevision": {"sleepEdits"},
    "dismissedSleepManagementWindows": {"sleepEdits"},
    "hydrationSeq": {"hydration"},
    "cycleTrackingSeq": {"cycle"},
    "workoutAnnotationRevision": {"workoutNotes"},
    "analysisRevision": {"analysis"},
    "energyPresentationRevision": {"energy"},
    "derivedReload": {"refresh", "analysis", "energy"},
}
ANY_SIGNAL = {"deviceId", "importedReadIds", "computedReadIds"}  # and activeDevice…, part of every signal
KINDS = "sleep|workouts|strength|soreness|daily|body|food|energy|series|journal|profile"
SLEEP_PAGES = {"refresh", "sleepEdits", "data.sleep", "data.daily", "data.series"}
HELPERS = {
    r"SleepPresentationRevision\(repo:": SLEEP_PAGES,
    r"DashboardLoadKey\(repo:": SLEEP_PAGES | {"loads"},
    r"TrendsPageStore\.key\(": {"refresh", "data.daily", "data.series", "data.sleep", "data.journal", "data.body"},
}
WIDER = {"derived": {"refresh", "analysis", "energy"}, "sleepPages": SLEEP_PAGES}

TYPE = re.compile(r"^(\s*)(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:private|fileprivate|public|internal|final|indirect)\s+)*"
                  r"(struct|class|enum|extension|actor)\s+(\w+)")
OBSERVED = re.compile(r"@(?:EnvironmentObject|ObservedObject)\b[^\n]*\bvar\s+(\w+)\s*:\s*Repository\b")
WATCHED = re.compile(r"@WatchedRepository(?:\((.*?)\))?\s+(?:private\s+)?var\s+(\w+)\s*:\s*Repository\b")


def strip_comments(line):
    return re.sub(r"(?<!:)//.*$", "", line)


def types(text):
    """(name, own lines without the types nested in it) of every type and extension in one file."""
    lines = [strip_comments(line) for line in text.split("\n")]
    spans = []
    for i, line in enumerate(lines):
        m = TYPE.match(line)
        if not m:
            continue
        closing = re.compile(r"^\s{%d}\}" % len(m.group(1)))
        one_line = line.rstrip().endswith("}") and line.count("{") == line.count("}")
        end = i if one_line else next((j for j in range(i + 1, len(lines)) if closing.match(lines[j])), len(lines) - 1)
        spans.append((m.group(3), i, end))
    for name, a, b in spans:
        inner = [(x, y) for _, x, y in spans if x > a and y <= b]
        yield name, a, "\n".join(lines[k] for k in range(a, b + 1) if not any(x <= k <= y for x, y in inner))


def signals(argument):
    out = set()
    for m in re.finditer(r"\.data\(\.(%s)\)|\.(\w+)" % KINDS, argument or ""):
        if m.group(1):
            out.add("data." + m.group(1))
        else:
            out |= WIDER.get(m.group(2), {m.group(2)})
    return out


def needs(text, variables):
    """The signals a view's text reads, and whether it reads the active device."""
    out, device = set(), False
    for variable in variables:
        for m in re.finditer(r"\b%s\.(\w+)" % variable, text):
            member = m.group(1)
            out |= MEMBERS.get(member, set())
            device |= member in ANY_SIGNAL or member.startswith("activeDevice") or member.startswith("activeStrap")
        for m in re.finditer(r"\b%s\.(reloadKey(?:WithCaches)?)\(([^)]*)\)" % variable, text):
            out |= {"data." + kind for kind in re.findall(r"\.(%s)\b" % KINDS, m.group(2))}
            if m.group(1) == "reloadKeyWithCaches":
                out.add("refresh")
        for m in re.finditer(r"\b%s\.dataRevisions(?:\[\.(%s)\]|\.key\(([^)]*)\)|\.(%s)\b)?" % (variable, KINDS, KINDS), text):
            found = re.findall(KINDS, " ".join(g for g in m.groups() if g))
            out |= {"data." + kind for kind in found} or {"data.any"}
    for pattern, wanted in HELPERS.items():
        if re.search(pattern, text):
            out |= wanted
    return out, device


def views():
    """Per type name: the place it holds a repository, what it follows and what it and its extensions read."""
    bodies, holders = defaultdict(list), {}
    for folder in ("Strand", "StrandiOS"):
        for path in sorted((ROOT / folder).rglob("*.swift")):
            text = path.read_text(encoding="utf-8")
            for name, line, own in types(text):
                bodies[name].append((path, own))
                observed = OBSERVED.findall(own)
                watched = WATCHED.findall(own)
                if observed or watched:
                    holders[(path, name)] = (line + 1, observed, watched)
    for (path, name), (line, observed, watched) in holders.items():
        # A private type is only extended in its own file; another file's type of the same name is another type.
        shared = sum(1 for p, n in holders if n == name) == 1
        text = "\n".join(own for p, own in bodies[name] if shared or p == path)
        yield f"{path.relative_to(ROOT)}:{line} {name}", text, observed, watched


class RepositoryWatchTests(unittest.TestCase):
    maxDiff = None

    def test_every_view_follows_what_it_reads(self):
        problems, seen = [], 0
        for place, text, observed, watched in views():
            seen += 1
            wanted, device = needs(text, observed + [v for _, v in watched])
            followed = set().union(*(signals(a) for a, _ in watched)) if watched else set()
            if observed:
                missing = {s for s in wanted if s in MOVED or s.startswith("data.")} - followed
            else:
                missing = wanted - followed
                if device and not followed:
                    missing = missing | {"refresh (reads the active device)"}
            if missing:
                problems.append(f"{place} reads {sorted(missing)} without following it")
        self.assertGreater(seen, 200, "the scan found almost no views: its patterns no longer match the sources")
        self.assertEqual(problems, [], "\nName the signals in @WatchedRepository(…):\n" + "\n".join(problems))

    def test_a_watched_repository_handed_on_is_followed_or_listed(self):
        """A helper that gets the whole repository can read anything of it. Such a view follows `.refresh`, or it is
        listed here with what the helper does."""
        problems = []
        for place, text, observed, watched in views():
            name = place.split()[-1]
            if observed or not watched or "refresh" in set().union(*(signals(a) for a, _ in watched)):
                continue
            for _, variable in watched:
                if re.search(r"[(,:]\s*%s\s*[,)]" % variable, text) and name not in HANDS_ON:
                    problems.append(f"{place} hands its repository on")
        self.assertEqual(problems, [])

    def test_the_fast_counters_have_one_writer(self):
        source = (ROOT / "Strand/Data/Repository.swift").read_text(encoding="utf-8")
        for call in ("revisions.publish(", "revisions.bumpAnalysis(", "revisions.bumpEnergy("):
            self.assertIn(call, source)
            elsewhere = [str(p.relative_to(ROOT)) for folder in ("Strand", "StrandiOS")
                         for p in (ROOT / folder).rglob("*.swift")
                         if p.name != "Repository.swift" and call in p.read_text(encoding="utf-8")]
            self.assertEqual(elsewhere, [], call)


# Views without `.refresh` that hand the repository on, and why nothing they draw can go stale.
HANDS_ON = {
    "ForgeRecordDaySlot": "read in a button; what it draws is handed in",
    "ForgeRepCounterPage": "read in a task that runs again with new sets",
    "RepCounterHero": "read in a button; what it draws is handed in",
    "RepCounterRow": "read in a button; what it draws is handed in",
    "RepCounterSettingsRows": "read in a button; what it draws is handed in",
    "RepCounterUndo": "read in a button; what it draws is handed in",
    "ForgeRepCounterCard": "read in a task that runs again with new sets",
    "ForgeSkillLaddersPage": "read in a task that runs again with new sets",
    "SkillPlaceSheet": "read in a task and a button; the sheet reads itself anew when it opens",
    "ActivityStatusQuickSheet": "read once after the status was set, to ask about the plan; the last step reads for itself",
    "StudioMoveDaySheet": "read in tasks and buttons; the plan it moves is the one it was opened with",
    "StudioWalkBreaksSheet": "read in a task and its buttons; the sheet reads itself anew when it opens",
    "SleepHRChart": "read in the task that loads a night's second curve, keyed by the night and its readings",
    "ForgeStageLanes": "read in the task that loads a night's second curve, keyed by the night",
    "FoodFastingCard": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeFastingQuestion": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeMealPlanPage": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeShoppingListPage": "opened with in a task; the list follows its own ticks",
    "ForgeFoodView": "read in a task or a button, or handed to a child view that follows it itself",
    "DietPlanView": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeLogSheet": "read in tasks and the fast's button; the sheet reads itself anew when it opens",
    "ForgeQuickLogCard": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeStrengthView": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeMusclesView": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeAgeLessWidget": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeAgeLessWideWidget": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeWidgetGallery": "handed to the sheets and tiles it opens",
    "ForgeModeOfferLine": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeStrapClockTicker": "read in its minute loop",
    "StrengthTestWeekCard": "read in a task that runs again with new workouts and sets",
    "StrengthOffersCard": "read in a task or a button, or handed to a child view that follows it itself",
    "StudioActiveCard": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeProgrammesPage": "read in a task that runs again on the way back, or handed to the plan it opens",
    "ForgeProgrammePage": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeMovementCheckPage": "read in a task or a button, or handed to a child view that follows it itself",
    "ForgeYearInSportPage": "read in a task that runs again with new workouts and sets",
    "MedalCollectionView": "read in a task that runs again with new workouts and sets",
    "MedalsWithinReach": "read in a task that runs again with new workouts and sets",
    "ForgeNextSessionWidget": "read in a task that runs again with new workouts and sets",
    "LumenSessionCard": "read in a task that runs again with new workouts and sets",
    "StudioGuidedSessionView": "read in a task and when the session is saved; what it draws is its own run",
    "WeekSuggestionCard": "read in a task that runs again with new workouts and sets",
    "YearInSportRow": "read in a task that runs again with new workouts and sets",
    "MedalLine": "read in a task that runs when the workout is saved",
    "YearSportLetterLink": "read in a task when the letter opens",
    "ForgeAgeLessPlanButton": "read in a task or a button, or handed to a child view that follows it itself",
    "StudioWeightCard": "read in a task or a button, or handed to a child view that follows it itself",
    "StudioFirstCard": "read in a task or a button, or handed to a child view that follows it itself",
}


if __name__ == "__main__":
    unittest.main()
