#if os(iOS)
import Foundation
import HealthKit

/// Waits for one HealthKit query's answer, for at most `limit`.
///
/// A query started while the phone locks or unlocks can stay at "Initiating connection to query server" and
/// never call its handler (seen on iOS 27.2.1). The pass awaiting it then holds `HealthKitBridge.syncing` for
/// good: the Apple Health page reads "Syncing", every later sync is refused as already running, and only
/// killing the app ends it. Past the limit the query is stopped and the wait ends the way that query's own
/// failure would, so the pass finishes and the next one reads again.
enum HealthQueryWait {
    /// A normal pass reads at most a month and runs in seconds, so two minutes per query is ample. The
    /// full-history import, one read of up to ten years, sets `nil` (no limit) for its whole pass.
    @TaskLocal static var limit: Duration? = .seconds(120)

    struct TimedOut: LocalizedError {
        var errorDescription: String? { String(localized: "Apple Health did not answer in time.") }
    }

    /// Execute the query `make` builds and wait for what its handler passes to `answer`. Throws `TimedOut`
    /// past `limit`.
    static func run<T>(_ store: HKHealthStore, isolation: isolated (any Actor)? = #isolation,
                       _ make: (_ answer: HealthQueryAnswer<T>) -> HKQuery) async throws -> T {
        try await wait(limit: limit, isolation: isolation) { answer in
            let query = make(answer)
            store.execute(query)
            return { store.stop(query) }
        }
    }

    /// `run` for a caller that turns a failed read into a value: `ifTimedOut` is that value.
    static func run<T>(_ store: HKHealthStore, ifTimedOut: T, isolation: isolated (any Actor)? = #isolation,
                       _ make: (_ answer: HealthQueryAnswer<T>) -> HKQuery) async -> T {
        (try? await run(store, isolation: isolation, make)) ?? ifTimedOut
    }

    /// `start` begins the work and returns how to stop it. Whichever comes first wins: the answer, or the
    /// limit, which stops the work. A later answer is dropped.
    static func wait<T>(limit: Duration?, isolation: isolated (any Actor)? = #isolation,
                        _ start: (_ answer: HealthQueryAnswer<T>) -> () -> Void) async throws -> T {
        try await withCheckedThrowingContinuation { cont in
            let answer = HealthQueryAnswer(cont)
            let stop = start(answer)
            guard let limit else { return }
            answer.arm(stop: stop, timer: Task {
                guard (try? await Task.sleep(for: limit)) != nil else { return }
                answer.timeOut()
            })
        }
    }
}

/// Hands a query handler's result to the waiting pass, once. Spelled like `CheckedContinuation`, so a handler
/// written for one reads the same.
struct HealthQueryAnswer<T>: @unchecked Sendable {
    // @unchecked: every field of `Box` is read and written under its lock.
    private final class Box: @unchecked Sendable {
        let lock = NSLock()
        var cont: CheckedContinuation<T, Error>?
        var stop: (() -> Void)?
        var timer: Task<Void, Never>?
    }

    private let state = Box()

    fileprivate init(_ cont: CheckedContinuation<T, Error>) { state.cont = cont }

    func resume(returning value: sending T) { finish(.success(value)) }
    func resume(throwing error: Error) { finish(.failure(error)) }

    fileprivate func arm(stop: @escaping () -> Void, timer: Task<Void, Never>) {
        state.lock.lock()
        let answered = state.cont == nil
        if !answered { (state.stop, state.timer) = (stop, timer) }
        state.lock.unlock()
        if answered { timer.cancel() }
    }

    fileprivate func timeOut() {
        state.lock.lock()
        let stop = state.cont == nil ? nil : state.stop
        state.lock.unlock()
        stop?()
        finish(.failure(HealthQueryWait.TimedOut()))
    }

    private func finish(_ result: sending Result<T, Error>) {
        state.lock.lock()
        let cont = state.cont, timer = state.timer
        (state.cont, state.stop, state.timer) = (nil, nil, nil)
        state.lock.unlock()
        timer?.cancel()
        cont?.resume(with: result)
    }
}
#endif
