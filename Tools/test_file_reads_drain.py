"""A loop that reads a file piece by piece empties its autorelease pool on every turn.

`FileHandle.read(upToCount:)` hands out autoreleased memory on Apple platforms. In a task nothing empties the pool, so
`while let chunk = try handle.read(...)` keeps the whole file: the daily backup of a 2.9 GB store ended the iPhone app at
every launch (2026-12-27). Hash a file with `FileHash.sha256Hex(of:)`, or wrap the turn in `autoreleasepool`.
"""
import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LOOP = re.compile(r"while\s+(?:let|var)\s+\w+\s*=\s*(?:try[?!]?\s+)?[\w.]+\.(?:read\(upToCount:|readData\(ofLength:)")


def undrained(text):
    return [text.count("\n", 0, m.start()) + 1 for m in LOOP.finditer(text)]


class FileReadsDrainTests(unittest.TestCase):
    def test_no_plain_read_loop(self):
        files = subprocess.run(["git", "ls-files", "-co", "--exclude-standard", "*.swift"], cwd=ROOT, capture_output=True,
                               text=True, check=True).stdout.splitlines()
        self.assertGreater(len(files), 500)
        found = [f"{f}:{line}" for f in files if (ROOT / f).is_file()
                 for line in undrained((ROOT / f).read_text(encoding="utf-8"))]
        self.assertEqual(found, [], "read the file through FileHash or drain a pool on every turn")

    def test_the_check_sees_the_loop_that_failed(self):
        self.assertEqual(undrained("\nwhile let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {"), [2])


if __name__ == "__main__":
    unittest.main()
