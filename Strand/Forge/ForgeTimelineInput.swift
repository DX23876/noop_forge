import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// What both hosts put into the timeline the same way (2026-12-27): which walks share an entry, the day lines, the
/// meals, the day's close and the words beside a session. The iPhone's Today page calls these over its repository,
/// Android's through `coach.timeline`.
///
/// Analysis migration required: no. Presentation of stored values.
extension ForgeTimeline {

    /// How far back the timeline reaches: today and yesterday (`TimelineFeed.isShown`).
    static let shownDays = 2

    /// A walk the wearer did not start: detected by the strap or the app, or imported. Those of a day share
    /// one entry; a walk started here, logged by hand or from a file stays an entry of its own.
    static func bundlesAsWalk(sport: String, source: String) -> Bool {
        guard sport.localizedCaseInsensitiveContains("walk") else { return false }
        switch WorkoutSource.classify(source) {
        case .whoop, .apple, .detected, .confirmed, .oura: return true
        case .manual, .lifting, .activityFile, .hevy: return false
        }
    }

    /// Where a figure that only knows its day sits: the start of that logical day, below what has a time.
    static func untimedMoment(ofDay day: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: day).flatMap { Calendar.current.date(byAdding: .hour, value: 4, to: $0) }
    }

    /// The logical days (04:00 roll) the day lines are read for, newest first: at 01:00 the newest is the evening before.
    static func dayLogKeys(now: Date) -> [String] {
        LogicalDay.keys(endingAt: now, count: shownDays, rolloverHour: LogicalDay.rolloverHour).reversed().map { $0 }
    }

    /// Per day, one line each for drinks, food (on days without logged meals) and the journal, so a day of small
    /// entries stays one row. `drinks` holds a day's total in ml and when the last one was logged, nil where the
    /// source only knows the day.
    static func dayLogs(days: [String], drinks: [String: (ml: Double, last: Date?)], foodKcal: [String: Double],
                        mealDays: Set<String>, journal: [String: Int]) -> [DayLog] {
        var logs: [DayLog] = []
        for day in days {
            let untimed = untimedMoment(ofDay: day)
            if let drunk = drinks[day], drunk.ml > 0 {
                if let last = drunk.last {
                    logs.append(.init(kind: .drink, date: last, value: drunk.ml))
                } else if let untimed {
                    logs.append(.init(kind: .drink, date: untimed, value: drunk.ml, timed: false))
                }
            }
            // A day with logged meals shows the meals instead of one food line.
            if let kcal = foodKcal[day], kcal > 0, !mealDays.contains(day), let untimed {
                logs.append(.init(kind: .food, date: untimed, value: kcal, timed: false))
            }
            if let count = journal[day], count > 0, let untimed {
                logs.append(.init(kind: .journal, date: untimed, value: Double(count), timed: false))
            }
        }
        return logs
    }

    /// The food log's meals, each at the time it was eaten. `title` is the meal's name as the host shows it.
    static func meals(_ entries: [FoodLogEntry], title: (FoodLog.MealKind) -> String) -> [Meal] {
        Dictionary(grouping: entries, by: \.day).values.flatMap { dayEntries in
            FoodLog.meals(dayEntries).map { meal in
                let picture = meal.entries.lazy.compactMap(\.photoId).first.map { "photo:\($0)" }
                    ?? FoodGroupMotif.forMeal(meal.entries).map { "motif:\($0.rawValue)" }
                let foods = meal.entries.map { $0.name.components(separatedBy: ", ").first ?? $0.name }.joined(separator: ", ")
                return Meal(id: meal.id, date: meal.start, title: title(meal.kind), foods: foods,
                            kcal: meal.totals[.energyKcal] ?? 0, picture: picture)
            }
        }
    }

    /// The evening report, once the evening has begun (`ForgeCoachNotes.eveningStart`) and that moment is outside the
    /// quiet hours; `bedtime` only while sleep debt grows.
    static func dayEnd(now: Date, bedtime: Date?, sleepDebtGrows: Bool, sessions: Int,
                       tomorrow: (sport: String, minutes: Int?)?) -> DayEnd? {
        let start = ForgeCoachNotes.eveningStart(now: now, bedtime: bedtime)
        guard now >= start, !ForgeCoachNotes.isQuiet(start) else { return nil }
        let line = tomorrow.map { p in
            p.minutes.map { String(localized: "Tomorrow: \(WorkoutSource.localizedDisplaySport(p.sport)), \($0) min.") }
                ?? String(localized: "Tomorrow: \(WorkoutSource.localizedDisplaySport(p.sport)).")
        }
        return DayEnd(date: start, sessions: sessions, tomorrow: line, bedtime: sleepDebtGrows ? bedtime : nil)
    }

    /// A session's Effort against the usual one of its sport (`ForgeTodayReads.usualEffort`); close to usual says so
    /// instead of a small number.
    static func versusUsual(strain: Double, usual: Double, scale: EffortScale) -> String {
        let delta = UnitFormatter.effortValue(strain, scale: scale) - UnitFormatter.effortValue(usual, scale: scale)
        guard abs(delta) >= (scale == .whoop ? 0.6 : 3) else { return String(localized: "as usual") }
        let amount = scale == .whoop
            ? String(format: "%.1f", locale: AppLanguage.activeLocale, abs(delta)) : String(Int(abs(delta).rounded()))
        return delta > 0 ? String(localized: "\(amount) above usual") : String(localized: "\(amount) below usual")
    }

    /// The first sentences of an answer on one line: the rest is in the chat.
    static func firstSentences(_ text: String, _ count: Int) -> String {
        ForgeNoteFigures.sentences(text.split(whereSeparator: \.isNewline).joined(separator: " "))
            .prefix(count).joined(separator: " ")
    }
}

extension ForgeTimeline.CoachNote.Origin {
    /// The kinds the coach writes on its own, each with its own switch; nil for the ones without.
    var noteKind: ForgeCoachNotes.Kind? {
        switch self {
        case .brief: return .morning
        case .afterWorkout: return .afterWorkout
        case .evening: return .evening
        case .checkIn, .nudge, .weeklyReview: return nil
        }
    }
}

/// What the reader did with single entries: hidden ones and the thumbs under the coach's notes, each as lines of one
/// stored string, so both phones follow one rule.
enum ForgeTimelineChoices {
    static let hiddenKey = "forge.timeline.hidden"
    static let ratingsKey = "forge.coach.ratings"

    static func hidden(_ raw: String) -> Set<String> { Set(raw.split(separator: "\n").map(String.init)) }

    static func hiding(_ id: String, in raw: String) -> String {
        (raw.split(separator: "\n").map(String.init) + [id]).suffix(200).joined(separator: "\n")
    }

    static func rating(_ id: String, in raw: String) -> Int {
        raw.split(separator: "\n").first { $0.hasPrefix(id + ":") }
            .flatMap { $0.split(separator: ":").last.flatMap { Int($0) } } ?? 0
    }

    /// The ratings after a tap on `value` (1 or -1); the same tap again takes it back. `asksLessOften`: a second
    /// thumbs down for a kind asks, once, whether to hear it less often. Nothing changes by itself.
    static func rated(_ id: String, origin: ForgeTimeline.CoachNote.Origin, _ value: Int, in raw: String,
                      lessOften: Set<String>) -> (raw: String, asksLessOften: Bool) {
        var lines = raw.split(separator: "\n").map(String.init).filter { !$0.hasPrefix(id + ":") }
        if rating(id, in: raw) != value { lines.append("\(id):\(origin.rawValue):\(value)") }
        let downs = lines.filter { $0.hasSuffix(":\(origin.rawValue):-1") }.count
        let asks = value < 0 && downs >= 2 && origin.noteKind.map { !lessOften.contains($0.rawValue) } ?? false
        return (lines.suffix(300).joined(separator: "\n"), asks)
    }
}
