import Combine
import XCTest
import WhoopStore
@testable import Strand

/// The split of `Repository`'s fast counters (`RepositoryRevisions`) and the relay behind `@WatchedRepository` and
/// `@WatchedStrap`: a view is told of every change it named, once per burst, and of nothing else.
/// Which signals each view has to name is checked on the sources by `Tools/test_repository_watch.py`.
@MainActor
final class RepositoryWatchTests: XCTestCase {
    private var bag: Set<AnyCancellable> = []

    override func tearDown() async throws { bag.removeAll() }

    /// Lets the relay's comparison, queued on the main queue, run.
    private func settle() async {
        for _ in 0..<3 {
            await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
        }
    }

    private final class Count { var value = 0 }

    private func count<P: Publisher>(_ publisher: P) -> Count where P.Failure == Never {
        let count = Count()
        publisher.sink { _ in count.value += 1 }.store(in: &bag)
        return count
    }

    private func watch(_ repo: Repository, _ signals: RepositorySignal...) -> (ChangeRelay<RepositoryFacts>, Count) {
        let relay = ChangeRelay<RepositoryFacts>()
        relay.follow(repo, changes: repo.watchedChanges) { [weak repo] in repo.map { RepositoryFacts($0, signals) } }
        return (relay, count(relay.objectWillChange))
    }

    // MARK: The counters

    func testTheFastCountersNoLongerRedrawObserversOfTheRepository() async {
        let repo = Repository(deviceId: "watch")
        let redraws = count(repo.objectWillChange)
        repo.noteAnalysisPassFinished()
        repo.noteEnergyPresentationChanged()
        repo.revisions.publish({ var next = DataRevisions(); next.workouts = 3; return next }())
        await settle()
        XCTAssertEqual(redraws.value, 0)
    }

    func testTheRepositoryAnswersWithTheCountersItWrote() {
        let repo = Repository(deviceId: "watch")
        let workouts = repo.reloadKey(.workouts), sleep = repo.reloadKey(.sleep), derived = repo.derivedReload
        repo.noteAnalysisPassFinished()
        repo.noteEnergyPresentationChanged()
        repo.revisions.publish({ var next = DataRevisions(); next.workouts = 3; return next }())
        XCTAssertEqual(repo.analysisRevision, 1)
        XCTAssertEqual(repo.energyPresentationRevision, 1)
        XCTAssertEqual(repo.dataRevisions.workouts, 3)
        XCTAssertNotEqual(repo.reloadKey(.workouts), workouts)
        XCTAssertEqual(repo.reloadKey(.sleep), sleep)
        XCTAssertNotEqual(repo.derivedReload, derived)
    }

    func testEqualCountersAreNotPublishedAgain() {
        let revisions = RepositoryRevisions()
        let notices = count(revisions.objectWillChange)
        revisions.publish(DataRevisions())
        XCTAssertEqual(notices.value, 0)
        var next = DataRevisions(); next.sleep = 1
        revisions.publish(next)
        revisions.publish(next)
        XCTAssertEqual(notices.value, 1)
    }

    /// A meal logged while the days are scored again shows at once; everything the pass writes waits for its end.
    func testOnlyFoodIsPublishedDuringAnAnalysisPass() {
        var shown = DataRevisions(); shown.daily = 2; shown.food = 1
        var stored = shown; stored.daily = 40; stored.sleep = 9; stored.food = 2
        var expected = shown; expected.food = 2
        XCTAssertEqual(Repository.published(stored, shown: shown, passRuns: true), expected)
        XCTAssertEqual(Repository.published(stored, shown: shown, passRuns: false), stored)
    }

    // MARK: The relay

    func testEverySignalReachesTheViewThatNamesIt() async {
        let repo = Repository(deviceId: "watch")
        let cases: [(String, RepositorySignal, @MainActor () -> Void)] = [
            ("loaded", .refresh, { repo.loaded.toggle() }),
            ("loaded, derived", .derived, { repo.loaded.toggle() }),
            ("loaded, sleep pages", .sleepPages, { repo.loaded.toggle() }),
            ("analysis", .analysis, { repo.noteAnalysisPassFinished() }),
            ("analysis, derived", .derived, { repo.noteAnalysisPassFinished() }),
            ("energy", .energy, { repo.noteEnergyPresentationChanged() }),
            ("energy, derived", .derived, { repo.noteEnergyPresentationChanged() }),
            ("hydration", .hydration, { repo.noteHydrationChanged() }),
            ("cycle", .cycle, { repo.noteCycleTrackingChanged() }),
            ("workout notes", .workoutNotes, { repo.noteWorkoutAnnotationsChanged() }),
            ("titles", .titles, { repo.sessionTitles["a"] = "Legs" }),
            ("guidance", .guidance, { repo.trainingGuidance = nil }),
            ("loads", .loads, { repo.readinessLoadContext = nil }),
        ]
        for (name, signal, change) in cases {
            let (relay, redraws) = watch(repo, signal)
            change()
            await settle()
            XCTAssertEqual(redraws.value, 1, name)
            withExtendedLifetime(relay) {}
        }
    }

    func testEveryKindOfDataReachesOnlyItsOwnViews() async {
        let repo = Repository(deviceId: "watch")
        var next = DataRevisions()
        for kind in DataRevisions.Kind.allCases {
            let other: DataRevisions.Kind = kind == .journal ? .workouts : .journal
            let (own, ownRedraws) = watch(repo, .data(kind))
            let (foreign, foreignRedraws) = watch(repo, .data(other))
            let (sleep, sleepRedraws) = watch(repo, .sleepPages)
            next[kind] += 1
            repo.revisions.publish(next)
            await settle()
            XCTAssertEqual(ownRedraws.value, 1, kind.rawValue)
            XCTAssertEqual(foreignRedraws.value, 0, kind.rawValue)
            XCTAssertEqual(sleepRedraws.value, [.sleep, .daily, .series].contains(kind) ? 1 : 0, kind.rawValue)
            withExtendedLifetime((own, foreign, sleep)) {}
        }
    }

    func testAChangeNobodyNamedIsNotPassedOn() async {
        let repo = Repository(deviceId: "watch")
        let (relay, redraws) = watch(repo, .titles)
        repo.loaded = true
        repo.noteHydrationChanged()
        repo.noteAnalysisPassFinished()
        await settle()
        XCTAssertEqual(redraws.value, 0)
        withExtendedLifetime(relay) {}
    }

    func testABurstIsOneNoticeThatArrivesAfterTheLastValue() async {
        let repo = Repository(deviceId: "watch")
        let (relay, redraws) = watch(repo, .refresh, .hydration, .analysis)
        var seen: [Int] = []
        relay.objectWillChange.sink { seen.append(repo.hydrationSeq) }.store(in: &bag)
        repo.loaded = true
        repo.noteHydrationChanged()
        repo.noteHydrationChanged()
        repo.noteAnalysisPassFinished()
        await settle()
        XCTAssertEqual(redraws.value, 1)
        XCTAssertEqual(seen, [2])
        repo.noteHydrationChanged()
        await settle()
        XCTAssertEqual(redraws.value, 2, "the next change is told as well")
    }

    func testAnotherStrapReachesEveryView() async {
        let repo = Repository(deviceId: "watch")
        let (relay, redraws) = watch(repo, .titles)
        let observers = count(repo.objectWillChange)
        XCTAssertTrue(repo.adoptActiveDeviceId("watch-2"))
        await settle()
        XCTAssertEqual(redraws.value, 1)
        XCTAssertEqual(observers.value, 1, "views that observe the whole repository are told too")
        withExtendedLifetime(relay) {}
    }

    func testTheFirstCounterOfANewDayRedrawsEveryObserver() {
        let repo = Repository(deviceId: "watch")
        let observers = count(repo.objectWillChange)
        repo.announceNewDay()
        XCTAssertEqual(observers.value, 0, "the same day")
        repo.announceNewDay("2030-01-02|2030-01-02")
        repo.announceNewDay("2030-01-02|2030-01-02")
        XCTAssertEqual(observers.value, 1)
    }

    func testFollowingTheSameSourceAgainKeepsAPendingChange() async {
        let repo = Repository(deviceId: "watch")
        let (relay, redraws) = watch(repo, .hydration)
        repo.noteHydrationChanged()
        // SwiftUI calls `update()` before every body, also between a change and its notice.
        relay.follow(repo, changes: repo.watchedChanges) { RepositoryFacts(repo, [.hydration]) }
        await settle()
        XCTAssertEqual(redraws.value, 1)
    }

    // MARK: The strap

    func testAHeartRateDoesNotRedrawABatteryReadout() async {
        let live = LiveState()
        let relay = ChangeRelay<StrapFacts>()
        relay.follow(live, changes: live.objectWillChange.eraseToAnyPublisher()) { StrapFacts(live, [.battery, .link]) }
        let redraws = count(relay.objectWillChange)
        live.heartRate = 61
        live.rr = [980]
        live.heartRate = 62
        await settle()
        XCTAssertEqual(redraws.value, 0)
        live.batteryPct = 54
        await settle()
        XCTAssertEqual(redraws.value, 1)
        live.connected.toggle()
        await settle()
        XCTAssertEqual(redraws.value, 2)
    }

    func testTheLastSyncMovesOnWithTheMinute() {
        let live = LiveState()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(StrapFacts(live, [.sync], now: start), StrapFacts(live, [.sync], now: start.addingTimeInterval(20)))
        XCTAssertNotEqual(StrapFacts(live, [.sync], now: start), StrapFacts(live, [.sync], now: start.addingTimeInterval(60)))
        XCTAssertEqual(StrapFacts(live, [.battery], now: start), StrapFacts(live, [.battery], now: start.addingTimeInterval(60)))
    }

    func testEveryStrapSignalCarriesItsValues() {
        let changes: [(StrapSignal, @MainActor (LiveState) -> Void)] = [
            (.link, { $0.connected.toggle() }), (.link, { $0.activeIsWhoop.toggle() }),
            (.battery, { $0.batteryPct = 12 }), (.battery, { $0.charging = true }), (.battery, { $0.ouraBatteryPct = 9 }),
            (.sync, { $0.backfilling.toggle() }), (.sync, { $0.lastSyncedAt = 5 }),
            (.history, { $0.historyFrontierUnix = 5 }), (.history, { $0.backfilling.toggle() }),
            (.wrist, { $0.wristEventThisLink = false }), (.wrist, { $0.worn.toggle() }),
        ]
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        for (index, (signal, change)) in changes.enumerated() {
            let live = LiveState()
            let before = StrapFacts(live, [signal], now: now)
            change(live)
            XCTAssertNotEqual(StrapFacts(live, [signal], now: now), before, "change \(index) of \(signal)")
        }
    }

    // MARK: Prepared values

    func testTheLatestConsistencyIsTheSeriesNewest() {
        for count in [0, 1, 2, 3, 5, 14, 15, 40] {
            let sleeps = (0..<count).map { night in
                let start = 1_780_000_000 + night * 86_400 + (night * 7919 % 97) * 90
                return CachedSleepSession(startTs: start, endTs: start + 28_000, efficiency: 0.9, restingHr: 50,
                                          avgHrv: 60, stagesJSON: nil)
            }
            XCTAssertEqual(SleepModel.latestConsistency(days: [], sleeps: sleeps, importedSleep: [:]),
                           SleepModel.consistencySeries(days: [], sleeps: sleeps, importedSleep: [:]).series.last,
                           "\(count) nights")
        }
    }

    // MARK: The held clock

    func testAHeldLoopGoesOnFromItsPose() {
        let clock = HeldClock()
        XCTAssertEqual(clock.phase(100, held: false), 100)
        XCTAssertEqual(clock.phase(101, held: true), 101)
        XCTAssertEqual(clock.phase(107, held: true), 101, "the pose stands while held")
        XCTAssertEqual(clock.phase(109, held: false), 101, "and goes on from there")
        XCTAssertEqual(clock.phase(110, held: false), 102)
    }
}
