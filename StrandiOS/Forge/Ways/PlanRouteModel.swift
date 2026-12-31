#if os(iOS)
import Observation
import StrandCore
import StrandTraining
import WhoopStore

/// Tells the open pages that a planned route was saved, brought in or deleted.
@MainActor
@Observable
final class PlannedRouteChanges {
    static let shared = PlannedRouteChanges()
    private(set) var count = 0
    func happened() { count += 1 }
}

/// A route while it is planned: the points, the steps back, and the ways between the points as they are found.
///
/// The ways come from the map data on the phone, then from Apple Maps after the wearer's yes, else they are straight lines. An edit ends the search
/// for the plan before it.
///
/// Analysis migration required: no.
@MainActor
@Observable
final class PlanRouteModel {
    /// What the next tap on the map does.
    enum Tap: Equatable { case add, move(Int), insert(Int) }

    private(set) var plan: RoutePlan
    /// Set when a stored route is changed.
    let id: String?
    var name = ""
    /// The number of the chosen point, from 0.
    private(set) var chosen: Int?
    private(set) var tap = Tap.add
    private(set) var isFinding = false
    /// Apple Maps did not answer the last time.
    private(set) var isUnreachable = false
    /// Map data on the phone holds the route: nobody has to be asked.
    private(set) var hasMapData = false
    /// Metres a second, the wearer's own; nil when it is not known.
    private(set) var pace: RoutePacer?
    /// The question about Apple Maps is to be shown.
    var asks = false
    private(set) var usesApple = AppleWays.allowed == true
    private(set) var isOpening = false
    private(set) var refusal: String?

    private var past: [RoutePlan] = []
    /// What was taken back, the last one at the end.
    private var ahead: [RoutePlan] = []
    private var hasAsked = false
    @ObservationIgnored private var search: Task<Void, Never>?
    @ObservationIgnored private let apple = AppleWays.shared

    /// What was planned and not saved is there again when the page is opened again, until the app ends.
    private static var drafts: [String: PlanRouteModel] = [:]
    static func open(_ id: String?, family: PlannedDay.Family?, shape: RoutePlan.Shape = .oneWay) -> PlanRouteModel {
        if let draft = drafts[id ?? ""] { return draft }
        return PlanRouteModel(id: id, family: family, shape: shape)
    }

    /// A route that was deleted has no draft either.
    static func forget(_ id: String) { drafts[id] = nil }

    private init(id: String?, family: PlannedDay.Family?, shape: RoutePlan.Shape) {
        self.id = id
        plan = RoutePlan(family: family ?? .running, shape: shape)
    }

    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !ahead.isEmpty }
    var canSave: Bool { plan.isReady && !isFinding && !isOpening }
    /// A ride drawn along ways for walking.
    var ridesOnFootways: Bool { plan.family == .cycling && !AppleWays.knowsRides && plan.legs.contains { $0.source == .apple } }

    // MARK: Editing

    func tapped(_ place: RouteFix) {
        switch tap {
        case .add:
            chosen = nil
            edit(.add(place))
        case .move(let i):
            edit(.move(i, to: place))
        case .insert(let i):
            let before = plan.points.count
            edit(.insert(place, after: i))
            if plan.points.count > before { chosen = i + 1 }
        }
        tap = .add
    }

    func choose(_ i: Int?) {
        chosen = i
        tap = .add
    }
    /// Waits for the tap that says where; a second press takes it back.
    func wait(for next: Tap) { tap = tap == next ? .add : next }

    func removeChosen() {
        guard let i = chosen else { return }
        choose(nil)
        edit(.remove(i))
    }

    func edit(_ change: RoutePlan.Edit) {
        let next = plan.applying(change)
        guard next != plan else { return }
        replace(next)
    }

    /// Everything away, which can be undone as every step.
    func startOver() {
        choose(nil)
        replace(RoutePlan(family: plan.family, shape: plan.shape))
    }

    func undo() {
        guard let last = past.popLast() else { return }
        choose(nil)
        ahead.append(plan)
        plan = last
        find()
    }

    func redo() {
        guard let next = ahead.popLast() else { return }
        choose(nil)
        past.append(plan)
        plan = next
        find()
    }

    private func replace(_ next: RoutePlan) {
        past.append(plan)
        if past.count > 100 { past.removeFirst() }
        ahead = []
        plan = next
        Self.drafts[id ?? ""] = self
        find()
    }

    // MARK: Finding the ways

    /// The wearer's answer about Apple Maps, here or on the switch.
    func use(apple isOn: Bool) {
        asks = false
        AppleWays.allowed = isOn
        usesApple = isOn
        // Switched off, what was found stays and nothing further is asked: the search that runs ends here.
        if isOn { again() } else { find() }
    }

    /// The switch: the first time it shows what happens, before anything is sent.
    func turn(apple isOn: Bool) {
        if isOn, AppleWays.allowed == nil { asks = true } else { use(apple: isOn) }
    }

    /// Looks for every way again. No step to undo: the points stay.
    func again() {
        plan = plan.applying(.reopen)
        find()
    }

    private func find() {
        search?.cancel()
        isUnreachable = false
        isFinding = !plan.gaps.isEmpty
        let asked = plan
        search = Task { [weak self] in
            let covered = await Self.covers(asked)
            guard let self, !Task.isCancelled else { return }
            hasMapData = covered
            guard !asked.gaps.isEmpty else { return }
            var found = covered ? await RoutePaths.fill(asked, folder: RegionShelf.folder) : asked
            guard !Task.isCancelled else { return }
            if usesApple {
                plan = found
                for gap in found.gaps {
                    let answer = await apple.way(gap, family: found.family)
                    guard !Task.isCancelled else { return }
                    if case .way(let line) = answer { found.fill(gap, path: line, source: .apple) }
                    if case .unreachable = answer {
                        isUnreachable = true
                        break
                    }
                    plan = found
                }
            } else if !found.gaps.isEmpty, !covered, AppleWays.allowed == nil, !hasAsked {
                hasAsked = true
                asks = true
            }
            found.fillStraight()
            plan = found
            isFinding = false
        }
    }

    private nonisolated static func covers(_ plan: RoutePlan) async -> Bool {
        guard let last = plan.points.last else { return false }
        return RoutePaths.covers(last, folder: RegionShelf.folder)
    }

    // MARK: Store

    /// Reads the stored route that is to be changed. A draft of it goes first.
    func open(_ repo: Repository) async {
        guard let id, past.isEmpty, plan.points.isEmpty else { return }
        isOpening = true
        defer { isOpening = false }
        guard let store = await repo.storeHandle(), let route = try? await PlannedRouteBook.route(id, store: store) else {
            refusal = RoutePlanText.refusal(.notFound).words
            return
        }
        plan = route.plan
        name = route.name
        find()
    }

    func readPace(_ repo: Repository) async {
        let family = plan.family
        guard let store = await repo.storeHandle() else { return }
        let read = try? await WayPace.pacer(family, store: store, now: WaysClock.now, timeZone: .current)
        guard family == plan.family, !Task.isCancelled else { return }
        pace = read
    }

    /// Stores both parts as routes of their own. True when they are there.
    func split(at i: Int, _ repo: Repository) async -> Bool {
        refusal = nil
        do {
            guard let store = await repo.storeHandle() else { throw CancellationError() }
            try await PlannedRouteBook.split(plan, at: i, name: name, store: store, now: WaysClock.now)
            Self.drafts[id ?? ""] = nil
            PlannedRouteChanges.shared.happened()
            return true
        } catch let r as PlannedRouteBook.Refusal {
            refusal = RoutePlanText.refusal(r).words
        } catch {
            refusal = String(localized: "That could not be saved. Nothing was changed.")
        }
        return false
    }

    /// The stored route, or nil with a sentence that says why not.
    func save(_ repo: Repository) async -> PlannedRoute? {
        refusal = nil
        do {
            guard let store = await repo.storeHandle() else { throw CancellationError() }
            let saved = try await PlannedRouteBook.save(plan, name: name, id: id, store: store, now: WaysClock.now)
            Self.drafts[id ?? ""] = nil
            PlannedRouteChanges.shared.happened()
            return saved
        } catch let r as PlannedRouteBook.Refusal {
            refusal = RoutePlanText.refusal(r).words
        } catch {
            refusal = String(localized: "That could not be saved. Nothing was changed.")
        }
        return nil
    }
}
#endif
