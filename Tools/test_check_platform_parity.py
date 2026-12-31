"""Tests for check_platform_parity.py, the per-commit iOS/Android gate (docs/fork/AGENT_RULES.md)."""
import contextlib
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

import check_platform_parity as cpp

MINI_MAP = {
    "enforced_from": "2000-01-01T00:00:00Z",
    "groups": {
        "today": {
            "ios": ["StrandiOS/Forge/ForgeToday*.swift"],
            "android": ["android/forge/ForgeToday*.kt"],
        },
        "food": {
            "ios": ["StrandiOS/Forge/Food/**"],
            "android": ["android/forge/ForgeFood*.kt"],
        },
    },
}


def mini_map(tmp: Path) -> dict:
    path = tmp / "map.json"
    path.write_text(json.dumps(MINI_MAP), encoding="utf-8")
    return cpp.load_map(path)


class GlobTests(unittest.TestCase):
    def test_single_star_stays_in_one_folder(self):
        r = cpp.glob_to_regex("StrandiOS/Forge/ForgeToday*.swift")
        self.assertTrue(r.match("StrandiOS/Forge/ForgeTodayView.swift"))
        self.assertFalse(r.match("StrandiOS/Forge/ForgeToday/Inner.swift"))
        self.assertFalse(r.match("StrandiOS/Forge/ForgeTodayView.swift.orig"))

    def test_double_star_crosses_folders(self):
        r = cpp.glob_to_regex("StrandiOS/Forge/Food/**")
        self.assertTrue(r.match("StrandiOS/Forge/Food/Plan/FoodPlanView.swift"))
        self.assertFalse(r.match("StrandiOS/Forge/FoodOther.swift"))


class EvaluateTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.map = mini_map(Path(self.tmp.name))

    def tearDown(self):
        self.tmp.cleanup()

    def test_ios_change_alone_fails(self):
        self.assertEqual(cpp.evaluate(["StrandiOS/Forge/ForgeTodayView.swift"], "feat: x", self.map), ["today"])

    def test_ios_and_android_together_pass(self):
        files = ["StrandiOS/Forge/ForgeTodayView.swift", "android/forge/ForgeTodayTile.kt"]
        self.assertEqual(cpp.evaluate(files, "feat: x", self.map), [])

    def test_android_of_another_group_does_not_count(self):
        files = ["StrandiOS/Forge/ForgeTodayView.swift", "android/forge/ForgeFood.kt"]
        self.assertEqual(cpp.evaluate(files, "feat: x", self.map), ["today"])

    def test_explaining_lines_pass(self):
        files = ["StrandiOS/Forge/Food/Plan/X.swift"]
        self.assertEqual(cpp.evaluate(files, "fix: x\n\nAndroid: iOS camera only", self.map), [])
        self.assertEqual(cpp.evaluate(files, "fix: x\n\nandroid-follow-up: same label", self.map), [])

    def test_empty_or_commented_line_does_not_pass(self):
        files = ["StrandiOS/Forge/Food/X.swift"]
        self.assertEqual(cpp.evaluate(files, "fix: x\n\nAndroid:   ", self.map), ["food"])
        self.assertEqual(cpp.evaluate(files, "fix: x\n# Android: example", self.map), ["food"])

    def test_an_iphone_only_group_asks_for_no_android_side(self):
        self.map["groups"]["food"]["iphone_only"] = "no such device"
        self.assertEqual(cpp.evaluate(["StrandiOS/Forge/Food/X.swift"], "fix: x", self.map), [])

    def test_unmapped_files_pass(self):
        self.assertEqual(cpp.evaluate(["Packages/StrandCore/X.swift"], "fix", self.map), [])

    def test_failure_text_names_the_limit(self):
        text = cpp.failure_text(["today"], self.map, "this commit")
        self.assertIn("android/forge/ForgeToday*.kt", text)
        self.assertIn("file paths only", text)


class RepositoryMapTests(unittest.TestCase):
    """The real map: a rename of a mapped file must break here, not silently switch the gate off."""

    def test_every_glob_matches_a_tracked_file(self):
        screen_map = cpp.load_map()
        self.assertEqual(cpp.map_problems(screen_map, cpp.tracked_files()), [])

    def test_map_carries_an_enforcement_date(self):
        cpp._enforced_from(cpp.load_map())


class GitRangeTests(unittest.TestCase):
    """Range and debt modes against a throwaway repository."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self.tmp.name)
        self._git("init", "-q", "-b", "main")
        self._git("config", "user.name", "t")
        self._git("config", "user.email", "t@example.invalid")
        self._git("config", "core.hooksPath", "/dev/null")
        self.old_root = cpp.ROOT
        cpp.ROOT = self.repo
        self.map = mini_map(self.repo)
        self.base = self._commit({"README": "x"}, "init")

    def tearDown(self):
        cpp.ROOT = self.old_root
        self.tmp.cleanup()

    def _git(self, *args):
        env = dict(os.environ, GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1")
        return subprocess.run(["git", *args], cwd=self.repo, check=True, capture_output=True, text=True,
                              env=env).stdout

    def _commit(self, files: dict, message: str) -> str:
        for name, body in files.items():
            path = self.repo / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(body, encoding="utf-8")
            self._git("add", name)
        self._git("commit", "-q", "-m", message)
        return self._git("rev-parse", "HEAD").strip()

    def test_a_new_ios_screen_in_no_group_is_refused_whatever_the_message_says(self):
        for name in ("StrandiOS/Forge/Elsewhere.swift", "StrandiOS/Forge/Food/New.swift"):
            path = self.repo / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("x", encoding="utf-8")
            self._git("add", name)
        message = self.repo / "msg"
        message.write_text("feat: x\n\nAndroid: nothing\n", encoding="utf-8")
        with contextlib.redirect_stderr(io.StringIO()) as said:
            self.assertEqual(cpp.check_commit_msg(str(message), self.map), 1)
        self.assertIn("Elsewhere.swift", said.getvalue())
        self.assertNotIn("Food/New.swift", said.getvalue())
        self._git("rm", "-q", "--cached", "StrandiOS/Forge/Elsewhere.swift")
        self.assertEqual(cpp.check_commit_msg(str(message), self.map), 0)

    def test_a_screen_moved_out_of_its_group_is_new_in_the_hook_and_in_a_range(self):
        body = "a line of a screen\n" * 40
        self._commit({"StrandiOS/Forge/ForgeTodayView.swift": body, "android/forge/ForgeToday.kt": "b"}, "feat")
        base = self._git("rev-parse", "HEAD").strip()
        self._git("mv", "StrandiOS/Forge/ForgeTodayView.swift", "StrandiOS/Forge/Elsewhere.swift")
        message = self.repo / "msg"
        message.write_text("refactor: x\n\nAndroid: nothing\n", encoding="utf-8")
        with contextlib.redirect_stderr(io.StringIO()) as said:
            self.assertEqual(cpp.check_commit_msg(str(message), self.map), 1)
            self._git("commit", "-q", "-m", "refactor: x\n\nAndroid: nothing")
            self.assertEqual(cpp.check_range(f"{base}..HEAD", self.map), 1)
        self.assertEqual(said.getvalue().count("  - StrandiOS/Forge/Elsewhere.swift"), 2)
        self._git("mv", "StrandiOS/Forge/Elsewhere.swift", "StrandiOS/Forge/ForgeTodayView.swift")
        self._git("commit", "-q", "-m", "refactor: back\n\nAndroid: nothing")
        self.assertEqual(cpp.check_range(f"{base}..HEAD", self.map), 0)

    def test_range_fails_on_ios_only_commit(self):
        self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a"}, "feat: today")
        self.assertEqual(cpp.check_range(f"{self.base}..HEAD", self.map), 1)

    def test_range_passes_with_android_side(self):
        self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a", "android/forge/ForgeToday.kt": "b"}, "feat")
        self.assertEqual(cpp.check_range(f"{self.base}..HEAD", self.map), 0)

    def _merge_a_branch(self, email: str, merge_message: str) -> int:
        """A branch with one iPhone-only commit by `email`, merged with `merge_message`; what the gate says."""
        main = self._git("rev-parse", "--abbrev-ref", "HEAD").strip()
        self._git("checkout", "-q", "-b", "theirs")
        self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a"}, "perf: today")
        self._git("commit", "-q", "--amend", "--no-edit", "--author", f"Someone <{email}>")
        self._git("checkout", "-q", main)
        self._git("merge", "-q", "--no-ff", "-m", merge_message, "theirs")
        return cpp.check_range(f"{self.base}..HEAD", self.map)

    def test_the_merge_answers_for_an_outside_commit(self):
        self.assertEqual(self._merge_a_branch("a@example.com", "merge: #1\n\nAndroid: nothing, SwiftUI only"), 0)

    def test_an_outside_commit_without_any_line_fails(self):
        self.assertEqual(self._merge_a_branch("a@example.com", "merge: #1"), 1)

    def test_a_merge_does_not_answer_for_a_commit_of_our_own(self):
        self.assertEqual(self._merge_a_branch(cpp.OWN_EMAIL, "merge: x\n\nAndroid: nothing, SwiftUI only"), 1)

    def test_a_later_commit_answers_for_an_earlier_one_by_name(self):
        sha = self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a"}, "feat: today")
        self._commit({"docs/x.md": "1"}, f"docs: late\n\nAndroid-for: {sha[:10]} the core draws it for both")
        self.assertEqual(cpp.check_range(f"{self.base}..HEAD", self.map), 0)

    def test_a_late_answer_is_listed_among_the_claims(self):
        sha = self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a"}, "feat: today")
        self._commit({"docs/x.md": "1"}, f"docs: late\n\nAndroid-for: {sha[:10]} the core draws it")
        self.assertEqual([c[2] for c in cpp.claims(f"{self.base}..HEAD", self.map)], [f"for {sha[:10]} the core draws it"])

    def test_a_late_answer_needs_a_reason_and_the_right_commit(self):
        sha = self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a"}, "feat: today")
        self._commit({"docs/x.md": "1"}, f"docs: late\n\nAndroid-for: {sha[:10]}")       # no reason
        self._commit({"docs/x.md": "2"}, f"docs: late\n\nAndroid-for: {sha[:4]} too short a name")
        self._commit({"docs/x.md": "3"}, f"docs: late\n\nAndroid-for: {self.base[:10]} another commit")
        self.assertEqual(cpp.check_range(f"{self.base}..HEAD", self.map), 1)

    def test_a_late_answer_does_not_excuse_its_own_commit(self):
        sha = self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a"}, "feat: today")
        self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "b"}, f"feat: more\n\nAndroid-for: {sha[:10]} core")
        self.assertEqual(cpp.check_range(f"{self.base}..HEAD", self.map), 1)

    def test_commits_before_enforcement_are_skipped(self):
        self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a"}, "feat: today")
        self.map["enforced_from"] = "2999-01-01T00:00:00Z"
        self.assertEqual(cpp.check_range(f"{self.base}..HEAD", self.map), 0)

    def test_debt_lists_and_closes_follow_ups(self):
        sha = self._commit({"StrandiOS/Forge/ForgeTodayView.swift": "a"}, "feat\n\nAndroid-follow-up: tile label")
        debt = cpp.open_debt(f"{self.base}..HEAD")
        self.assertEqual(debt, [(sha, "tile label")])
        self.assertEqual(cpp.check_debt(self.base, strict=True), 1)
        self._commit({"android/forge/ForgeToday.kt": "b"}, f"feat(android): label\n\nAndroid-closes: {sha[:10]}")
        self.assertEqual(cpp.open_debt(f"{self.base}..HEAD"), [])
        self.assertEqual(cpp.check_debt(self.base, strict=True), 0)


if __name__ == "__main__":
    unittest.main()
