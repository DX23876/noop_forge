// i18n: data
import Foundation

/// The words of the sober counter, as catalogue phrases (`CatalogPhrase`): plain, without blame, and never saying why
/// something changed. English and German stand in docs/fork/handoff/core-round-b-strings.md until the catalogue has
/// them.
public enum SoberText {

    // MARK: - Names

    public static func name(_ kind: SoberKind, customName: String? = nil) -> CatalogPhrase {
        switch kind {
        case .alcohol: return CatalogPhrase("sober.kind.alcohol", "Alcohol")
        case .nicotine: return CatalogPhrase("sober.kind.nicotine", "Nicotine")
        case .cannabis: return CatalogPhrase("sober.kind.cannabis", "Cannabis")
        case .caffeine: return CatalogPhrase("sober.kind.caffeine", "Caffeine")
        case .sugar: return CatalogPhrase("sober.kind.sugar", "Sugar")
        case .custom:
            return customName.map { CatalogPhrase("sober.kind.custom.named", "%@", [.text($0)]) }
                ?? CatalogPhrase("sober.kind.custom", "Something of your own")
        }
    }

    /// "Without alcohol", "Less caffeine": the title of a counter. A sentence per habit, because the word for
    /// "without" changes the noun in some languages.
    public static func title(_ kind: SoberKind, goal: SoberGoal, customName: String? = nil) -> CatalogPhrase {
        switch (kind, goal) {
        case (.caffeine, .less): return CatalogPhrase("sober.title.caffeine.less", "Less caffeine")
        case (.sugar, .less): return CatalogPhrase("sober.title.sugar.less", "Less sugar")
        case (.alcohol, _): return CatalogPhrase("sober.title.alcohol", "Without alcohol")
        case (.nicotine, _): return CatalogPhrase("sober.title.nicotine", "Without nicotine")
        case (.cannabis, _): return CatalogPhrase("sober.title.cannabis", "Without cannabis")
        case (.caffeine, _): return CatalogPhrase("sober.title.caffeine", "Without caffeine")
        case (.sugar, _): return CatalogPhrase("sober.title.sugar", "Without sugar")
        case (.custom, _):
            return customName.map { CatalogPhrase("sober.title.custom", "Without: %@", [.text($0)]) }
                ?? CatalogPhrase("sober.title.custom.unnamed", "Your counter")
        }
    }

    /// The words for a stored trigger; the wearer's own words come back as they are.
    public static func trigger(_ stored: String) -> CatalogPhrase {
        guard let known = SoberTrigger(rawValue: stored) else { return own("sober.trigger.own", stored) }
        let id = "sober.trigger.\(known.rawValue)"
        switch known {
        case .stress: return CatalogPhrase(id, "Stress")
        case .boredom: return CatalogPhrase(id, "Boredom")
        case .company: return CatalogPhrase(id, "Being with others")
        case .celebration: return CatalogPhrase(id, "A celebration")
        case .meal: return CatalogPhrase(id, "After a meal")
        case .coffee: return CatalogPhrase(id, "With coffee")
        case .alcohol: return CatalogPhrase(id, "With alcohol")
        case .tired: return CatalogPhrase(id, "Being tired")
        case .sad: return CatalogPhrase(id, "Feeling sad")
        case .angry: return CatalogPhrase(id, "Being angry")
        case .afterTraining: return CatalogPhrase(id, "After training")
        case .habit: return CatalogPhrase(id, "Out of habit")
        }
    }

    public static func helped(_ stored: String) -> CatalogPhrase {
        guard let known = SoberHelp(rawValue: stored) else { return own("sober.helped.own", stored) }
        let id = "sober.helped.\(known.rawValue)"
        switch known {
        case .waited: return CatalogPhrase(id, "Waiting it out")
        case .walk: return CatalogPhrase(id, "A walk")
        case .water: return CatalogPhrase(id, "A glass of water")
        case .breathing: return CatalogPhrase(id, "Slow breathing")
        case .talked: return CatalogPhrase(id, "Talking to someone")
        case .distraction: return CatalogPhrase(id, "Doing something else")
        case .food: return CatalogPhrase(id, "Eating something")
        case .training: return CatalogPhrase(id, "Training")
        case .sleep: return CatalogPhrase(id, "Sleep")
        }
    }

    static func own(_ id: String, _ words: String) -> CatalogPhrase { CatalogPhrase(id, "%@", [.text(words)]) }

    // MARK: - Milestones

    public static func milestone(_ m: SoberCounter.Milestone) -> CatalogPhrase {
        switch m.unit {
        case .days: return length(days: m.count)
        case .weeksWithinLimit:
            return CatalogPhrase("sober.milestone.weeks", "%lld weeks within your limit", [.int(m.count)])
        }
    }

    /// "12 days", or whole years where a year is meant.
    public static func length(days: Int) -> CatalogPhrase {
        if days == 365 { return CatalogPhrase("sober.length.year", "One year") }
        return days >= 365 && days % 365 == 0
            ? CatalogPhrase("sober.length.years", "%lld years", [.int(days / 365)])
            : CatalogPhrase("sober.length.days", "%lld days", [.int(days)])
    }

    /// How long it runs, as the page's large figure. The first day is counted in hours, so it does not open with a zero.
    public static func counted(_ status: SoberCounter.Status) -> CatalogPhrase {
        guard status.days == 0 else { return length(days: status.days) }
        let hours = status.seconds / 3_600
        if hours == 1 { return CatalogPhrase("sober.length.hour", "1 hour") }
        return hours > 0 ? CatalogPhrase("sober.length.hours", "%lld hours", [.int(hours)])
            : CatalogPhrase("sober.length.now", "Just started")
    }

    /// "Less instead of none": what was had this week, against the limit where one was entered.
    public static func week(_ less: SoberCounter.Less) -> CatalogPhrase {
        guard let limit = less.limit else { return CatalogPhrase("sober.week.used", "%@ this week", [.text(figure(less.used))]) }
        return CatalogPhrase("sober.outside.week", "%@ of %@ this week", [.text(figure(less.used)), .text(figure(limit))])
    }

    /// What the limit leaves for this week, as a fact and without a verdict. Nil without a limit.
    public static func weekLeft(_ less: SoberCounter.Less) -> CatalogPhrase? {
        guard let limit = less.limit, let left = less.left else { return nil }
        if left > 0 { return CatalogPhrase("sober.week.left", "%@ left for this week", [.text(figure(left))]) }
        return less.used > limit ? CatalogPhrase("sober.week.over", "More than you planned this week. The next one starts fresh.")
            : CatalogPhrase("sober.week.reached", "That is what you planned for this week.")
    }

    /// How strong an urge was, 1 to 5, in words.
    public static func strength(_ level: Int) -> CatalogPhrase {
        let level = min(5, max(1, level)), id = "sober.strength.\(level)"
        switch level {
        case 1: return CatalogPhrase(id, "Barely there")
        case 2: return CatalogPhrase(id, "Light")
        case 3: return CatalogPhrase(id, "Noticeable")
        case 4: return CatalogPhrase(id, "Strong")
        default: return CatalogPhrase(id, "Very strong")
        }
    }

    /// Why something was not done, beside the field it is about.
    public static func refusal(_ r: SoberCounter.Refusal) -> CatalogPhrase {
        let id = "sober.refusal.\(r.rawValue)"
        switch r {
        case .noticeDue: return CatalogPhrase(id, "Read the note first, then you can start.")
        case .alreadyThere: return CatalogPhrase(id, "You already count this. Open that counter instead.")
        case .goalNotOffered: return CatalogPhrase(id, "This counter does not count that.")
        case .nameMissing: return CatalogPhrase(id, "Give it a name.")
        case .time: return CatalogPhrase(id, "That time does not fit here. Choose another one.")
        case .state: return CatalogPhrase(id, "This counter is not running right now.")
        case .notFound: return CatalogPhrase(id, "This is not there anymore.")
        }
    }

    // MARK: - After a relapse

    /// Said after a relapse was logged. No blame, and the time before it still counts.
    public static func afterRelapse(_ status: SoberCounter.Status) -> CatalogPhrase {
        // On the first day there are no days yet to keep.
        guard status.totalDays > 0 else { return CatalogPhrase("sober.relapse.firstDay", "Noted. The counter goes on from here.") }
        return CatalogPhrase("sober.relapse", "Noted. Your %lld days without it stay yours, and the counter goes on from here.",
                      [.int(status.totalDays)])
    }

    // MARK: - Look back

    /// One line for a comparison. It says what followed, never what caused it.
    public static func comparison(_ c: SoberLookBack.Comparison) -> CatalogPhrase {
        let id = "sober.nights.\(c.measure.rawValue).\(c.change.rawValue)"
        guard c.change != .tooFew, let before = c.before, let after = c.after else {
            return CatalogPhrase("sober.nights.tooFew", "This needs %lld nights before the start and %lld after it.",
                                 [.int(SoberLookBack.minimumNights), .int(SoberLookBack.minimumNights)])
        }
        func figure(_ v: Double) -> CatalogPhrase.Argument {
            c.measure == .sleep ? .text(FastingTimer.durationText(seconds: Int(v.rounded()) * 60)) : .text(String(Int(v.rounded())))
        }
        let args = [figure(before), figure(after)]
        switch (c.measure, c.change) {
        case (.sleep, .higher): return CatalogPhrase(id, "Longer nights followed: %@ before, %@ after.", args)
        case (.sleep, .lower): return CatalogPhrase(id, "Shorter nights followed: %@ before, %@ after.", args)
        case (.sleep, _): return CatalogPhrase(id, "No clear change in your sleep followed: %@ before, %@ after.", args)
        case (.restingHr, .higher):
            return CatalogPhrase(id, "A higher resting heart rate followed: %@ bpm before, %@ bpm after.", args)
        case (.restingHr, .lower):
            return CatalogPhrase(id, "A lower resting heart rate followed: %@ bpm before, %@ bpm after.", args)
        case (.restingHr, _):
            return CatalogPhrase(id, "No clear change in your resting heart rate followed: %@ bpm before, %@ bpm after.", args)
        case (.hrv, .higher): return CatalogPhrase(id, "A higher HRV followed: %@ ms before, %@ ms after.", args)
        case (.hrv, .lower): return CatalogPhrase(id, "A lower HRV followed: %@ ms before, %@ ms after.", args)
        case (.hrv, _):
            return CatalogPhrase(id, "No clear change in your HRV followed: %@ ms before, %@ ms after.", args)
        }
    }

    /// Stands under the comparisons.
    public static let comparisonNote = CatalogPhrase(
        "sober.nights.note", "This compares nights before and after your start. Other things may have changed in the same weeks.")

    /// The hours that repeat, written by the caller's clock format.
    public static func hours(from: String, to: String) -> CatalogPhrase {
        CatalogPhrase("sober.pattern.hours", "Often between %@ and %@", [.text(from), .text(to)])
    }

    public static func patternsMissing(_ missing: Int) -> CatalogPhrase {
        CatalogPhrase("sober.pattern.missing", "%lld more entries until something can repeat.", [.int(missing)])
    }

    // MARK: - Outside the app

    /// What a notification, a widget or the lock screen shows.
    public struct Outside: Equatable, Codable, Sendable {
        public let title: CatalogPhrase
        public let body: CatalogPhrase
    }

    /// The ONE place that decides which words leave the app. With the privacy lock on neither the habit nor the
    /// wearer's own name for it appears, nor whether it is "none" or "less"; triggers and notes never appear at all.
    /// - Parameter reached: a milestone this is about; nil for the plain counter.
    public static func outside(_ status: SoberCounter.Status, reached: SoberCounter.Milestone? = nil,
                               privacyLock: Bool) -> Outside {
        let title = privacyLock ? CatalogPhrase("sober.outside.title", "Your counter")
            : title(status.kind, goal: status.goal, customName: status.customName)
        let open = CatalogPhrase("sober.outside.open", "Open the app to see more.")
        if let reached {
            guard !(privacyLock && reached.unit == .weeksWithinLimit) else { return Outside(title: title, body: open) }
            return Outside(title: title, body: milestone(reached))
        }
        switch (status.state, status.goal) {
        case (.paused, _): return Outside(title: title, body: CatalogPhrase("sober.outside.paused", "Paused"))
        case (.ended, _): return Outside(title: title, body: open)
        case (.counting, .less):
            guard !privacyLock, let less = status.less, less.limit != nil else { return Outside(title: title, body: open) }
            return Outside(title: title, body: week(less))
        case (.counting, .none): return Outside(title: title, body: length(days: status.days))
        }
    }

    /// The counter's card on Today. Others look at that page too, so with the lock on it says no more than a message would.
    public struct Tile: Equatable, Sendable {
        public struct Row: Equatable, Sendable, Identifiable {
            public let id: String
            /// nil with the lock on, and when the figure alone is said.
            public let name: CatalogPhrase?
            public let figure: CatalogPhrase
        }
        /// nil without the lock: the card then carries its page's name.
        public let title: CatalogPhrase?
        public let rows: [Row]
        /// The one line while there is no figure to show.
        public let note: CatalogPhrase?
    }

    /// Every counter that is not ended, in the page's order. The words are those of `outside`.
    public static func tile(_ counters: [SoberCounter.Status], privacyLock: Bool) -> Tile {
        let mine = counters.filter { $0.state != .ended }
        let rows: [Tile.Row] = mine.compactMap { status in
            let words = outside(status, privacyLock: privacyLock)
            if words.body.id == "sober.outside.open" {
                // Less without a limit: what was used this week is the figure, for the wearer's own eyes only.
                guard !privacyLock, let less = status.less else { return nil }
                return Tile.Row(id: status.id, name: words.title, figure: week(less))
            }
            return Tile.Row(id: status.id, name: privacyLock ? nil : words.title, figure: words.body)
        }
        let note: CatalogPhrase? = mine.isEmpty ? CatalogPhrase("sober.tile.empty", "Nothing is counted yet. Tap to choose what.")
            : rows.isEmpty ? CatalogPhrase("sober.tile.open", "Tap to see more.") : nil
        return Tile(title: privacyLock ? CatalogPhrase("sober.outside.title", "Your counter") : nil, rows: rows, note: note)
    }

    /// "3" or "2.5".
    static func figure(_ v: Double) -> String { v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v) }
}
