import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// Today's timeline for Android (`coach.timeline`): the same list the iPhone draws, from `ForgeTimeline.build` and
/// `ForgeTimeline.blocks`. The host hands in the rows its Today already read (sessions, nights, naps, weigh-ins, ECG,
/// ended fasts, marked moments) and what only it knows (tonight's bedtime, whether the coach is on); the core reads the meals, the day
/// lines and the coach's own messages, pairs a note with its session or night, and words what stands beside them.
/// Kotlin draws the blocks and opens what an entry's id names.
enum CoreTimeline {
    struct FollowUp: Encodable { var question: String, answer: String }
    struct Entry: Encodable {
        var id: String, date: Double, kind: String, title: String, detail: String, value: Double?, sourceId: String?
        /// False for a daily figure: the row shows no time.
        var timed: Bool
        // A coach note.
        var origin: String?, noteKind: String?, replies: [String], followUps: [FollowUp], workoutId: String?, wake: Double?
        /// The day's figures moved after the note was written (`ForgeNoteBasis`).
        var outdated: Bool, memory: Bool, rating: Int
        /// What the coach read, as the "Why" sheet lists it: the tools it called and the local context it used.
        var read: [String]
        var walkIds: [String]
        // The day's close.
        var sessions: Int?, bedtime: Double?
    }
    struct Block: Encodable { var id: String, rows: Bool, entries: [Entry] }
    struct Day: Encodable { var id: String, date: Double, blocks: [Block] }
    struct Out: Encodable {
        var today: String
        var days: [Day]
        /// Answers to "Explain this" written today, by entry.
        var explanations: [String: String]
        /// Whether the strap sent any heart rate today, for the words of an empty day.
        var hasHeartRate: Bool
        /// A session's Effort beside the usual one of its sport, by session.
        var usual: [String: String]
        /// Whether the coach can be reached, for "Explain this".
        var coachReady: Bool
        /// What this morning's Charge means for the day, and whether it is a low one; absent without a Charge of today.
        var morningLine: String?, lowCharge: Bool
    }

    /// What a coach message drew on, as words: "get_metric_history" reads "metric history".
    static func read(_ m: ChatMessage) -> [String] {
        var seen = Set<String>()
        let tools = m.toolsUsed.map {
            $0.replacingOccurrences(of: "get_", with: "").replacingOccurrences(of: "_", with: " ")
        }
        return (tools + m.localContextUsed.map(\.rawValue)).filter { seen.insert($0).inserted }
    }

    @MainActor
    static func run(_ args: [String: Any], reader: StoreReader, coach: AICoachEngine, now: Date = Date(),
                    defaults: UserDefaults = .standard) async -> Out {
        func number(_ any: Any?) -> Double? { (any as? NSNumber)?.doubleValue }
        func date(_ any: Any?) -> Date? { number(any).map { Date(timeIntervalSince1970: $0) } }
        func rows(_ key: String) -> [[String: Any]] { args[key] as? [[String: Any]] ?? [] }
        let today = LogicalDay.key(now)
        let dayKey: (Date) -> String = { LogicalDay.key($0) }
        var input = ForgeTimeline.Input()

        let scale = EffortScale(rawValue: args["effortScale"] as? String ?? "") ?? .hundred
        // The host's sessions of the last four months (`ForgeTodayReads.workoutDays`): the older ones only say what a
        // sport's usual Effort is.
        var usual: [String: String] = [:]
        var strains: [String: [Double]] = [:]
        var shownEfforts: [(id: String, sport: String, strain: Double)] = []
        var sessions = 0
        let oldest = now.addingTimeInterval(-Double(ForgeTimeline.shownDays + 1) * 86_400)
        for w in rows("workouts") {
            guard let start = date(w["start"]), let end = date(w["end"]), let sport = w["sport"] as? String else { continue }
            // No older than the iPhone's read, or the median would stand on other sessions.
            guard end >= now.addingTimeInterval(-Double(ForgeTodayReads.workoutDays) * 86_400) else { continue }
            let strain = number(w["effort"])
            if let strain { strains[sport, default: []].append(strain) }
            guard end >= oldest else { continue }
            let id = "\(Int(start.timeIntervalSince1970))|\(sport)"
            input.workouts.append(.init(id: id, start: start, end: end, sport: sport, effort: strain, distanceM: nil, energyKcal: nil,
                                        bundles: ForgeTimeline.bundlesAsWalk(sport: sport, source: w["source"] as? String ?? "")))
            if end <= now, dayKey(end) == today { sessions += 1 }
            if let strain { shownEfforts.append((id, sport, strain)) }
        }
        let medians = ForgeTodayReads.usualEffort(bySport: strains)
        for (id, sport, strain) in shownEfforts {
            usual[id] = medians[sport].map { ForgeTimeline.versusUsual(strain: strain, usual: $0, scale: scale) }
        }
        var lastNight: (end: Date, asleep: Double?)?
        for n in rows("nights") {
            guard let start = date(n["start"]), let end = date(n["end"]) else { continue }
            let asleep = number(n["asleep"])
            input.sleeps.append(.init(start: start, end: end, minutesAsleep: asleep, rest: nil))
            if dayKey(end.addingTimeInterval(4 * 3600)) == today, end > lastNight?.end ?? .distantPast { lastNight = (end, asleep) }
        }
        input.naps = rows("naps").compactMap { n in
            guard let start = date(n["start"]), let end = date(n["end"]) else { return nil }
            return .init(start: start, end: end, minutesAsleep: number(n["asleep"]) ?? 0)
        }
        for w in rows("weights") {
            guard let kg = number(w["kg"]), let day = w["day"] as? String else { continue }
            if let at = date(w["at"]) {
                input.weights.append(.init(date: at, kg: kg))
            } else if let at = ForgeTimeline.untimedMoment(ofDay: day) {
                input.weights.append(.init(date: at, kg: kg, timed: false))
            }
        }
        input.ecgs = rows("ecgs").compactMap { e in
            guard let id = e["id"] as? String, let end = date(e["end"]) else { return nil }
            return .init(id: id, date: end, averageHr: number(e["hr"]).map { Int($0) })
        }
        input.fasts = rows("fasts").compactMap { f in
            guard let id = f["id"] as? String, let start = date(f["start"]), let end = date(f["end"]) else { return nil }
            return .init(id: id, start: start, end: end, durationText: f["text"] as? String ?? "")
        }

        input.moments = rows("moments").compactMap { m in
            number(m["ts"]).map { .init(ts: Int($0), note: m["note"] as? String, pulse: number(m["pulse"]).map { Int($0) }) }
        }

        let days = ForgeTimeline.dayLogKeys(now: now)
        if let from = days.last, let to = days.first {
            // In the app language, as Nutrition names them (`FoodLog.day`), whichever language they were logged in.
            let entries = await FoodLog.named((try? await reader.store.foodLogEntries(from: from, to: StoreReader.localDayKey(now))) ?? [])
            input.meals = ForgeTimeline.meals(entries, title: { $0.rawValue })
            var drinks: [String: (ml: Double, last: Date?)] = [:]
            for key in ["hydration", "hydrationImported"] {
                for point in (try? await reader.store.metricSeries(deviceId: "hydration", key: key, from: from, to: to)) ?? [] {
                    drinks[point.day] = (ml: (drinks[point.day]?.ml ?? 0) + point.value, last: nil)
                }
            }
            let food = await NutritionReads.nutritionByDay(store: reader.store, from: from, to: to).compactMapValues(\.calories)
            // The host keeps the single drinks; the day's line stands at the last one, as on Apple.
            let times = args["drinkTimes"] as? [String: Any] ?? [:]
            for day in Array(drinks.keys) { drinks[day]?.last = number(times[day]).map { Date(timeIntervalSince1970: $0) } }
            let journal = await JournalAnswers.givenByDay(reader: reader, from: from, to: to)
            input.dayLogs = ForgeTimeline.dayLogs(days: days, drinks: drinks, foodKcal: food,
                                                  mealDays: Set(entries.map(\.day)), journal: journal)
        }

        // What a note written now stands over, and what earlier notes of today are compared against.
        let charge = number(args["charge"])
        let basis = ForgeNoteBasis.make(day: today, charge: charge, asleepMinutes: lastNight?.asleep)
        ForgeNoteBasis.current = basis
        var notes = AICoachEngine.TimelineNotes()
        if args["coachOn"] as? Bool == true {
            notes = coach.timelineNotes(days: ForgeTimeline.shownDays + 1, now: now, leavingOut: args["adviceId"] as? String)
            input.coach = notes.notes
        }

        let tomorrowKey = Calendar.current.date(byAdding: .day, value: 1, to: now).map(StoreReader.localDayKey)
        let planned = CoachPlanStore.shared.proposals.first { $0.day == tomorrowKey && $0.status.isCommitment }
        input.dayEnd = ForgeTimeline.dayEnd(now: now, bedtime: date(args["bedtime"]),
                                            sleepDebtGrows: args["sleepDebtGrows"] as? Bool ?? false, sessions: sessions,
                                            tomorrow: planned.map { ($0.sport, $0.durationMin) })

        let hidden = ForgeTimelineChoices.hidden(defaults.string(forKey: ForgeTimelineChoices.hiddenKey) ?? "")
        let ratings = defaults.string(forKey: ForgeTimelineChoices.ratingsKey) ?? ""
        let built = ForgeTimeline.build(input, now: now, days: ForgeTimeline.shownDays, dayKey: dayKey)
        let recent = LogicalDay.keys(endingAt: now, count: 2)
        let shown = built.filter { TimelineFeed.isShown(day: $0.id, today: recent[1], yesterday: recent[0]) }
        let wire = shown.map { day in
            Day(id: day.id, date: day.date.timeIntervalSince1970,
                blocks: ForgeTimeline.blocks(day.entries.filter { !hidden.contains($0.id) }).map { block in
                    func entry(_ e: ForgeTimeline.Entry) -> Entry { Self.entry(e, notes: notes, basis: basis, ratings: ratings) }
                    switch block {
                    case .card(let e): return Block(id: block.id, rows: false, entries: [entry(e)])
                    case .rows(let list): return Block(id: block.id, rows: true, entries: list.map(entry))
                    }
                })
        }
        let own = number(args["ownCharge"])
        let start = Int(Calendar.current.startOfDay(for: now).timeIntervalSince1970)
        return Out(today: today, days: wire, explanations: notes.explanations,
                   hasHeartRate: (await reader.unionLatestHRSampleTs() ?? 0) >= start, usual: usual,
                   coachReady: args["coachOn"] as? Bool == true && coach.isConfigured,
                   morningLine: own.flatMap { MomentumBuilder.recoveryActionLine($0) },
                   lowCharge: own.map { [ChargeBand.depleted, .low].contains(ChargeBand.of(score: $0)) } ?? false)
    }

    private static func entry(_ e: ForgeTimeline.Entry, notes: AICoachEngine.TimelineNotes, basis: String,
                              ratings: String) -> Entry {
        var origin: ForgeTimeline.CoachNote.Origin?
        let kind: String
        switch e.kind {
        case .coach(let o): origin = o; kind = "coach"
        case .workout: kind = "workout"
        case .wake: kind = "wake"
        case .nap: kind = "nap"
        case .weight: kind = "weight"
        case .dayLog(let log): kind = log.rawValue
        case .meal: kind = "meal"
        case .ecg: kind = "ecg"
        case .fast: kind = "fast"
        case .moment: kind = "moment"
        case .notice: kind = "notice"
        case .dayEnd: kind = "dayEnd"
        case .walks: kind = "walks"
        }
        let message = origin == nil ? nil : e.sourceId.flatMap { notes.messages[$0] }
        return Entry(id: e.id, date: e.date.timeIntervalSince1970, kind: kind, title: e.title, detail: e.detail, value: e.value,
                     sourceId: e.sourceId, timed: e.timed, origin: origin?.rawValue, noteKind: origin?.noteKind?.rawValue,
                     replies: e.replies,
                     followUps: e.followUps.suffix(2).map {
                         FollowUp(question: $0.question, answer: ForgeTimeline.firstSentences($0.answer, 2))
                     },
                     workoutId: e.workoutId, wake: e.wake?.timeIntervalSince1970,
                     outdated: ForgeNoteBasis.isOutdated(stored: e.basis, current: basis), memory: message?.usedMemory ?? false,
                     rating: origin == nil ? 0 : e.sourceId.map { ForgeTimelineChoices.rating($0, in: ratings) } ?? 0,
                     read: message.map(read) ?? [], walkIds: e.walkIds, sessions: e.dayEnd?.sessions,
                     bedtime: e.dayEnd?.bedtime?.timeIntervalSince1970)
    }

    /// What the wearer does with one entry or note (`coach.timeline.hide`, `coach.note.*`, `coach.explain`,
    /// `coach.notes.run`). Nil for an operation that is not one of these.
    @MainActor
    static func act(_ op: String, args: [String: Any], coach: AICoachEngine, now: Date = Date(),
                    defaults: UserDefaults = .standard) async -> String? {
        let id = args["id"] as? String ?? ""
        let kind = (args["kind"] as? String).flatMap(ForgeCoachNotes.Kind.init(rawValue:))
        switch op {
        case "coach.timeline.hide":
            guard !id.isEmpty else { return #"{"error":"id"}"# }
            defaults.set(ForgeTimelineChoices.hiding(id, in: defaults.string(forKey: ForgeTimelineChoices.hiddenKey) ?? ""),
                         forKey: ForgeTimelineChoices.hiddenKey)
            return #"{"ok":true}"#
        case "coach.note.rate":
            guard !id.isEmpty, let origin = (args["origin"] as? String).flatMap(ForgeTimeline.CoachNote.Origin.init(rawValue:))
            else { return #"{"error":"id"}"# }
            let rated = ForgeTimelineChoices.rated(id, origin: origin, (args["value"] as? NSNumber)?.intValue ?? 0,
                                                   in: defaults.string(forKey: ForgeTimelineChoices.ratingsKey) ?? "",
                                                   lessOften: ForgeNotices.list(ForgeNotices.lessOftenKey, defaults))
            defaults.set(rated.raw, forKey: ForgeTimelineChoices.ratingsKey)
            return CoreRead.json(["rating": ForgeTimelineChoices.rating(id, in: rated.raw), "ask": rated.asksLessOften ? 1 : 0])
        case "coach.note.lessOften":
            guard let kind else { return #"{"error":"kind"}"# }
            ForgeNotices.add(kind.rawValue, to: ForgeNotices.lessOftenKey, defaults)
            return #"{"ok":true}"#
        case "coach.note.kind":
            // The switch of one kind of note, read or set (`on`).
            guard let kind else { return #"{"error":"kind"}"# }
            if let on = args["on"] as? Bool { defaults.set(on, forKey: kind.enabledKey) }
            return CoreRead.json(["on": ForgeCoachNotes.isEnabled(kind, defaults: defaults)])
        case "coach.note.focus":
            return CoreRead.json(["ok": UUID(uuidString: id).map { coach.focusConversation(containing: $0) } ?? false])
        case "coach.note.answer":
            // Answered under the note; not `able` when the coach cannot answer here, and the chat takes the question.
            guard let note = UUID(uuidString: id), let question = args["question"] as? String else { return #"{"error":"id"}"# }
            guard coach.isConfigured, coach.dataConsent else { return CoreRead.json(["able": false]) }
            return CoreRead.json(["able": true, "ok": await coach.answerInline(to: note, question: question)])
        case "coach.note.rewrite":
            // The morning note again over the figures as they are now, only ever on request.
            CoachBriefStamp.invalidateForNewFigures(now: now, defaults: defaults)
            return CoreRead.json(["ok": await coach.startBriefIfNeeded()])
        case "coach.explain":
            return CoreRead.json(["ok": await coach.explainInline(key: args["key"] as? String ?? "", title: args["title"] as? String ?? "",
                                                                  figures: args["figures"] as? String ?? "", now: now)])
        case "coach.notes.run":
            return CoreRead.json(await runNotes(args, coach: coach, now: now))
        case "coach.notes.speaks":
            // Whether the note after the session starting at `start` tells about it, so its summary stays silent.
            let start = (args["start"] as? NSNumber)?.intValue
            let row = await coach.repo.planMatchingWorkouts(days: 2).first { $0.startTs == start }
            return CoreRead.json(["speaks": row.map {
                coach.noteSpeaks(afterWorkout: $0, firstUseRead: CoachInfoState.isAcknowledged,
                                 mayNotify: args["mayNotify"] as? Bool ?? true, now: now)
            } ?? false])
        default: return nil
        }
    }

    /// The note due right now (`AICoachEngine.writeDueNote`): after a workout, then the evening recap. The morning note
    /// has its own operation (`coach.morning`) and the letters theirs (`coach.dailyLetter`). `announce` is what the
    /// notification says, absent when nothing was written or the night's quiet hours hold.
    struct NotesRun: Encodable { var wrote: Bool, announce: Announce? }
    struct Announce: Encodable { var id: String, title: String, body: String, workoutStart: Int? }

    @MainActor
    static func runNotes(_ args: [String: Any], coach: AICoachEngine, now: Date) async -> NotesRun {
        var about: Int?
        let bedtime = (args["bedtime"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        let wrote = await coach.writeDueNote(
            workouts: await coach.repo.planMatchingWorkouts(days: 2), now: now, includeMorning: false,
            firstUseRead: CoachInfoState.isAcknowledged,
            eveningStart: ForgeCoachNotes.eveningStart(now: now, bedtime: bedtime), announce: { about = $0 })
        guard wrote, let message = coach.latestNote, !ForgeCoachNotes.isQuiet(now) else { return NotesRun(wrote: wrote, announce: nil) }
        let words = AICoachEngine.noteAnnouncement(message, afterWorkoutStart: about)
        return NotesRun(wrote: true, announce: Announce(id: words.id, title: words.title, body: words.body, workoutStart: about))
    }
}
