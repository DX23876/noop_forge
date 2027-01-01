import Foundation
#if os(Android)
import CJNI
#endif

/// The thread `@MainActor` work runs on: the platform's main thread, except on Android. There it is a looper thread of
/// the core's own (`CoreMainThread` in Kotlin), because the history rebuild holds the main actor for seconds at a time
/// and the UI thread could answer no touch meanwhile (issue #215).
enum MainActorThread {
    static var isCurrent: Bool {
        #if os(Android)
        return noop_is_main_actor_thread() != 0
        #else
        return Thread.isMainThread
        #endif
    }
}

/// Waits for a semaphore that a detached task signals, the one way every blocking Android entry point waits.
///
/// A plain `wait()` on the main actor's own thread deadlocks whenever the awaited work needs the main actor: that
/// thread is the one stuck waiting. While the main actor ran on Android's UI thread, Kotlin hit this from Compose taps
/// and from `Application.onCreate`, and the app hung for good on its splash screen (issues #101 and #81). Kotlin no
/// longer runs on that thread, but the wait keeps running the queue's pending work there, so a blocking call reached
/// from inside the core cannot bring the deadlock back.
///
/// On every other thread, the UI thread included, this is a plain wait for as long as the answer takes. A call that
/// needs the main actor can take as long as the rebuild holds it, so Kotlin asks off the UI thread.
enum BlockingWait {
    static func wait(_ done: DispatchSemaphore) {
        #if os(Android)
        if MainActorThread.isCurrent {
            while done.wait(timeout: .now() + .milliseconds(2)) == .timedOut {
                noop_pump_main_queue()
            }
            return
        }
        #endif
        done.wait()
    }
}
