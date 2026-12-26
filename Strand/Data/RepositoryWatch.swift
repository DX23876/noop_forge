import Combine
import SwiftUI
import StrandCore
import WhoopStore

// Analysis migration required: no. Which views redraw on which change; no stored or derived value moves.

/// The store's fast counters, apart from `Repository`.
///
/// A strap sync moves `data` up to three times a second, and every analysis pass and energy window moves the other
/// two. As `@Published` values of `Repository` each move ran the body of every view that observes it, whether or not
/// it reads a counter. `Repository` stays the one writer and still answers the same names (`dataRevisions`,
/// `analysisRevision`, `energyPresentationRevision`, `reloadKey`, `derivedReload`), but reading them there no longer
/// redraws anything: a view that depends on one says so with `@WatchedRepository`.
@MainActor
final class RepositoryRevisions: ObservableObject {
    /// Change counters per kind of stored data, published at most every 300 ms.
    @Published private(set) var data = DataRevisions()
    /// Bumped at the end of every daily-analysis pass.
    @Published private(set) var analysis = 0
    /// Bumped after an energy-model window commits.
    @Published private(set) var energy = 0

    func publish(_ next: DataRevisions) { if next != data { data = next } }
    func bumpAnalysis() { analysis &+= 1 }
    func bumpEnergy() { energy &+= 1 }
}

/// What can change in `Repository`, as a view names it. A view lists every signal its body reads, `.task(id:)` keys
/// included; `Tools/test_repository_watch.py` compares the list with what the view reads.
enum RepositorySignal: Hashable, Sendable {
    /// A finished `refresh()`: days, nights, baselines, traits, vitals, freshness, `loaded` and `refreshSeq`.
    case refresh
    /// Everything `derivedReload` holds: a refresh, a finished analysis pass, a committed energy window.
    case derived
    /// Everything a `SleepPresentationRevision` holds.
    case sleepPages
    case analysis, energy
    case hydration, cycle, workoutNotes, sleepEdits
    /// The training advice, the training load behind Readiness and the names of the strength sessions.
    case guidance, loads, titles
    /// One kind of stored data, for a view keyed on `reloadKey`.
    case data(DataRevisions.Kind)

    @MainActor
    fileprivate func counters(of repo: Repository) -> [Int] {
        switch self {
        case .refresh: return [repo.refreshSeq, repo.loaded ? 1 : 0]
        case .derived:
            return [repo.refreshSeq, repo.loaded ? 1 : 0, repo.analysisRevision, repo.energyPresentationRevision]
        case .sleepPages:
            return [repo.refreshSeq, repo.loaded ? 1 : 0, repo.sleepPresentationRevision]
                + repo.dataRevisions.key(.sleep, .daily, .series)
        case .analysis: return [repo.analysisRevision]
        case .energy: return [repo.energyPresentationRevision]
        case .hydration: return [repo.hydrationSeq]
        case .cycle: return [repo.cycleTrackingSeq]
        case .workoutNotes: return [repo.workoutAnnotationRevision]
        case .sleepEdits: return [repo.sleepPresentationRevision]
        case .guidance: return [repo.trainingGuidanceSeq]
        case .loads: return [repo.readinessLoadSeq]
        case .titles: return [repo.sessionTitlesSeq]
        case .data(let kind): return [repo.dataRevisions[kind]]
        }
    }
}

/// The state of the named signals at one moment. The strap and the day belong to every one of them: both change what
/// a view reads without moving a counter.
struct RepositoryFacts: Equatable {
    let counters: [Int]
    let device: String
    let day: String

    @MainActor
    init(_ repo: Repository, _ signals: [RepositorySignal]) {
        counters = signals.flatMap { $0.counters(of: repo) }
        device = repo.deviceId
        day = Repository.reloadDay()
    }
}

/// Passes a change of a large observable object on only when the facts a view reads moved.
///
/// `objectWillChange` fires before the new value is stored, so the comparison waits for the main queue, which also
/// runs while a page scrolls. All changes of one turn are compared once: a refresh that assigns ten values is one
/// notice.
@MainActor
final class ChangeRelay<Facts: Equatable>: ObservableObject {
    private weak var source: AnyObject?
    private var last: Facts?
    private var waiting = false
    private var subscription: AnyCancellable?

    nonisolated init() {}

    /// Starts following `source`; the same source a second time changes nothing, so it can run before every body.
    func follow(_ source: AnyObject, changes: @autoclosure () -> AnyPublisher<Void, Never>,
                facts: @escaping @MainActor () -> Facts?) {
        guard self.source !== source else { return }
        self.source = source
        last = facts()
        subscription = changes().sink { [weak self] in
            // Both sources live on the main actor and publish there.
            MainActor.assumeIsolated {
                guard let self, !self.waiting else { return }
                self.waiting = true
                DispatchQueue.main.async { [weak self] in
                    MainActor.assumeIsolated { self?.compare(facts()) }
                }
            }
        }
    }

    private func compare(_ now: Facts?) {
        waiting = false
        guard now != last else { return }
        last = now
        objectWillChange.send()
    }
}

/// The repository for a view, redrawing it only on the signals it names.
///
///     @WatchedRepository(.data(.workouts), .titles) private var repo: Repository
///
/// Without a signal (`@WatchedRepository()`) the view only calls the repository and never redraws because of it. `@EnvironmentObject` instead
/// runs the body on every published change of the repository, read or not, and never on the counters in
/// `RepositoryRevisions`.
@propertyWrapper
struct WatchedRepository: DynamicProperty {
    @Environment(\.dashboardAppModel) private var model
    @StateObject private var relay = ChangeRelay<RepositoryFacts>()
    private let signals: [RepositorySignal]

    init(_ signals: RepositorySignal...) { self.signals = signals }

    @MainActor var wrappedValue: Repository {
        guard let model else { fatalError("No AppModel in the environment: apply dashboardPresentationScope(model:)") }
        return model.repo
    }

    /// SwiftUI calls this on the main thread before every body.
    nonisolated func update() {
        MainActor.assumeIsolated {
            guard !signals.isEmpty, let repo = model?.repo else { return }
            let signals = signals
            relay.follow(repo, changes: repo.watchedChanges) { [weak repo] in
                repo.map { RepositoryFacts($0, signals) }
            }
        }
    }
}

extension Repository {
    /// Every published change of the repository and of its fast counters.
    var watchedChanges: AnyPublisher<Void, Never> {
        objectWillChange.merge(with: revisions.objectWillChange).eraseToAnyPublisher()
    }
}
