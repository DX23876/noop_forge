import Foundation
import StrandCore
import WhoopStore

/// The sober counter on Android: every `sober.*` operation over the shared `SoberCounter`, `SoberLookBack`,
/// `SoberText` and `SoberSafety`. An operation that was refused answers `{"error": "<SoberCounter.Refusal>"}`.
/// Args every operation takes: `now` (unix seconds), `timeZone` (IANA id), `firstWeekday` (1 Sunday to 7 Saturday).
enum CoreSober {
    struct NoticeWire: Encodable {
        var id: String
        var title: String
        var body: [String]
        var sources: [SoberSafety.Source]
        init(_ n: SoberSafety.Notice) {
            id = n.id
            title = CorePhrase.text(n.title)
            body = n.body.map(CorePhrase.text)
            sources = n.sources
        }
    }
    struct KindWire: Encodable {
        var id: String
        var text: String
        var needsName: Bool
        var allowsLess: Bool
        var notice: NoticeWire?
    }
    struct Choices: Encodable {
        var kinds: [KindWire]
        var triggers: [CorePhrase.Wire]
        var helped: [CorePhrase.Wire]
        /// The five strengths of an urge, 1 first.
        var strengths: [String]
    }
    struct MilestoneWire: Encodable { var milestone: SoberCounter.Milestone; var text: String }
    struct FactWire: Encodable { var id: String; var text: String; var sourceName: String; var sourceUrl: String }
    struct Counter: Encodable {
        var status: SoberCounter.Status
        var name: String
        var title: String
        var milestones: [MilestoneWire]
        var next: MilestoneWire?
        /// The part of the way the page draws.
        var path: [MilestoneWire]
        /// "12 days", in hours on the first day.
        var countedText: String
        /// "3 of 7 this week" and what is left, for "less instead of none".
        var weekText: String?
        var weekLeftText: String?
        /// The time not spent on it, "12 h 30"; nil when the wearer entered none.
        var savedTimeText: String?
        var longestText: String
        var totalText: String
        /// What the wearer entered, for the page that changes it.
        var habit: SoberHabit
    }
    struct EntryWire: Encodable {
        var entry: SoberEntry
        var triggerText: String?
        var helpedText: String?
        var strengthText: String?
    }
    struct StretchWire: Encodable { var stretch: SoberStretch; var text: String }
    struct RepeatWire: Encodable { var name: String; var text: String; var count: Int }
    struct PatternsWire: Encodable {
        var patterns: SoberLookBack.Patterns
        var triggers: [RepeatWire]
        var helped: [RepeatWire]
        /// "3 more entries until something can repeat."; nil once there are enough.
        var missingText: String?
    }
    struct ComparisonWire: Encodable { var comparison: SoberLookBack.Comparison; var text: String }
    struct Detail: Encodable {
        var counter: Counter
        /// Newest first.
        var stretches: [StretchWire]
        var entries: [EntryWire]
        var patterns: PatternsWire
        var nights: [ComparisonWire]
        var nightsNote: String
        var facts: [FactWire]
    }
    struct Done: Encodable {
        var ok = true
        var counter: Counter?
        /// The line after a relapse, and the notice where the habit has one: it is due again when the relapse was more than
        /// one evening.
        var text: String?
        var notice: NoticeWire?
    }
    struct OutsideWire: Encodable { var title: String; var body: String }
    /// The card on Today; `title` is absent without the lock (the page's name stands there).
    struct TileWire: Encodable {
        struct Row: Encodable { var id: String; var name: String?; var figure: String }
        var title: String?
        var rows: [Row]
        var note: String?
    }

    /// The operations on one counter, which need its `id`.
    private static let idOps: Set<String> = [
        "sober.detail", "sober.relapse", "sober.undoRelapse", "sober.pause", "sober.resume", "sober.end", "sober.setSince",
        "sober.edit", "sober.urge", "sober.use", "sober.removeEntry", "sober.delete", "sober.outside",
    ]

    static func counter(_ record: SoberRecord, _ clock: CoreClock) -> Counter {
        let status = SoberCounter.status(record, now: clock.now, timeZone: clock.timeZone, firstWeekday: clock.firstWeekday)
        func wire(_ m: SoberCounter.Milestone) -> MilestoneWire {
            MilestoneWire(milestone: m, text: CorePhrase.text(SoberText.milestone(m)))
        }
        return Counter(status: status, name: CorePhrase.text(SoberText.name(status.kind, customName: status.customName)),
                       title: CorePhrase.text(SoberText.title(status.kind, goal: status.goal, customName: status.customName)),
                       milestones: status.milestones.map(wire), next: status.next.map(wire), path: SoberCounter.path(status.milestones).map(wire),
                       countedText: CorePhrase.text(SoberText.counted(status)), weekText: status.less.map { CorePhrase.text(SoberText.week($0)) },
                       weekLeftText: status.less.flatMap(SoberText.weekLeft).map(CorePhrase.text),
                       savedTimeText: status.saved?.minutes.map { FastingTimer.durationText(seconds: Int($0 * 60)) },
                       longestText: CorePhrase.text(SoberText.length(days: status.longestDays)), totalText: CorePhrase.text(SoberText.length(days: status.totalDays)),
                       habit: record.habit)
    }

    static func detail(_ record: SoberRecord, _ clock: CoreClock, reader: StoreReader) async -> Detail {
        let counter = counter(record, clock)
        let patterns = SoberLookBack.patterns(record.entries)
        func repeats(_ list: [SoberLookBack.Repeat], _ words: (String) -> CatalogPhrase) -> [RepeatWire] {
            list.map { RepeatWire(name: $0.name, text: CorePhrase.text(words($0.name)), count: $0.count) }
        }
        let nights = await SoberLookBack.read(record, reader: reader, now: clock.now, timeZone: clock.timeZone)
        return Detail(
            counter: counter, stretches: record.stretches.reversed().map {
                StretchWire(stretch: $0, text: CorePhrase.text(SoberText.length(days: SoberCounter.days(from: $0.startTs, to: $0.endTs ?? clock.now, timeZone: clock.timeZone))))
            },
            entries: record.entries.reversed().map {
                EntryWire(entry: $0, triggerText: $0.trigger.map { CorePhrase.text(SoberText.trigger($0)) },
                          helpedText: $0.helped.map { CorePhrase.text(SoberText.helped($0)) },
                          strengthText: $0.strength.map { CorePhrase.text(SoberText.strength($0)) })
            },
            patterns: PatternsWire(patterns: patterns, triggers: repeats(patterns.triggers, SoberText.trigger),
                                   helped: repeats(patterns.helped, SoberText.helped),
                                   missingText: patterns.missing > 0 ? CorePhrase.text(SoberText.patternsMissing(patterns.missing)) : nil),
            nights: nights.map { ComparisonWire(comparison: $0, text: CorePhrase.text(SoberText.comparison($0))) },
            nightsNote: CorePhrase.text(SoberText.comparisonNote),
            facts: SoberSafety.facts(for: counter.status).map {
                FactWire(id: $0.id, text: CorePhrase.text($0.text), sourceName: $0.source.name, sourceUrl: $0.source.url)
            })
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let clock = CoreClock(args)
        func string(_ key: String) -> String? { args[key] as? String }
        func int(_ key: String) -> Int? { (args[key] as? NSNumber)?.intValue }
        func double(_ key: String) -> Double? { (args[key] as? NSNumber)?.doubleValue }
        func bool(_ key: String) -> Bool { (args[key] as? NSNumber)?.boolValue ?? false }
        /// A key that is absent keeps what is stored; one that is null clears it.
        func edited(_ key: String, _ stored: Double?) -> Double? { args[key] == nil ? stored : double(key) }
        let argsError = #"{"error":"args"}"#

        do {
            switch op {
            case "sober.choices":
                return CoreRead.json(Choices(
                    kinds: SoberKind.allCases.map {
                        KindWire(id: $0.rawValue, text: CorePhrase.text(SoberText.name($0)), needsName: $0 == .custom,
                                 allowsLess: $0.allowsLess, notice: SoberSafety.notice(beforeStarting: $0).map(NoticeWire.init))
                    },
                    triggers: SoberTrigger.allCases.map { .init(id: $0.rawValue, SoberText.trigger($0.rawValue)) },
                    helped: SoberHelp.allCases.map { .init(id: $0.rawValue, SoberText.helped($0.rawValue)) },
                    strengths: (1...5).map { CorePhrase.text(SoberText.strength($0)) }))
            case "sober.state":
                return CoreRead.json(try await SoberCounter.records(store: store).map { counter($0, clock) })
            case "sober.tile":
                let all = try await SoberCounter.records(store: store).map {
                    SoberCounter.status($0, now: clock.now, timeZone: clock.timeZone, firstWeekday: clock.firstWeekday)
                }
                // Without the flag the lock counts as on, as in `sober.outside`.
                let tile = SoberText.tile(all, privacyLock: (args["privacyLock"] as? NSNumber)?.boolValue ?? true)
                return CoreRead.json(TileWire(
                    title: tile.title.map(CorePhrase.text),
                    rows: tile.rows.map { .init(id: $0.id, name: $0.name.map(CorePhrase.text), figure: CorePhrase.text($0.figure)) },
                    note: tile.note.map(CorePhrase.text)))
            case "sober.start":
                guard let kind = string("kind").flatMap(SoberKind.init(rawValue:)) else { return argsError }
                let start = SoberCounter.Start(
                    kind: kind, customName: string("customName"), goal: string("goal").flatMap(SoberGoal.init(rawValue:)) ?? .none,
                    since: int("since"), moneyPerWeek: double("moneyPerWeek"), currency: string("currency"),
                    minutesPerWeek: double("minutesPerWeek"), usualPerWeek: double("usualPerWeek"),
                    limitPerWeek: double("limitPerWeek"), noticeConfirmed: bool("noticeConfirmed"))
                return try await answer(SoberCounter.start(start, existing: try await store.soberHabits(), now: clock.now),
                                        clock, store: store)
            default: break
            }

            guard idOps.contains(op) else { return #"{"error":"unknownOp"}"# }
            guard let id = string("id") else { return argsError }
            guard let record = try await SoberCounter.record(store: store, id: id) else { return refused(.notFound) }
            let at = int("at") ?? clock.now
            switch op {
            case "sober.detail":
                return CoreRead.json(await detail(record, clock, reader: reader))
            case "sober.relapse":
                return try await answer(SoberCounter.relapse(record, at: at, now: clock.now, tzOffsetSeconds: clock.offset(at: at),
                                                             trigger: string("trigger"), note: string("note")),
                                        clock, store: store) { done, status in
                    done.text = CorePhrase.text(SoberText.afterRelapse(status))
                    done.notice = SoberSafety.notice(beforeStarting: status.kind).map(NoticeWire.init)
                }
            case "sober.undoRelapse":
                return try await answer(SoberCounter.undoRelapse(record).map { .success($0) } ?? .failure(.state), clock, store: store)
            case "sober.pause":
                return try await answer(SoberCounter.pause(record, now: clock.now), clock, store: store)
            case "sober.resume":
                return try await answer(SoberCounter.resume(record, existing: try await store.soberHabits(), stayedWithout: bool("stayedWithout"),
                                                            noticeConfirmed: bool("noticeConfirmed"), now: clock.now),
                                        clock, store: store)
            case "sober.end":
                return try await answer(SoberCounter.end(record, now: clock.now), clock, store: store)
            case "sober.setSince":
                guard let since = int("since") else { return argsError }
                return try await answer(SoberCounter.setSince(record, since: since, now: clock.now), clock, store: store)
            case "sober.edit":
                let h = record.habit
                return try await answer(SoberCounter.edit(
                    record, customName: args["customName"] == nil ? h.customName : string("customName"),
                    moneyPerWeek: edited("moneyPerWeek", h.moneyPerWeek),
                    currency: args["currency"] == nil ? h.currency : string("currency"),
                    minutesPerWeek: edited("minutesPerWeek", h.minutesPerWeek),
                    usualPerWeek: edited("usualPerWeek", h.usualPerWeek),
                    limitPerWeek: edited("limitPerWeek", h.limitPerWeek)), clock, store: store)
            case "sober.urge":
                guard let strength = int("strength") else { return argsError }
                return try await answer(SoberCounter.urge(record, id: string("entryId"), at: at, now: clock.now,
                                                          tzOffsetSeconds: clock.offset(at: at), strength: strength,
                                                          trigger: string("trigger"), helped: string("helped"),
                                                          note: string("note")), clock, store: store)
            case "sober.use":
                return try await answer(SoberCounter.use(record, at: at, now: clock.now, tzOffsetSeconds: clock.offset(at: at),
                                                         amount: double("amount") ?? 1, note: string("note")), clock, store: store)
            case "sober.removeEntry":
                guard let entry = string("entryId") else { return argsError }
                return try await answer(SoberCounter.removeEntry(record, id: entry), clock, store: store)
            case "sober.delete":
                return CoreRead.json(["ok": try await store.deleteSoberHabit(id: id)])
            case "sober.outside":
                let status = SoberCounter.status(record, now: clock.now, timeZone: clock.timeZone, firstWeekday: clock.firstWeekday)
                let reached = string("milestone").flatMap { m in status.milestones.first { $0.id == m } }
                // Without the flag the lock counts as on: a caller that forgot it must not show the habit.
                let words = SoberText.outside(status, reached: reached, privacyLock: (args["privacyLock"] as? NSNumber)?.boolValue ?? true)
                return CoreRead.json(OutsideWire(title: CorePhrase.text(words.title), body: CorePhrase.text(words.body)))
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch {
            return #"{"error":"write"}"#
        }
    }

    private static func refused(_ r: SoberCounter.Refusal) -> String {
        CoreRead.json(["error": r.rawValue, "text": CorePhrase.text(SoberText.refusal(r))])
    }

    /// Writes a change and answers with the counter as it stands after it; a refusal is the error's name.
    private static func answer(_ result: Result<SoberCounter.Change, SoberCounter.Refusal>, _ clock: CoreClock, store: WhoopStore,
                               _ more: (inout Done, SoberCounter.Status) -> Void = { _, _ in }) async throws -> String {
        switch result {
        case .failure(let refusal): return refused(refusal)
        case .success(let change):
            try await SoberCounter.write(change, store: store)
            guard let record = try await SoberCounter.record(store: store, id: change.habit.id) else { return #"{"error":"write"}"# }
            var done = Done(counter: counter(record, clock))
            if let status = done.counter?.status { more(&done, status) }
            return CoreRead.json(done)
        }
    }
}
