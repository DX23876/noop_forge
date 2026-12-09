#!/usr/bin/env python3
"""Decides which parts of Tools/local-tests.sh a set of changed paths starts.

Reads changed paths (one per line) on stdin and prints shell assignments for `eval`:
APP=0|1, ANDROID=0|1 and PACKAGES=(names). A change to an app file that the Android core compiles
through a symlink in Packages/NoopCoreJNI/Sources/NoopCore/Shared starts the Android build and the core's
`swift test`; an app test linked into Packages/NoopCoreJNI/Tests/NoopCoreTests starts that `swift test` too.
"""

import os
import shlex
import sys

CORE_PACKAGE = "NoopCoreJNI"
SHARED_DIR = "Packages/NoopCoreJNI/Sources/NoopCore/Shared"
CORE_TESTS_DIR = "Packages/NoopCoreJNI/Tests/NoopCoreTests"
ANDROID_PREFIXES = ("android/", "Tools/parity_cases/", "Packages/")
ANDROID_FILES = (".github/workflows/android.yml", "project.yml")
APP_PREFIXES = ("Strand/", "StrandTests/", "StrandiOS/", "StrandiOSShared/", "StrandiOSWidgets/",
                "StrandiOSTests/", "NOOPWatch")


def _link_targets(repo, rel_dir):
    """Repository-relative paths the symlinks in `rel_dir` point at."""
    folder = os.path.join(repo, rel_dir)
    targets = set()
    if not os.path.isdir(folder):
        return targets
    for name in os.listdir(folder):
        link = os.path.join(folder, name)
        if os.path.islink(link):
            target = os.path.normpath(os.path.join(folder, os.readlink(link)))
            targets.add(os.path.relpath(target, repo))
    return targets


def shared_core_targets(repo):
    """Repository-relative paths of the app files the Android core compiles through its symlinks."""
    return _link_targets(repo, SHARED_DIR)


def core_test_targets(repo):
    """Repository-relative paths of the app tests the core's own test target compiles through its symlinks."""
    return _link_targets(repo, CORE_TESTS_DIR)


def scope(paths, shared_targets, test_targets=frozenset()):
    """(app, android, packages) for the changed paths; packages in first-seen order.

    A file the core compiles through a symlink (a shared source or a linked test) also runs the core package's
    own `swift test`, since that suite is the only one that builds it as part of the core."""
    app = android = False
    packages = []

    def add(name):
        if name not in packages:
            packages.append(name)

    for path in paths:
        if not path:
            continue
        if path.startswith(ANDROID_PREFIXES) or path in ANDROID_FILES or path in shared_targets:
            android = True
        if path.startswith(APP_PREFIXES) or path == "project.yml":
            app = True
        if path in shared_targets or path in test_targets:
            add(CORE_PACKAGE)
        parts = path.split("/")
        if parts[0] == "Packages" and len(parts) > 2:
            app = True
            add(parts[1])
    return app, android, packages


def assignments(app, android, packages):
    """The shell assignments `local-tests.sh` evaluates, every package name quoted."""
    return "\n".join([f"APP={int(app)}", f"ANDROID={int(android)}",
                      "PACKAGES=(" + " ".join(shlex.quote(p) for p in packages) + ")"])


def main():
    repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    result = scope(sys.stdin.read().splitlines(), shared_core_targets(repo), core_test_targets(repo))
    print(assignments(*result))


if __name__ == "__main__":
    main()
