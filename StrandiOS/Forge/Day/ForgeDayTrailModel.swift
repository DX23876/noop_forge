#if os(iOS)
import Foundation
import StrandAnalytics
import StrandCore
import StrandDesign
import WhoopStore

/// What the day page reads for one day: the pulse line, the entries along it and the week above. Every figure is one
/// another page already shows, read through the same functions.
///
/// Analysis migration required: no (stored values, read only).
@MainActor
final class ForgeDayTrailModel: ObservableObject {
    struct Read {
        let day: String
        let from: Int, to: Int, now: Int
        let points: [DayTrail.Point]
        let samples: [(ts: Int, bpm: Double)]
        var entries: [DayPage.Entry]
        var foods: [String: FoodLogEntry] = [:]
        var drinks: [String: (entry: HydrationEntry, day: String)] = [:]
        var weights: [String: WeightEntry] = [:]
        var workouts: [String: WorkoutRow] = [:]
        /// The wearer's own plans by the id of their entry, and what is planned after today.
        var plans: [String: DayPlan.Occurrence] = [:]
        var comingUp: [DayPlan.Occurrence] = []
    }

    struct WeekDay: Identifiable, Equatable {
        let id: String
        let date: Date
        /// 24 hours of pulse levels, nil where nothing was measured.
        let hours: [Double?]
        let ahead: Bool
    }

    @Published private(set) var read: Read?
    @Published private(set) var week: [WeekDay] = []
    /// Entries whose delete waits on its undo.
    @Published private(set) var hidden: Set<String> = []

    // MARK: Reading

    func load(_ day: String, repo: Repository, profile: ProfileStore, scale: EffortScale) async {
        guard let midnightDate = StoreReader.localDay(fromKey: day),
              let nextDate = Calendar.current.date(byAdding: .day, value: 1, to: midnightDate),
              let store = await repo.storeHandle() else { return }
        let clock = Date(), now = Int(clock.timeIntervalSince1970)
        let midnight = Int(midnightDate.timeIntervalSince1970), next = Int(nextDate.timeIntervalSince1970)
        let back = max(2, (now - midnight) / 86_400 + 3)
        let sleep = await ForgeRecentSleep.load(repo: repo, days: back, ending: (midnight - 43_200)...(next + 86_400))
        func seconds(_ date: Date) -> Int { Int(date.timeIntervalSince1970) }
        let nights = sleep.nights.map { DayPage.Sleep(start: seconds($0.start), end: seconds($0.end), minutes: $0.asleepMinutes) }
        let naps = sleep.naps.map { DayPage.Sleep(start: seconds($0.start), end: seconds($0.end), minutes: $0.minutesAsleep) }
        let window = DayTrail.window(midnight: midnight, nextMidnight: next, nights: nights.map { $0.start...max($0.start, $0.end) })
        let from = window.lowerBound, to = window.upperBound
        let samples = await repo.hrBuckets(from: from - 1_800, to: min(now, to + 1_800), bucketSeconds: DayTrail.step).map { (ts: $0.ts, bpm: $0.bpm) }
        let anchors = Self.anchors(day: day, repo: repo, profile: profile)

        var input = DayPage.Input()
        // The night this day ends in belongs to the next page; the line ends where it begins.
        input.nights = nights.filter { $0.start < to }
        input.naps = naps
        let rows = await repo.workoutRows(days: back, reconcileHrCap: 0).filter { $0.endTs >= from && $0.startTs < to }
        input.workouts = rows.map { row in
            DayPage.Workout(id: Self.id(row), start: row.startTs, end: row.endTs, sport: row.sport, name: Repository.sessionName(row, titles: repo.sessionTitles),
                            detail: Self.detail(row), effort: row.strain.map { ForgeToday.effortText($0, scale: scale) })
        }
        // A late drink or meal counts to the evening before, so the days beside are read too.
        let days = [-1, 0, 1].map { ForgeDayStep.shifted(day, by: $0) }
        let foods = await FoodLog.named((try? await store.foodLogEntries(from: days[0], to: days[2])) ?? []).filter { $0.loggedAt >= from && $0.loggedAt < to }
        input.foods = foods
        var drinks: [String: (entry: HydrationEntry, day: String)] = [:]
        for key in days { for entry in repo.hydrationEntries(day: key) { drinks[entry.id.uuidString] = (entry, key) } }
        input.drinks = drinks.values.map { .init(id: $0.entry.id.uuidString, at: seconds($0.entry.loggedAt), ml: Double($0.entry.amountMl)) }
        input.caffeine = CaffeineLogStore.shared.intakes.map { .init(id: $0.id.uuidString, at: seconds($0.at), mg: $0.mg, imported: $0.isImported) }
        let weights = await repo.weightEntries(days: back).filter { $0.takenAt != nil }
        input.weights = weights.compactMap { w in
            w.takenAt.map { .init(id: w.id, at: seconds($0), text: UnitFormatter.massFromKilograms(w.value, system: UnitPrefs.bodySystem)) }
        }
        input.ecgs = ((try? await store.ecgReadings(endingFrom: from)) ?? []).map { .init(id: $0.id, at: $0.endTs, pulse: $0.averageHr) }
        input.fasts = await FastingTimer.ended(store: store, now: now, days: back).compactMap(FastingTimer.line)
            .map { .init(id: $0.id, end: $0.endTs, text: $0.durationText) }
        input.moments = await MarkedMomentsModel.shared.lines(from: Date(timeIntervalSince1970: TimeInterval(from)),
                                                              to: min(clock, Date(timeIntervalSince1970: TimeInterval(to))), repo: repo)
            .map { .init(ts: $0.ts, note: $0.note, pulse: $0.pulse) }
        let plans = (try? await DayPlan.occurrences(from: days[0], to: days[2], store: store, timeZone: .current)) ?? []
        input.plans = plans
        let comingUp = now < to ? (try? await DayPlan.upcoming(after: day, store: store, timeZone: .current)) ?? [] : []
        if now < to {
            input.bedtime = ForgeToday.plannedBedtime(now: clock).map(seconds)
            input.planned = CoachPlanStore.shared.proposals.filter { $0.day == day && $0.status.isCommitment && $0.status != .completed }.compactMap { plan in
                plan.time.map { .init(id: plan.id.uuidString, at: seconds($0), sport: plan.sport, minutes: plan.durationMin) }
            }
        }
        let entries = DayPage.entries(input, from: from, to: to, now: now, units: WaterText.units)
        guard !Task.isCancelled else { return }
        // A bedtime after midnight is still this day's end.
        let last = max(to, entries.last.map { $0.ahead ? ($0.end ?? $0.start) + 900 : to } ?? to)
        read = Read(day: day, from: from, to: last, now: now,
                    points: DayTrail.points(samples: samples, asleep: (nights + naps).map { $0.start...max($0.start, $0.end) }, from: from, to: last, now: now, anchors: anchors),
                    samples: samples, entries: entries,
                    foods: Dictionary(foods.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }), drinks: drinks,
                    weights: Dictionary(weights.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }),
                    workouts: Dictionary(rows.map { (Self.id($0), $0) }, uniquingKeysWith: { a, _ in a }),
                    plans: Dictionary(plans.map { ("plan-\($0.id)", $0) }, uniquingKeysWith: { a, _ in a }), comingUp: comingUp)
    }

    /// Seven days up to today, or the seven before those and so on: a Monday shows a week that has been, not one to come.
    func loadWeek(_ day: String, repo: Repository, profile: ProfileStore) async {
        let calendar = Calendar.current
        guard let date = StoreReader.localDay(fromKey: day), let today = StoreReader.localDay(fromKey: Repository.logicalDayKey(Date())) else { return }
        let back = max(0, calendar.dateComponents([.day], from: date, to: today).day ?? 0) / 7
        guard let start = calendar.date(byAdding: .day, value: -7 * back - 6, to: today) else { return }
        let starts = (0...7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        guard starts.count == 8 else { return }
        let now = Date()
        let samples = await repo.hrBuckets(from: Int(starts[0].timeIntervalSince1970), to: Int(min(now, starts[7]).timeIntervalSince1970), bucketSeconds: 1_800)
            .map { (ts: $0.ts, bpm: $0.bpm) }
        guard !Task.isCancelled else { return }
        week = zip(starts, starts.dropFirst()).map { a, b in
            let key = Repository.localDayKey(a)
            return WeekDay(id: key, date: a, hours: DayTrail.hours(samples: samples, midnight: Int(a.timeIntervalSince1970), nextMidnight: Int(b.timeIntervalSince1970),
                                                                   anchors: Self.anchors(day: key, repo: repo, profile: profile)), ahead: a > now)
        }
    }

    /// The pulse scale as it stood on that day: its own resting pulse, else the last one before it.
    private static func anchors(day: String, repo: Repository, profile: ProfileStore) -> [Double] {
        let resting = repo.days.last(where: { $0.day <= day && ($0.restingHr ?? 0) > 0 })?.restingHr.map(Double.init)
        return HeartRateColorScale.anchors(zones: profile.hrZoneSet, restingHR: resting)
    }

    static func id(_ row: WorkoutRow) -> String { "\(row.startTs)|\(row.sport)" }

    private static func detail(_ row: WorkoutRow) -> String {
        var parts = [DurationText.words((row.durationS ?? Double(max(row.endTs - row.startTs, 0))) / 60)]
        if let metres = row.distanceM, metres > 0 {
            parts.append(UnitFormatter.distanceFromMeters(metres, system: ForgeQuickLineModel.units.distance))
        } else if let kcal = row.energyKcal, kcal > 0 { parts.append("\(Int(kcal.rounded())) kcal") }
        return parts.joined(separator: " · ")
    }

    // MARK: Changing

    static func canDelete(_ entry: DayPage.Entry, in read: Read) -> Bool {
        switch entry.kind {
        case .meal, .drinks, .moment, .fast: return true
        case .caffeine: return !entry.refs.isEmpty
        case .weight: return entry.refs.first.flatMap { read.weights[$0] }?.isEditable == true
        case .night, .nap, .workout, .ecg, .bedtime, .planned, .plan: return false
        }
    }

    /// Hides the entry at once; it is deleted when the undo bar goes.
    func delete(_ entry: DayPage.Entry, undo: ForgeUndoQueue, repo: Repository, profile: ProfileStore) {
        guard let read else { return }
        hidden.insert(entry.id)
        undo.offer(String(localized: "Deleted: \(entry.title)"), failure: String(localized: "Not deleted. Your entry is still there."),
                   undo: { [weak self] in _ = self?.hidden.remove(entry.id) },
                   commit: { [weak self] in
                       let done = await Self.remove(entry, read: read, repo: repo, profile: profile)
                       if done { self?.drop(entry.id) }
                       return done
                   })
    }

    /// Gone from the page before it reads again, so it never flashes back.
    private func drop(_ id: String) {
        read?.entries.removeAll { $0.id == id }
        hidden.remove(id)
    }

    private static func remove(_ entry: DayPage.Entry, read: Read, repo: Repository, profile: ProfileStore) async -> Bool {
        guard let store = await repo.storeHandle() else { return false }
        switch entry.kind {
        case .meal:
            let removed = await FoodPot.delete(store: store, ids: entry.refs)
            FoodHealthSync.removed(removed)
            return !removed.isEmpty
        case .drinks:
            for drink in entry.refs.compactMap({ read.drinks[$0] }) { await repo.deleteHydrationEntry(id: drink.entry.id, day: drink.day) }
            return true
        case .caffeine:
            entry.refs.compactMap(UUID.init(uuidString:)).forEach { CaffeineLogStore.shared.remove($0) }
            return true
        case .weight:
            guard let id = entry.refs.first, await repo.deleteWeight(id: id) else { return false }
            await repo.reconcileProfileWeight(profile)
            return true
        case .fast:
            guard let id = entry.refs.first else { return false }
            return await FastingTimer.delete(store: store, id: id)
        case .moment: return await MarkedMoments.delete(store: store, ts: entry.start)
        case .night, .nap, .workout, .ecg, .bedtime, .planned, .plan: return false
        }
    }

    /// Ticks a plan off or opens it again. True when written.
    func tick(_ entry: DayPage.Entry, repo: Repository) async -> Bool {
        guard let plan = read?.plans[entry.id], let store = await repo.storeHandle(),
              (try? await DayPlan.setDone(!plan.done, planId: plan.planId, day: plan.day, store: store, now: Int(Date().timeIntervalSince1970))) != nil
        else { return false }
        await DayPlanReminder.refresh(store: store)
        return true
    }

    static func canMove(_ entry: DayPage.Entry, in read: Read) -> Bool {
        [.meal, .drinks, .caffeine, .weight].contains(entry.kind) && canDelete(entry, in: read)
    }

    /// Moves the entry to another time of the past; several rows of one entry keep their distances. True when written.
    func move(_ entry: DayPage.Entry, to date: Date, repo: Repository, profile: ProfileStore) async -> Bool {
        guard let read, let store = await repo.storeHandle(), date <= Date() else { return false }
        let shift = date.timeIntervalSince1970 - Double(entry.start)
        guard abs(shift) >= 30 else { return true }
        // Nothing of a group may land in the future.
        func moved(_ old: Date) -> Date { min(Date(), old.addingTimeInterval(shift)) }
        switch entry.kind {
        case .meal:
            let old = entry.refs.compactMap { read.foods[$0] }
            let new = old.map { FoodLog.edited($0, at: moved(Date(timeIntervalSince1970: TimeInterval($0.loggedAt)))) }
            guard !new.isEmpty, await FoodLog.save(store: store, new) else { return false }
            for (a, b) in zip(old, new) { FoodHealthSync.replaced(old: a, new: b, store: store) }
        case .drinks:
            for drink in entry.refs.compactMap({ read.drinks[$0] }) {
                let at = moved(drink.entry.loggedAt)
                // The new one first: a write that fails leaves the drink where it was.
                guard await repo.storeHydration(amountMl: drink.entry.amountMl, day: HydrationRead.day(of: at), at: at) else { return false }
                await repo.deleteHydrationEntry(id: drink.entry.id, day: drink.day)
            }
        case .caffeine:
            for id in entry.refs.compactMap(UUID.init(uuidString:)) {
                guard let old = CaffeineLogStore.shared.intakes.first(where: { $0.id == id }) else { return false }
                CaffeineLogStore.shared.remove(id)
                CaffeineLogStore.shared.log(at: moved(old.at), mg: old.mg)
            }
        case .weight:
            guard let old = entry.refs.first.flatMap({ read.weights[$0] }),
                  await repo.updateWeight(id: old.id, kg: old.value, at: date, note: old.note, waterMark: old.waterMark) else { return false }
            await repo.reconcileProfileWeight(profile)
        default: return false
        }
        return true
    }
}
#endif
