#!/usr/bin/env python3
"""Tests Swift packages side by side: run_package_tests.py <package folder> ...

`swift test` runs a package's tests on one core, one package after the other. On 2026-12-31 that took 24 of the 65
minutes of Tools/local-tests.sh while nine cores idled. Building already uses every core, so the packages are still built
one by one; only their tests run beside each other, longest first.

Each package gets a home folder of its own for its preferences (CFFIXED_USER_HOME): every test process is called
"xctest", so UserDefaults.standard would otherwise be one file for all of them.

A package that fails beside the others runs once more alone. Passing then is reported by name, never silently: it means
its tests depend on the machine's load or on something shared. Failing twice fails the run.

A package without a test target is built and not tested.
"""
import concurrent.futures
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time

# Seconds alone on the M1 Pro. Only the order depends on them, an unknown package counts as short.
LONGEST_FIRST = {"StrandCore": 340, "NoopCoreJNI": 340, "StrandTraining": 190, "WhoopStore": 180, "StrandImport": 180,
                 "StrandAnalytics": 60, "SleepPSG": 25, "StrandDesign": 20}
BESIDE = int(os.environ.get("NOOP_TESTS_BESIDE", "5"))


def order(packages):
    return sorted(packages, key=lambda p: -LONGEST_FIRST.get(pathlib.Path(p).name, 0))


def summary(output):
    """The last "Executed n tests" line: XCTest prints one per suite and the whole run's at the end."""
    lines = re.findall(r"Executed \d+ tests?,.*", output)
    return lines[-1].strip() if lines else ""


def failures(output):
    return [line for line in output.splitlines() if re.search(r"error: |Fatal error|unexpected signal", line)][:40]


def has_tests(package):
    return "testTarget" in (pathlib.Path(package) / "Package.swift").read_text(encoding="utf8")


def test(package, logs):
    name = pathlib.Path(package).name
    start = time.monotonic()
    with tempfile.TemporaryDirectory(prefix=f"noop-tests-{name}-") as home:
        env = dict(os.environ, CFFIXED_USER_HOME=home)
        run = subprocess.run(["swift", "test", "--skip-build"], cwd=package, env=env, stdin=subprocess.DEVNULL,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    (logs / f"{name}.log").write_text(run.stdout, encoding="utf8")
    # A run that says nothing about its tests did not test anything, whatever its exit code.
    ok = run.returncode == 0 and bool(summary(run.stdout))
    print(f"package-tests: {'ok    ' if ok else 'FAILED'} {name}, {time.monotonic() - start:.0f} s, "
          f"{summary(run.stdout) or 'no test summary'}", flush=True)
    return ok, run.stdout


def main(packages):
    logs = pathlib.Path(tempfile.mkdtemp(prefix="noop-package-tests-"))
    print(f"package-tests: {len(packages)} packages, {BESIDE} beside each other, logs in {logs}", flush=True)
    for package in packages:
        print(f"package-tests: building {package}", flush=True)
        build = subprocess.run(["swift", "build"] + (["--build-tests"] if has_tests(package) else []), cwd=package, stdin=subprocess.DEVNULL,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
        if build.returncode:
            print("\n".join(failures(build.stdout)) or build.stdout[-4000:])
            print(f"package-tests: {package} does not build")
            return 1
    tested = order([p for p in packages if has_tests(p)])
    with concurrent.futures.ThreadPoolExecutor(BESIDE) as pool:
        results = dict(zip(tested, pool.map(lambda p: test(p, logs), tested)))
    broken = []
    for package in [p for p, (ok, _) in results.items() if not ok]:
        print("\n".join(failures(results[package][1])))
        print(f"package-tests: {package} once more, alone", flush=True)
        ok, output = test(package, logs)
        if ok:
            print(f"package-tests: NOTE {package} failed beside the others and passed alone: its tests share something")
        else:
            print("\n".join(failures(output)))
            broken.append(package)
    if broken:
        print("package-tests: FAILED " + ", ".join(broken))
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
