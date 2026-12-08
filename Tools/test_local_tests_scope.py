"""Pins which parts of Tools/local-tests.sh a set of changed paths starts.

The Android core compiles app Swift under Strand/ through symlinks in
Packages/NoopCoreJNI/Sources/NoopCore/Shared, so a change to such a file must start the Android
build too (code-health report 2026-12-08, item 1: 21 of 183 commits changed one with no Android run).
"""

import os
import unittest

from local_tests_scope import assignments, core_test_targets, scope, shared_core_targets

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


class LocalTestsScopeTests(unittest.TestCase):
    def test_docs_start_nothing(self):
        self.assertEqual(scope(["docs/fork/STATE.md"], set()), (False, False, []))

    def test_android_change_starts_android_only(self):
        self.assertEqual(scope(["android/app/build.gradle.kts"], set()), (False, True, []))

    def test_package_change_starts_app_android_and_its_package(self):
        app, android, packages = scope(
            ["Packages/StrandCore/Sources/StrandCore/A.swift", "Packages/WhoopStore/Sources/WhoopStore/B.swift",
             "Packages/StrandCore/Tests/StrandCoreTests/C.swift"], set())
        self.assertEqual((app, android, packages), (True, True, ["StrandCore", "WhoopStore"]))

    def test_app_file_not_shared_starts_app_only(self):
        self.assertEqual(scope(["Strand/Screens/TodayView.swift"], {"Strand/AI/AICoach.swift"}),
                         (True, False, []))

    def test_app_file_shared_into_the_core_starts_android_too(self):
        self.assertEqual(scope(["Strand/AI/AICoach.swift"], {"Strand/AI/AICoach.swift"}),
                         (True, True, ["NoopCoreJNI"]))

    def test_shared_targets_come_from_the_symlinks(self):
        targets = shared_core_targets(REPO)
        self.assertIn("Strand/AI/AICoach+Context.swift", targets)
        missing = [t for t in targets if t.startswith("..") or not os.path.isfile(os.path.join(REPO, t))]
        self.assertEqual(missing, [])

    def test_app_file_shared_into_the_core_runs_the_core_package_tests(self):
        # The core's own `swift test` compiles that file too; a green stamp without it says nothing about it.
        self.assertEqual(scope(["Strand/App/AppClock.swift"], {"Strand/App/AppClock.swift"}),
                         (True, True, ["NoopCoreJNI"]))

    def test_app_test_linked_into_the_core_tests_runs_the_core_package_tests(self):
        self.assertEqual(scope(["StrandTests/GoalCatalogModelTests.swift"], set(),
                               {"StrandTests/GoalCatalogModelTests.swift"}),
                         (True, False, ["NoopCoreJNI"]))

    def test_core_test_links_come_from_the_symlinks(self):
        targets = core_test_targets(REPO)
        self.assertTrue(targets)
        self.assertTrue(all(t.startswith("StrandTests/") for t in targets), targets)

    def test_package_names_are_quoted_for_the_shell(self):
        out = assignments(False, False, ["A B", "$(x)"])
        self.assertIn("PACKAGES=('A B' '$(x)')", out)


if __name__ == "__main__":
    unittest.main()
