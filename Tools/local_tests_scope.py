#!/usr/bin/env python3
"""Decides which parts of Tools/local-tests.sh a set of changed paths starts.

Reads changed paths (one per line) on stdin and prints shell assignments for `eval`:
APP=0|1, ANDROID=0|1 and PACKAGES=(names). A change to an app file that the Android core compiles
through a symlink in Packages/NoopCoreJNI/Sources/NoopCore/Shared starts the Android build too.
"""

import os
import sys

SHARED_DIR = "Packages/NoopCoreJNI/Sources/NoopCore/Shared"
ANDROID_PREFIXES = ("android/", "Tools/parity_cases/", "Packages/")
ANDROID_FILES = (".github/workflows/android.yml", "project.yml")
APP_PREFIXES = ("Strand/", "StrandTests/", "StrandiOS/", "StrandiOSShared/", "StrandiOSWidgets/",
                "StrandiOSTests/", "NOOPWatch")


def shared_core_targets(repo):
    """Repository-relative paths of the app files the Android core compiles through its symlinks."""
    shared = os.path.join(repo, SHARED_DIR)
    targets = set()
    if not os.path.isdir(shared):
        return targets
    for name in os.listdir(shared):
        link = os.path.join(shared, name)
        if os.path.islink(link):
            target = os.path.normpath(os.path.join(shared, os.readlink(link)))
            targets.add(os.path.relpath(target, repo))
    return targets


def scope(paths, shared_targets):
    """(app, android, packages) for the changed paths; packages in first-seen order."""
    app = android = False
    packages = []
    for path in paths:
        if not path:
            continue
        if path.startswith(ANDROID_PREFIXES) or path in ANDROID_FILES or path in shared_targets:
            android = True
        if path.startswith(APP_PREFIXES) or path == "project.yml":
            app = True
        parts = path.split("/")
        if parts[0] == "Packages" and len(parts) > 2:
            app = True
            if parts[1] not in packages:
                packages.append(parts[1])
    return app, android, packages


def main():
    repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    app, android, packages = scope(sys.stdin.read().splitlines(), shared_core_targets(repo))
    print(f"APP={int(app)}")
    print(f"ANDROID={int(android)}")
    print("PACKAGES=(" + " ".join(packages) + ")")


if __name__ == "__main__":
    main()
