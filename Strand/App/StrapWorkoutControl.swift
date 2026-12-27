import Foundation
import Combine
import StrandCore
#if os(iOS)
import UIKit
#endif

/// The running workout as the double tap needs it.
struct StrapWorkoutClock: Equatable {
    var start: Date
    var pausedAt: Date?
    /// Paused because the wearer stands still, not by their hand.
    var pausedAutomatically: Bool
    var pausedDuration: TimeInterval

    func activeSeconds(at now: Date) -> TimeInterval {
        max(0, min(now, pausedAt ?? now).timeIntervalSince(start) - pausedDuration)
    }
}

/// What a double tap does to workouts, so its order of events is tested without a strap (`StrapWorkoutControlTests`).
/// `AppModel` is the one real host; every call is the way the screens start, pause, finish and discard too.
@MainActor
protocol StrapWorkoutHost: AnyObject {
    var strapWorkoutClock: StrapWorkoutClock? { get }
    /// A strength or live session runs, or the last workout is not stored yet.
    var strapWorkoutBusy: Bool { get }
    /// False when nothing was started.
    func startStrapWorkout(_ sport: WorkoutCatalog.Sport, _ settings: WorkoutStartSettings) -> Bool
    /// Pauses the workout at the tap and keeps GPS running. Returns since when it is paused.
    func holdStrapWorkout(at now: Date) -> Date?
    func resumeStrapWorkout()
    func finishStrapWorkout(at end: Date)
    func discardStrapWorkout()
    func standByForStrapWorkout(_ on: Bool)
    /// The app is on screen again: a route that could not begin in the pocket begins now.
    func strapWorkoutAppOpened()
    func strapWorkoutBuzz(_ times: Int)
    func strapWorkoutLog(_ line: String)
}

/// "Start or finish a workout" as the strap's double tap: carries out what `StrapWorkoutTap` decides, holds a finish
/// open until it can no longer be taken back, and keeps a workout that was opened on the phone ready with GPS running
/// (iOS starts location only while the app is on screen).
@MainActor
final class StrapWorkoutControl: ObservableObject {
    static let shared = StrapWorkoutControl()

    /// A workout opened on the phone that starts with the next double tap.
    struct Ready: Equatable {
        var sport: WorkoutCatalog.Sport
        var settings: WorkoutStartSettings
        var endsAt: Date
    }

    @Published private(set) var ready: Ready?

    /// Where `BehaviorStore` keeps what the double tap does.
    nonisolated static let actionKey = "behavior.doubleTapAction"
    /// The sport chosen in the settings; empty is "Last used".
    nonisolated static let sportKey = "behavior.doubleTapWorkoutSport"
    nonisolated static let pendingStopKey = "workout.strapStop.pending"

    private weak var host: StrapWorkoutHost?
    private let defaults: UserDefaults
    private let sleeps: Bool
    private var startedByTap: (workout: Date, at: Date)?
    private var stopTimer: Task<Void, Never>?
    private var readyTimer: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []
    #if os(iOS)
    private var backgroundTime: UIBackgroundTaskIdentifier = .invalid
    #endif

    /// `sleeps` off leaves the timers to the test, which calls `settle` and `expireReady` itself.
    init(defaults: UserDefaults = .standard, sleeps: Bool = true) {
        self.defaults = defaults
        self.sleeps = sleeps
    }

    /// Called once the app has reopened a workout it was ended in. The publisher's first value, a turn later, carries
    /// out a finish that was still held.
    func attach(_ host: StrapWorkoutHost, workoutChanges: AnyPublisher<Bool, Never>? = nil) {
        self.host = host
        // A workout started another way ends the waiting. One turn later, so its own start takes over the running GPS.
        workoutChanges?
            .receive(on: RunLoop.main)
            .sink { [weak self] running in
                guard let self else { return }
                if running { self.endReady() }
                self.settle()
            }
            .store(in: &cancellables)
        #if os(iOS)
        NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                self?.settle()
                self?.expireReady()
                self?.host?.strapWorkoutAppOpened()
            }
            .store(in: &cancellables)
        #endif
    }

    // MARK: - The tap

    func tap(at now: Date = .now) {
        guard let host else { return }
        settle(at: now)
        let clock = host.strapWorkoutClock
        if startedByTap?.workout != clock?.start { startedByTap = nil }
        let answer = StrapWorkoutTap.answer(
            .init(running: clock != nil, startedByTapAt: startedByTap?.at.timeIntervalSince1970,
                  pendingStop: pendingStop, busy: host.strapWorkoutBusy),
            now: now.timeIntervalSince1970)
        guard carryOut(answer, at: now, host: host) else {
            host.strapWorkoutLog("Double-tap workout: nothing done (\(answer.rawValue))")
            return
        }
        host.strapWorkoutBuzz(answer.buzzes)
        host.strapWorkoutLog("Double-tap workout: \(answer.rawValue)")
    }

    private func carryOut(_ answer: StrapWorkoutTap.Answer, at now: Date, host: StrapWorkoutHost) -> Bool {
        switch answer {
        case .nothing:
            return false
        case .start:
            let name = StrapWorkoutTap.sport(chosen: defaults.string(forKey: Self.sportKey),
                                             recent: RecentSportsPrefs.recent(defaults))
            guard let sport = ready?.sport ?? WorkoutCatalog.sport(named: name) else { return false }
            let settings = ready?.settings ?? WorkoutStartSettings.remembered(for: sport, in: defaults)
            guard host.startStrapWorkout(sport, settings.valid(for: sport)),
                  let start = host.strapWorkoutClock?.start else { return false }
            endReady()
            RecentSportsPrefs.recordSelection(sport.name, in: defaults)
            startedByTap = (start, now)
            return true
        case .finish:
            guard let clock = host.strapWorkoutClock else { return false }
            let wasPaused = clock.pausedAt != nil && !clock.pausedAutomatically
            guard let pausedAt = host.holdStrapWorkout(at: now) else { return false }
            startedByTap = nil
            pendingStop = .init(workoutStart: clock.start.timeIntervalSince1970, tappedAt: now.timeIntervalSince1970,
                                pausedAt: pausedAt.timeIntervalSince1970, wasPaused: wasPaused)
            waitForSettlement()
            return true
        case .goOn:
            let wasPaused = pendingStop?.wasPaused == true
            clearPendingStop()
            if !wasPaused { host.resumeStrapWorkout() }
            return true
        case .takeBackStart:
            startedByTap = nil
            host.discardStrapWorkout()
            return true
        }
    }

    // MARK: - A held finish

    private(set) var pendingStop: StrapWorkoutTap.PendingStop? {
        get {
            defaults.data(forKey: Self.pendingStopKey)
                .flatMap { try? JSONDecoder().decode(StrapWorkoutTap.PendingStop.self, from: $0) }
        }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.pendingStopKey) }
    }

    /// Carries out a finish whose time is up. Asked by its timer, by the next tap, by every return to the app and
    /// after a relaunch, so a phone that slept through the ten seconds saves the workout with the same end.
    func settle(at now: Date = .now) {
        guard let host, let stop = pendingStop else { return }
        let clock = host.strapWorkoutClock
        let tapped = Date(timeIntervalSince1970: stop.tappedAt)
        switch StrapWorkoutTap.settle(stop, workoutStart: clock?.start.timeIntervalSince1970,
                                      pausedAt: clock?.pausedAt?.timeIntervalSince1970,
                                      activeSeconds: clock?.activeSeconds(at: tapped) ?? 0,
                                      now: now.timeIntervalSince1970) {
        case .wait:
            if stopTimer == nil { waitForSettlement() }
            return
        case .finish:
            clearPendingStop(keepingTime: true)
            host.finishStrapWorkout(at: tapped)
        case .discard:
            clearPendingStop()
            host.discardStrapWorkout()
            host.strapWorkoutLog("Double-tap workout: under a minute, not kept")
        case .drop:
            clearPendingStop()
        }
    }

    private func waitForSettlement() {
        guard sleeps else { return }
        stopTimer?.cancel()
        beginBackgroundTime()
        stopTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(StrapWorkoutTap.undoSeconds + 0.2))
            guard !Task.isCancelled else { return }
            self?.stopTimer = nil
            self?.settle()
        }
    }

    /// `keepingTime` leaves the granted background time to the saving that follows.
    private func clearPendingStop(keepingTime: Bool = false) {
        stopTimer?.cancel()
        stopTimer = nil
        pendingStop = nil
        guard keepingTime else { endBackgroundTime(); return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self, self.pendingStop == nil else { return }
            self.endBackgroundTime()
        }
    }

    // MARK: - Ready

    func getReady(_ sport: WorkoutCatalog.Sport, _ settings: WorkoutStartSettings, at now: Date = .now) {
        guard let host, host.strapWorkoutClock == nil, !host.strapWorkoutBusy,
              !WorkoutCatalog.isStrength(sport.name) else { return }
        let settings = settings.valid(for: sport)
        WorkoutStartSettings.record(settings, for: sport, in: defaults)
        ready = Ready(sport: sport, settings: settings, endsAt: now.addingTimeInterval(StrapWorkoutTap.readySeconds))
        host.standByForStrapWorkout(settings.gpsEnabled)
        guard sleeps else { return }
        readyTimer?.cancel()
        readyTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(StrapWorkoutTap.readySeconds))
            guard !Task.isCancelled else { return }
            self?.expireReady()
        }
    }

    /// Starts the waiting workout from the phone, as the double tap would.
    func startReady() {
        guard ready != nil else { return }
        tap()
    }

    func endReady() {
        readyTimer?.cancel()
        readyTimer = nil
        guard ready != nil else { return }
        ready = nil
        host?.standByForStrapWorkout(false)
    }

    func expireReady(at now: Date = .now) {
        if let ready, now >= ready.endsAt { endReady() }
    }

    // MARK: - Time in the background

    private func beginBackgroundTime() {
        #if os(iOS)
        endBackgroundTime()
        backgroundTime = UIApplication.shared.beginBackgroundTask(withName: "strap workout finish") { [weak self] in
            MainActor.assumeIsolated { self?.endBackgroundTime() }
        }
        #endif
    }

    private func endBackgroundTime() {
        #if os(iOS)
        guard backgroundTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTime)
        backgroundTime = .invalid
        #endif
    }
}

// MARK: - The app

extension AppModel: StrapWorkoutHost {
    var strapWorkoutClock: StrapWorkoutClock? {
        activeWorkout.map { StrapWorkoutClock(start: $0.start, pausedAt: $0.pausedAt,
                                              pausedAutomatically: workoutPausedByStandingStill,
                                              pausedDuration: $0.pausedDuration) }
    }

    var strapWorkoutBusy: Bool {
        if liveSessionActive || workoutSaveFailed { return true }
        if let strength = session.strength, !strength.isRetrospective { return true }
        return workoutCompletion.map { $0.status != .saved } ?? false
    }

    func startStrapWorkout(_ sport: WorkoutCatalog.Sport, _ settings: WorkoutStartSettings) -> Bool {
        // The summary of the last workout may still be open; it is stored, so it makes way.
        dismissWorkoutCompletion()
        startWorkout(sport: sport.name, targetZone: settings.targetZone, gpsEnabled: settings.gpsEnabled,
                     fromStrap: true)
        guard activeWorkout != nil else { return false }
        // Opening the phone shows the running workout.
        session.isPresented = true
        return true
    }

    func holdStrapWorkout(at now: Date) -> Date? { holdWorkout(at: now) }

    func resumeStrapWorkout() {
        if activeWorkout?.isPaused == true { toggleWorkoutPause() }
    }

    func finishStrapWorkout(at end: Date) { endWorkout(at: end, fromStrap: true) }

    func discardStrapWorkout() { discardWorkout() }

    func standByForStrapWorkout(_ on: Bool) {
        if on { gpsRecorder.standBy() } else { gpsRecorder.endStandBy() }
    }

    func strapWorkoutAppOpened() { gpsRecorder.appBecameActive() }

    func strapWorkoutBuzz(_ times: Int) { buzz(loops: UInt8(clamping: times)) }

    func strapWorkoutLog(_ line: String) { live.append(log: Self.stamped(line)) }
}
