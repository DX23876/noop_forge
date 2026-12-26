import Foundation
import StrandTraining

/// One line that logs anything: "coffee and 500 ml water", "weighed 81.4 this morning", "slept badly, headache".
///
/// Pure: text, language, clock and calendar in, proposals out. Nothing is saved, sent or looked up. The wearer confirms
/// every entry by itself; the page then calls the function that already stores that kind (`Kind` names it). What the
/// app cannot keep comes back as `cannotLog`, what was not understood as leftover text in the wearer's own words.
/// No amount, time or calorie count is made up: what was not said is listed in `missing`.
///
/// Analysis migration required: no.
public enum QuickLine {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        /// ml → `QuickLog.log(id: "water")`
        case water
        /// `id` is the preset ("coffee_cup"), `count` how many, or `amount` in mg → `QuickLog.log(id: "caffeine")`
        case caffeine
        /// `id` is the preset ("beer_large") or nil when the size was not said → `JournalBook.logIntake`
        case alcohol
        /// `name` is what was eaten, with grams, ml, a count or stated kcal → `FoodLibrary.search`, then `FoodCartLog.log`
        /// or `FoodLog.quickEntry`
        case food
        /// kg → `WhoopStore.upsertBodyWeights`
        case weight
        /// `id` is the `MarkerCatalog` key, cm or % → `BodyPreparation.measurementRows`
        case bodyMeasure
        /// `amount` over `second` → `WhoopStore.upsertLabMarkers`
        case bloodPressure
        /// bpm, key "resting_pulse" → `WhoopStore.upsertLabMarkers`
        case pulse
        /// `id` is the `WorkoutCatalog` name, `minutes`, `km`, `effort` → the app's manual workout
        case workout
        /// `id` is the `JournalBehaviourCatalog` id → `JournalBook.add` or `answer`
        case journal
        /// `amount` 1 poorly, 2 okay, 3 rested → `SleepRating.save`
        case nightFeel
        /// → `FastingTimer.start` and `stop`
        case fastStart, fastStop
        /// → `CycleLog.saveLoggingStart`
        case cycleStart
        /// Understood, but nothing in the app stores it; `id` says what ("steps").
        case cannotLog
    }

    public enum Part: String, Codable, Sendable { case morning, noon, afternoon, evening, night }

    /// How exactly the time was said. The page asks or shows no more than this.
    public enum Precision: String, Codable, Sendable { case notSaid, day, part, clock }

    public struct When: Equatable, Codable, Sendable {
        /// The app's day (`LogicalDay`, new at four in the morning), yyyy-MM-dd.
        public var day: String
        public var daysAgo: Int
        public var part: Part?
        public var hour: Int?
        public var minute: Int?
        /// Unix seconds: the clock time that was said, or now when no time was said at all. Nil for a day or a part of
        /// it, so that nobody stores a time the wearer never gave.
        public var at: Int?
        public var precision: Precision
    }

    public enum Effort: String, Codable, Sendable { case easy, moderate, hard }
    public enum Certainty: String, Codable, Sendable { case clear, likely }
    /// `size`: which preset a drink is.
    public enum Field: String, Codable, Sendable { case amount, size, minutes, name }

    public struct Entry: Equatable, Codable, Sendable {
        public var kind: Kind
        public var id: String?
        public var name: String?
        public var amount: Double?
        public var unit: String?
        /// What the wearer said where `amount` is converted: a weight in pounds. Show this, store `amount`.
        public var saidAmount: Double?
        public var saidUnit: String?
        /// The lower number of a blood pressure.
        public var second: Double?
        public var count: Double?
        public var minutes: Double?
        public var km: Double?
        public var kcal: Double?
        public var effort: Effort?
        /// False for "no alcohol", nil where there is nothing to deny.
        public var answer: Bool?
        public var when: When
        public var certainty: Certainty
        public var missing: [Field]
        /// The part of the line this entry was read from.
        public var text: String
    }

    public struct Answer: Equatable, Codable, Sendable {
        public var entries: [Entry]
        /// Text nobody understood, in the wearer's words. The page may ASK whether the coach should help with it.
        public var leftover: [String]
    }

    /// Longest line read. More is not a line.
    public static let maxCharacters = 1000

    /// - Parameter pounds: the wearer weighs in pounds; used only where no unit was said.
    public static func read(_ text: String, language: String, now: Date, calendar: Calendar, pounds: Bool = false) -> Answer {
        guard text.count <= maxCharacters else { return Answer(entries: [], leftover: [String(text.prefix(maxCharacters))]) }
        func answer(_ text: String) -> Answer {
            Reading(text: text, language: language, clock: QuickLineClock(now: now, calendar: calendar), pounds: pounds).answer()
        }
        let first = answer(text)
        // A slip of the finger in a word: when more is understood without it, that is offered, and asked.
        guard !first.leftover.isEmpty, let mended = SpokenText.mended(text, language: language, phrases: QuickWord.phrases(language)) else { return first }
        var second = answer(mended)
        let known = first.entries.count, left = first.leftover.joined().count
        guard second.entries.count >= known, second.leftover.joined().count + 3 < left else { return first }
        for index in second.entries.indices { second.entries[index].certainty = .likely }
        return second
    }
}
