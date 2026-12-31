"""What Tools/run_package_tests.py calls passed: a run that says how many tests it ran, and nothing less."""
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import run_package_tests as runner  # noqa: E402

GREEN = "Executed 2 tests, with 0 failures (0 unexpected) in 0.1 (0.1) seconds\nExecuted 9 tests, with 0 failures (0 unexpected) in 1 (1) seconds\n"


class PackageTests(unittest.TestCase):
    def run_with(self, answers, tests=True):
        """answers: exit code and output of each `swift` call in turn."""
        calls = []

        def swift(command, **options):
            calls.append((command, options))
            code, output = answers[len(calls) - 1]
            return mock.Mock(returncode=code, stdout=output)

        with mock.patch.object(runner.subprocess, "run", swift), mock.patch("builtins.print"), \
                mock.patch.object(runner, "has_tests", lambda package: tests):
            return runner.main(["Packages/One"]), calls

    def test_the_whole_runs_line_counts(self):
        self.assertTrue(runner.summary(GREEN).startswith("Executed 9 tests"))

    def test_green(self):
        code, calls = self.run_with([(0, ""), (0, GREEN)])
        self.assertEqual(code, 0)
        self.assertIn("CFFIXED_USER_HOME", calls[1][1]["env"])

    def test_a_build_error_fails(self):
        self.assertEqual(self.run_with([(1, "x.swift:1:1: error: no")])[0], 1)

    def test_failing_twice_fails(self):
        self.assertEqual(self.run_with([(0, ""), (1, GREEN), (1, GREEN)])[0], 1)

    def test_failing_once_runs_again_alone(self):
        code, calls = self.run_with([(0, ""), (1, GREEN), (0, GREEN)])
        self.assertEqual((code, len(calls)), (0, 3))

    def test_no_tests_is_no_pass(self):
        self.assertEqual(self.run_with([(0, ""), (0, "nothing"), (0, "nothing")])[0], 1)

    def test_a_package_without_tests_is_built_only(self):
        code, calls = self.run_with([(0, "")], tests=False)
        self.assertEqual((code, [c for c, _ in calls]), (0, [["swift", "build"]]))
        root = pathlib.Path(runner.__file__).resolve().parent
        self.assertTrue(runner.has_tests(root / "SleepBench"))
        self.assertFalse(runner.has_tests(root / "Backfill"))

    def test_longest_first(self):
        self.assertEqual(runner.order(["Packages/StrandPush", "Packages/StrandCore"])[0], "Packages/StrandCore")


if __name__ == "__main__":
    unittest.main()
