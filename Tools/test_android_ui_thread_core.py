"""The Android UI thread does no work of the shared core (issue #215).

Swift's main actor holds the analysis pass and the history rebuild for seconds at a time. While it was bound to the UI
thread, Android reported "isn't responding" several times in an hour. These checks read the sources for the three things
that keep it apart: the core loads on its own thread and nowhere else, the calls a page makes while it draws are answered
on the calling thread, and a Bluetooth callback (delivered on the UI thread) reads no registry.

They do not find every new blocking call in a page or a tap: which thread a Kotlin function runs on cannot be told from
its text. Such a call names itself in the strap log instead (`CoreUiThreadCalls`).
"""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KOTLIN = ROOT / "android/app/src/main/java/com/noop"
CORE = ROOT / "Packages/NoopCoreJNI/Sources"


def code(text: str) -> str:
    """The text without comments, so a word in an explanation is not a call."""
    return re.sub(r"//[^\n]*", "", re.sub(r"/\*.*?\*/", "", text, flags=re.S))


class CoreThreadTests(unittest.TestCase):
    def test_only_the_cores_own_thread_loads_it(self):
        loads = [p.name for p in KOTLIN.rglob("*.kt") if 'loadLibrary("NoopCore")' in code(p.read_text())]
        self.assertEqual(loads, ["SwiftCore.kt"])
        swift_core = code((KOTLIN / "core/SwiftCore.kt").read_text())
        self.assertIn("CoreMainThread.start(load = ::loadLibrary, install = ::installMainActor)", swift_core)
        self.assertIn("private external fun installMainActor()", swift_core)
        # The declaration and the one reference above: nobody calls either on another thread.
        self.assertEqual(len(re.findall(r"\binstallMainActor\b", swift_core)), 2)
        self.assertEqual(len(re.findall(r"(?<!System\.)\bloadLibrary\b", swift_core)), 2)

    def test_the_core_thread_runs_as_long_as_the_process(self):
        thread = code((KOTLIN / "core/CoreMainThread.kt").read_text())
        order = [thread.index(step) for step in ("loaded = load()", "Looper.prepare()", "install()", "Looper.loop()")]
        self.assertEqual(order, sorted(order))

    def test_only_that_thread_runs_the_main_actors_work(self):
        c = code((CORE / "CJNI/cjni.c").read_text())
        pump = c[c.index("void noop_pump_main_queue"):]
        self.assertIn("noop_is_main_actor_thread()", pump[:pump.index("}")])
        for name in ("BlockingWait.swift", "ShadowSession.swift", "Bridge.swift"):
            self.assertIn("MainActorThread.isCurrent", code((CORE / "NoopCore" / name).read_text()), name)


class CallsOnTheUiThreadTests(unittest.TestCase):
    def test_what_a_page_asks_while_it_draws_waits_for_nobody(self):
        bridge = code((CORE / "NoopCore/Bridge.swift").read_text())
        call = bridge[bridge.index("static func call("):]
        self.assertLess(call.index("CoreCall.immediate(op, args)"), call.index("Task.detached"))

    def test_the_text_cache_asks_the_core_outside_its_lock(self):
        text = code((KOTLIN / "core/CoreStudio.kt").read_text())
        self.assertNotIn("@Synchronized", text)

    def test_a_connecting_strap_reads_no_registry_on_the_ui_thread(self):
        client = code((KOTLIN / "ble/WhoopBleClient.kt").read_text())
        self.assertNotIn("CoreShadow.ensureStarted(", client)
        for call in re.finditer(r"CoreShadow\.(followDevices|analyze|awaitQueuedAnalysis)\(", client):
            before = client[:call.start()]
            self.assertGreater(before.rfind("ioScope.launch"), before.rfind("\n    fun "), call.group(0))
        link_up = code((KOTLIN / "core/CoreShadow.kt").read_text())
        link_up = link_up[link_up.index("fun linkUp("):]
        link_up = link_up[:link_up.index("\n    }")]
        self.assertIn("background { followDevices(context, null) }", link_up)


if __name__ == "__main__":
    unittest.main()
