#!/usr/bin/env python3
"""Open every registered page of the Android demo app, in every language, scroll through it and keep what it showed.

For each page x language x appearance: stop the app, set its language (the app's own setting, or the en-XA
per-app locale for the pseudo run), cold-start it on the page's start route, then dump the view hierarchy, take
a screenshot and swipe up until a swipe changes nothing inside the scrolling container (or the viewport cap).
Each page's viewports and the union of their texts, with bounds, land in
artifacts/screens/<run>/android/<lang>/<page folder>/ (see layout.py); manifest.json lists the run.

Needs one running emulator or device (adb devices) with the demo debug APK installed
(`./gradlew assembleDemoDebug`); installs nothing itself. Screenshots come from the demo seed only.

    python3 Tools/screens/capture_android.py --tier core --langs all --pseudo
    python3 Tools/screens/capture_android.py --pages "tab:today goals" --langs "de ru" --appearance both
    python3 Tools/screens/capture_android.py --list --tier core          # the plan, without a device

Screenshots are taken for the languages in --shots (default: en de ru pl zh, the visual review's set); the
other languages are captured as text only, which is what the scan needs and is about twice as fast.

To compare the pages a change touched, in photos alone, use `--quick --pages changed:<ref> --langs en`: the app keeps
running and only its page is opened anew, and the photos themselves say where a page ends.
"""
from __future__ import annotations

import argparse
import datetime as _dt
import hashlib
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
    __package__ = "screens"

from . import android_prefs, languages, layout, looks, registry, routes, uidump  # noqa: E402

DEFAULT_SHOTS = "en de ru pl zh en-XA"
# The line the app logs once the pass of its start is stored (`CoreAnalysisMaintenance.catchUp`).
LAUNCH_PASS = "launch pass finished"
# Seconds a page gets in a running app before the first look; a page still loading is waited for as ever.
QUICK_START_WAIT = 1.0
PERMISSIONS = ["BLUETOOTH_SCAN", "BLUETOOTH_CONNECT", "ACCESS_FINE_LOCATION", "POST_NOTIFICATIONS"]


DEMO_FAMILY = "io.github.dx23876.noop.demo"


def find_adb() -> str:
    """adb from the path, else from the Android SDK, which a plain shell on a Mac does not have on its path."""
    sdk = Path(os.environ.get("ANDROID_HOME") or Path.home() / "Library/Android/sdk") / "platform-tools" / "adb"
    return shutil.which("adb") or (str(sdk) if sdk.exists() else "adb")


class Adb:
    def __init__(self, serial: str | None = None, adb: str = "adb", verbose: bool = False):
        self.base = [adb] + (["-s", serial] if serial else [])
        self.verbose = verbose

    def run(self, *args: str, text: bool = True, stdin: bytes | None = None, timeout: float = 60) -> subprocess.CompletedProcess:
        cmd = self.base + list(args)
        if self.verbose:
            print("  $", " ".join(cmd), file=sys.stderr)
        return subprocess.run(cmd, capture_output=True, text=text and stdin is None, input=stdin, timeout=timeout)

    def shell(self, *args: str, timeout: float = 60) -> str:
        return self.run("shell", *args, timeout=timeout).stdout

    def sdk(self) -> int:
        try:
            return int(self.shell("getprop", "ro.build.version.sdk").strip())
        except ValueError:
            return 0


class Capture:
    def __init__(self, args: argparse.Namespace, reg: dict):
        self.args = args
        self.reg = reg
        self.adb = Adb(args.serial, args.adb, args.verbose)
        defaults = reg.get("defaults", {}).get("android", {})
        self.debuggable: bool | None = None
        self.package = args.package or defaults.get("package", "io.github.dx23876.noop.demo.debug")
        self.package_named = bool(args.package)
        self.activity = args.activity or defaults.get("activity", "com.noop.ui.MainActivity")
        self.app_locale_set = False
        self.look = looks.from_args(args)
        self.language = "en"

    # --- device --------------------------------------------------------------------------------------------

    def check_device(self) -> None:
        devices = [l for l in self.adb.run("devices").stdout.splitlines()[1:] if l.strip().endswith("device")]
        if not devices:
            sys.exit("no running emulator or device (adb devices lists none)")
        installed = self.adb.shell("pm", "list", "packages", DEMO_FAMILY).split()
        # Whichever demo build is there, debug or release-like; a package named by hand is taken at its word.
        demos = [line.removeprefix("package:") for line in installed]
        if not self.package_named and self.package not in demos and len(demos) == 1:
            self.package = demos[0]
        if self.package not in demos and f"package:{self.package}" not in self.adb.shell("pm", "list", "packages", self.package):
            sys.exit(f"{self.package} is not installed (build and install the demo debug APK first)")

    def prepare(self) -> None:
        # Animations off: an endless animation keeps the window from going idle, and uiautomator then
        # returns no hierarchy at all.
        for key in ("window_animation_scale", "transition_animation_scale", "animator_duration_scale"):
            self.adb.shell("settings", "put", "global", key, "0")
        self.adb.shell("settings", "put", "system", "font_scale", self.look.android_font_scale())
        for perm in PERMISSIONS:
            self.adb.shell("pm", "grant", self.package, f"android.permission.{perm}")

    def in_app_folder(self, command: str, stdin: bytes | None = None):
        """`command` as the app itself, in its data folder. run-as does that for a debuggable build; a release-like demo
        build, which starts and scrolls as fast as the shipped app, needs an emulator image that allows `adb root`."""
        if self.debuggable is None:
            self.debuggable = self.adb.run("shell", f"run-as {self.package} true").returncode == 0
            if not self.debuggable:
                self.adb.run("root")
                self.adb.run("wait-for-device")
        if self.debuggable:
            return self.adb.run("shell", f"run-as {self.package} sh -c '{command}'", stdin=stdin)
        folder = f"/data/data/{self.package}"
        return self.adb.run("shell", f"su $(stat -c %u {folder}) sh -c 'cd {folder} && {command}'", stdin=stdin)

    def set_language(self, lang: str) -> None:
        self.language = lang
        self.adb.shell("am", "force-stop", self.package)
        existing = self.in_app_folder(f"cat {android_prefs.PREFS_FILE}").stdout
        if "No such file" in existing or "<map" not in existing:
            existing = ""
        pseudo = lang == languages.PSEUDO_ANDROID
        xml = android_prefs.capture_prefs(existing, None if pseudo else lang, self.look.android_prefs())
        # The app is stopped, so nothing writes the file back over this.
        res = self.in_app_folder(f"mkdir -p shared_prefs && cat > {android_prefs.PREFS_FILE}", stdin=xml.encode("utf-8"))
        if res.returncode != 0:
            sys.exit(f"could not write the app's preferences (neither a debuggable build nor an emulator with root): {res.stderr!r}")
        if pseudo:
            self.set_app_locale(languages.PSEUDO_ANDROID)
        elif self.app_locale_set:
            self.set_app_locale("")

    def set_app_locale(self, tag: str) -> None:
        """Put the app in `tag` while its own language setting is "follow the phone". The pseudo run needs this
        because en-XA is no app language; the run after it clears it again.

        app (default): the per-app locale of Android 13+ (`cmd locale set-app-locales`), which touches nothing
        else on the device. system: the device language itself, through `adb root` (an emulator image without
        Play Store), for an image where the per-app locale does not reach the app."""
        if self.args.pseudo_method == "system":
            self.set_system_locale(tag or "en-US")
            self.app_locale_set = bool(tag)
            return
        if self.adb.sdk() < 33:
            sys.exit("the en-XA run needs Android 13 or later (cmd locale set-app-locales), or --pseudo-method system")
        res = self.adb.run("shell", "cmd", "locale", "set-app-locales", self.package, "--locales", tag or "''")
        if res.returncode != 0:
            sys.exit(f"cmd locale set-app-locales failed: {res.stdout} {res.stderr}")
        self.app_locale_set = bool(tag)

    def set_system_locale(self, tag: str) -> None:
        self.adb.run("root", timeout=30)
        self.adb.run("wait-for-device", timeout=60)
        self.adb.shell("setprop", "persist.sys.locale", tag)
        # A soft restart of the framework applies the new device language; the device then boots again.
        self.adb.shell("stop")
        self.adb.shell("start")
        deadline = time.monotonic() + 180
        while time.monotonic() < deadline:
            if self.adb.shell("getprop", "sys.boot_completed").strip() == "1":
                break
            time.sleep(3)
        else:
            sys.exit("the device did not come back after the language change")
        time.sleep(5)
        self.prepare()

    def set_appearance(self, appearance: str) -> None:
        self.adb.shell("cmd", "uimode", "night", "yes" if appearance == "dark" else "no")

    def start(self, page: dict) -> None:
        if self.look.android_needs_clear:
            # The demo flavour seeds in the first process that opens the core: only a cleared app starts empty.
            self.adb.shell("pm", "clear", self.package)
            self.prepare()
            self.set_language(self.language)
        self.adb.run("logcat", "-c")
        # Quick: NEW_TASK | CLEAR_TASK in place of a stopped app. The page is built from nothing, the core stays open.
        fresh = ("-f", "0x10008000") if self.args.quick else ("-S",)
        self.adb.shell("am", "start", *fresh, "-W", "-n", f"{self.package}/{self.activity}", *registry.android_extras(page),
                       *self.look.android_extras(), timeout=90)
        time.sleep(QUICK_START_WAIT if self.args.quick else self.args.start_wait)

    def warm_up(self) -> bool:
        """One start whose first pass is waited for, before the first photo. The app scores the days its data moved for
        at a start (`CoreAnalysisMaintenance.catchUp`); a page opened five seconds into the first start of a fresh
        install was photographed before there was an AgeLess, a Fitness Age or a stage of sleep to show. The later
        cold starts find it stored. A fresh look seeds nothing, so it has nothing to wait for."""
        if self.look.android_needs_clear or self.args.warm_up <= 0:
            return True
        self.adb.run("logcat", "-c")
        self.adb.shell("am", "start", "-S", "-W", "-n", f"{self.package}/{self.activity}", "--es", "demo_tab", "today",
                       timeout=90)
        deadline = time.monotonic() + self.args.warm_up
        while time.monotonic() < deadline:
            if LAUNCH_PASS in self.adb.run("logcat", "-d", "-s", "CoreAnalysis:I").stdout:
                return True
            time.sleep(3)
        print(f"the launch pass did not finish within {self.args.warm_up:.0f} s; figures may be missing", file=sys.stderr)
        return False

    def dump(self) -> str:
        last = ""
        for attempt in range(3):
            out = self.adb.run("exec-out", "uiautomator", "dump", "/dev/tty", timeout=40).stdout
            if "<hierarchy" in out:
                return out
            self.adb.shell("uiautomator", "dump", "/sdcard/noop-ui.xml", timeout=40)
            out = self.adb.run("exec-out", "cat", "/sdcard/noop-ui.xml").stdout
            if "<hierarchy" in out:
                return out
            last = out
            time.sleep(1 + attempt)
        return last

    def screenshot(self, path: Path) -> None:
        data = self.adb.run("exec-out", "screencap", "-p", text=False).stdout
        # A foldable has two displays and screencap prefixes a warning; the PNG of the first display follows it.
        data = data[data.find(b"\x89PNG"):] if b"\x89PNG" in data else data
        path.write_bytes(data)

    def swipe(self, x1: int, y1: int, x2: int, y2: int) -> None:
        # Slow, so the list moves by the drag and barely flings: the next viewport overlaps this one.
        self.adb.shell("input", "swipe", str(x1), str(y1), str(x2), str(y2), str(self.args.swipe_ms))
        time.sleep(self.args.settle)

    def settled(self) -> str:
        """The first dump of a page that no longer stands on loading cards, or the last one after `--load-wait`."""
        deadline = time.monotonic() + self.args.load_wait
        while True:
            raw = self.dump()
            try:
                nodes, _ = uidump.parse_dump(raw)
            except (uidump.DumpError, SyntaxError):
                return raw
            if not uidump.still_loading(nodes, self.package) or time.monotonic() >= deadline:
                return raw
            time.sleep(1)

    def crashed(self) -> bool:
        log = self.adb.run("logcat", "-d", "-s", "AndroidRuntime:E").stdout
        return "FATAL EXCEPTION" in log and self.package in log

    # --- one page --------------------------------------------------------------------------------------------

    def capture_page(self, page: dict, out_dir: Path, appearance: str, shots: bool) -> dict:
        """The page, taken again once when the system laid its "isn't responding" dialog over it."""
        record = self.capture_once(page, out_dir, appearance, shots)
        if record["status"] == "not-responding":
            time.sleep(self.args.retry_wait)
            for viewport in record["viewports"]:
                if viewport["png"]:
                    (out_dir / viewport["png"]).unlink(missing_ok=True)
            record = self.capture_once(page, out_dir, appearance, shots)
        return record

    def capture_once(self, page: dict, out_dir: Path, appearance: str, shots: bool) -> dict:
        record = {"appearance": appearance, "status": "ok", "error": None, "end": None, "viewports": []}
        self.start(page)
        previous, container = None, None
        cap = self.args.max_viewports if page.get("scrolls", True) else 1
        for index in range(1, cap + 1):
            raw = self.settled() if index == 1 else self.dump()
            try:
                nodes, screen = uidump.parse_dump(raw)
            except (uidump.DumpError, SyntaxError) as exc:  # ParseError is a SyntaxError; a broken dump is a finding
                record.update(status="error", error=f"viewport {index}: {exc}")
                if shots:
                    png = layout.viewport_png(appearance, index)
                    self.screenshot(out_dir / png)
                    record["viewports"].append({"index": index, "png": png, "texts": []})
                break
            texts = uidump.visible_texts(nodes, screen, self.package)
            dialog = uidump.not_responding(nodes, self.package)
            if dialog:
                record.update(status="not-responding", error=f"viewport {index}: {dialog}")
                png = layout.viewport_png(appearance, index) if shots else None
                if png:
                    self.screenshot(out_dir / png)
                record["viewports"].append({"index": index, "png": png, "texts": texts})
                break
            if index == 1:
                container = uidump.scroll_container(nodes, screen, self.package)
            current = uidump.signature(texts, container)
            reason = uidump.stop_reason(previous, current, index, cap, container if page.get("scrolls", True) else None)
            if reason == "stable":
                # This viewport repeats the last one: the end was already captured.
                record["end"] = reason
                break
            if self.args.quick:
                self.photo_pages(record, out_dir, appearance, texts, container, cap)
                break
            viewport = {"index": index, "png": None, "texts": texts}
            if shots:
                viewport["png"] = layout.viewport_png(appearance, index)
                self.screenshot(out_dir / viewport["png"])
            record["viewports"].append(viewport)
            if reason:
                record["end"] = reason
                break
            previous = current
            self.swipe(*uidump.swipe_for(container))
        if self.crashed():
            record.update(status="crash", error="FATAL EXCEPTION in logcat")
        if not record["viewports"]:
            record["status"] = "error" if record["status"] == "ok" else record["status"]
        return record


    def photo_pages(self, record: dict, out_dir: Path, appearance: str, texts: list[dict], container, cap: int) -> None:
        """The rest of a page in photos alone. Reading the view hierarchy after every swipe was the slow half; here a
        photo that repeats the one before it is the end of the page. Only the first viewport carries texts."""
        previous = None
        for index in range(1, cap + 1):
            png = layout.viewport_png(appearance, index)
            self.screenshot(out_dir / png)
            seen = picture_of(out_dir / png)
            if seen == previous:
                (out_dir / png).unlink()
                record["end"] = "stable"
                return
            record["viewports"].append({"index": index, "png": png, "texts": texts if index == 1 else []})
            if container is None:
                record["end"] = "no-scroll"
                return
            previous = seen
            if index < cap:
                self.swipe(*uidump.swipe_for(container))
        record["end"] = "cap"


def picture_of(path: Path) -> str:
    """What a photo shows below the status bar, whose clock would make two photos of one page differ."""
    try:
        from PIL import Image
    except ImportError:
        return hashlib.sha256(path.read_bytes()).hexdigest()
    with Image.open(path) as image:
        return hashlib.sha256(image.convert("RGB").crop((0, image.height // 20, image.width, image.height)).tobytes()).hexdigest()


def plan(args: argparse.Namespace, reg: dict) -> tuple[list[dict], dict[str, str]]:
    ids = args.pages.split() if args.pages else None
    chosen = registry.select(reg, "android", args.tier, ids)
    if args.no_dedupe:
        return chosen, {}
    return registry.dedupe_by_destination(chosen, "android", routes.android_items())


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--run", default=_dt.datetime.now().strftime("%Y%m%d-%H%M%S"), help="run name (folder)")
    ap.add_argument("--out", type=Path, default=layout.ARTIFACTS, help="artifacts root (default artifacts/screens)")
    ap.add_argument("--tier", choices=registry.TIERS + ("all",), default="core")
    ap.add_argument("--pages", default="", help="space-separated page ids, or changed:<ref> for the pages changed since (overrides --tier)")
    ap.add_argument("--langs", default="all", help="'all' or tags, e.g. 'en de ru'")
    ap.add_argument("--pseudo", action="store_true", help="add the en-XA pseudo-locale run")
    ap.add_argument("--pseudo-method", choices=("app", "system"), default="app",
                    help="how the en-XA run sets the language: per-app locale (API 33+) or device language (adb root)")
    ap.add_argument("--appearance", choices=("light", "dark", "both"), default="light")
    ap.add_argument("--shots", default=DEFAULT_SHOTS, help="languages that get screenshots: tags, 'all' or 'none'")
    ap.add_argument("--max-viewports", type=int, default=10)
    ap.add_argument("--quick", action="store_true",
                    help="photos to look at, in one running app: no cold start per page, texts of the first viewport only")
    ap.add_argument("--start-wait", type=float, default=5.0, help="seconds after a cold start before the first dump")
    ap.add_argument("--warm-up", type=float, default=180.0,
                    help="seconds the first start of a run may take to finish its scoring pass (0: do not wait)")
    ap.add_argument("--load-wait", type=float, default=20.0, help="seconds a page may stand on loading cards")
    ap.add_argument("--retry-wait", type=float, default=15.0,
                    help="seconds before a page under an \"isn't responding\" dialog is taken once more")
    ap.add_argument("--settle", type=float, default=0.8, help="seconds after a swipe")
    ap.add_argument("--swipe-ms", type=int, default=700)
    ap.add_argument("--package", default="")
    ap.add_argument("--activity", default="")
    ap.add_argument("--serial", default=None)
    ap.add_argument("--adb", default=find_adb())
    ap.add_argument("--no-dedupe", action="store_true", help="capture pages that open the same Android page twice")
    ap.add_argument("--strict", action="store_true", help="exit 1 when any capture is not ok (crash, broken dump)")
    ap.add_argument("--list", action="store_true", help="print the plan and exit; needs no device")
    ap.add_argument("--registry", type=Path, default=registry.REGISTRY)
    looks.add_arguments(ap, theme=looks.PAIR_THEME)
    ap.add_argument("-v", "--verbose", action="store_true")
    args = ap.parse_args(argv)

    reg = registry.load(args.registry)
    try:
        looks.from_args(args).android_extras()
    except looks.LookError as exc:
        sys.exit(str(exc))
    pages, same_as = plan(args, reg)
    langs = languages.resolve(args.langs, "android", args.pseudo)
    shot_langs = set(langs) if args.shots == "all" else set() if args.shots == "none" else set(args.shots.split())
    appearances = ["light", "dark"] if args.appearance == "both" else [args.appearance]
    if args.list:
        for p in pages:
            print(p["id"], " ".join(registry.android_extras(p)))
        for dropped, kept in same_as.items():
            print(f"{dropped} -> same page as {kept}")
        print(f"{len(pages)} pages x {len(langs)} languages ({' '.join(langs)}) x {len(appearances)} appearances")
        return 0

    run_dir = args.out / args.run
    cap = Capture(args, reg)
    cap.check_device()
    cap.prepare()
    # The pseudo-locale last: it is the one run that changes the per-app locale.
    ordered = sorted(langs, key=lambda l: l == languages.PSEUDO_ANDROID)
    failures = 0
    started = time.monotonic()
    for lang in ordered:
        cap.set_language(lang)
        if lang == ordered[0]:
            cap.warm_up()
        records: dict[str, list[dict]] = {}
        for appearance in appearances:
            cap.set_appearance(appearance)
            for page in pages:
                out_dir = layout.page_dir(run_dir, "android", lang, page["id"])
                out_dir.mkdir(parents=True, exist_ok=True)
                t0 = time.monotonic()
                rec = cap.capture_page(page, out_dir, appearance, lang in shot_langs)
                records.setdefault(page["id"], []).append(rec)
                failures += rec["status"] != "ok"
                print(f"[{lang} {appearance}] {page['id']}: {rec['status']}, {len(rec['viewports'])} viewports, "
                      f"end {rec['end']}, {time.monotonic() - t0:.0f}s", flush=True)
        for page in pages:
            layout.write_page(run_dir, layout.page_record(page, "android", lang, records[page["id"]]))
        for dropped, kept in same_as.items():
            page = registry.by_id(reg)[dropped]
            layout.write_page(run_dir, layout.page_record(page, "android", lang, [], same_as=kept))
    if cap.app_locale_set:
        cap.set_app_locale("")
    cap.adb.shell("settings", "put", "system", "font_scale", "1.0")
    layout.write_manifest(run_dir)
    print(f"{run_dir}: {len(pages)} pages x {len(ordered)} languages in {(time.monotonic() - started) / 60:.1f} min, "
          f"{failures} captures not ok")
    return 1 if failures and args.strict else 0


if __name__ == "__main__":
    sys.exit(main())
