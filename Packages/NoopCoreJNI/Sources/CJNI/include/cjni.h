// The JNI types and function table for the Android entry points in NoopCore, and the bridge that gives Swift's main
// actor a thread of its own on Android. Empty off Android.
#if __has_include(<jni.h>)
#include <jni.h>
#endif

#if defined(__ANDROID__)
/// Hooks libdispatch's main queue into the calling thread's ALooper, so work for DispatchQueue.main (and with it
/// Swift's @MainActor) runs there. Call once, on the thread that loaded the library: libdispatch takes that thread as
/// its main thread for good. It is the core's own thread (`CoreMainThread` in Kotlin), never Android's UI thread: the
/// history rebuild holds the main actor for seconds at a time, and on the UI thread that was an app that did not
/// respond (issue #215). The thread must never end. Returns 0 on success, a negative value when the thread has no
/// looper or the hook cannot be registered; calling it again after success does nothing.
int noop_install_main_queue_drain(void);

/// 1 on the thread the main actor runs on, else 0; 0 everywhere before `noop_install_main_queue_drain` succeeded.
int noop_is_main_actor_thread(void);

/// Runs DispatchQueue.main's pending work on the calling thread. Lets a blocking call made on the main actor's own
/// thread wait for @MainActor work instead of deadlocking on it. Does nothing on every other thread.
void noop_pump_main_queue(void);
#endif
