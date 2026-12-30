import Foundation
import StrandAnalytics
import WhoopStore

/// What the Training Load scale remembers about the wearer: the next step of each lane, how the last weeks felt, and
/// the wish not to have the amount rated. One document in the database (`RaceRecordKind.loadBook`), so it is part of a
/// backup and both phones read the same.
///
/// Analysis migration required: no. It is the wearer's input and a goal, never a measurement.
public struct LoadBook: Codable, Equatable, Sendable {
    public struct Step: Codable, Equatable, Sendable {
        public var step: LoadStep
        /// The first day of the last week that moved it.
        public var week: String

        public init(step: LoadStep, week: String) { self.step = step; self.week = week }
    }

    public struct Answer: Codable, Equatable, Sendable {
        public var day: String
        /// Nil when the question was skipped.
        public var feeling: WeekFeeling?

        public init(day: String, feeling: WeekFeeling?) { self.day = day; self.feeling = feeling }
    }

    /// "Don't rate my amount": pregnancy, a disability or a chronic illness make the adult guideline the wrong scale.
    public var unrated = false
    public var strength: Step?
    public var cardio: Step?
    /// The newest last.
    public var answers: [Answer] = []

    public init() {}

    private enum CodingKeys: String, CodingKey { case unrated, strength, cardio, answers }

    /// Fields a later version adds or this one does not know never lose the rest.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        unrated = (try? c.decodeIfPresent(Bool.self, forKey: .unrated)) ?? nil ?? false
        strength = (try? c.decodeIfPresent(Step.self, forKey: .strength)) ?? nil
        cardio = (try? c.decodeIfPresent(Step.self, forKey: .cardio)) ?? nil
        answers = (try? c.decodeIfPresent([Answer].self, forKey: .answers)) ?? nil ?? []
    }

    /// An answer speaks for this many days, and as long the question is not asked again.
    public static let answerDays = 7
    static let answersKept = 26

    public func feeling(on day: String) -> WeekFeeling? { answer(on: day)?.feeling }

    /// Answered or skipped within the last days.
    public func answer(on day: String) -> Answer? {
        answers.last { $0.day <= day && $0.day > WeeklyDigestEngine.addDays(day, -Self.answerDays) }
    }

    public mutating func answer(_ feeling: WeekFeeling?, on day: String) {
        answers.removeAll { $0.day == day }
        answers.append(Answer(day: day, feeling: feeling))
        answers = Array(answers.sorted { $0.day < $1.day }.suffix(Self.answersKept))
    }

    // MARK: The next step

    /// One complete week of a lane: minutes for cardio, strength days for strength.
    public struct Week: Equatable, Sendable {
        public let start: String
        public let amount: Int
        /// False for a week nothing can be said about: too few measured days, a break, an illness.
        public let counts: Bool

        public init(start: String, amount: Int, counts: Bool) {
            self.start = start; self.amount = amount; self.counts = counts
        }
    }

    /// Weeks whose average is the amount the first step starts from.
    static let usualWeeks = 4

    /// The step after the complete weeks `weeks`, oldest first. The first one starts from the last weeks' average.
    public static func advanced(_ current: Step?, lane: TrainingLaneKind, weeks: [Week]) -> Step? {
        guard let newest = weeks.last?.start else { return current }
        let mark = AmountScale.good(lane)
        guard var step = current else {
            let known = weeks.filter(\.counts).suffix(usualWeeks).map(\.amount)
            guard !known.isEmpty else { return nil }
            let usual = Int((Double(known.reduce(0, +)) / Double(known.count)).rounded())
            return Step(step: LoadStep(value: LoadStep.value(from: usual, lane: lane, mark: mark)), week: newest)
        }
        for week in weeks where week.start > step.week {
            if week.counts { step.step = step.step.after(week: week.amount, lane: lane, mark: mark) }
            step.week = week.start
        }
        return step
    }

    // MARK: Stored

    static let id = "load"

    public static func read(_ store: WhoopStore) async -> LoadBook {
        await stored(store) ?? LoadBook()
    }

    /// Nil only when the store could not be read; one that holds nothing yet answers an empty book.
    public static func stored(_ store: WhoopStore) async -> LoadBook? {
        do {
            guard let row = try await store.raceRecord(.loadBook, id: id) else { return LoadBook() }
            return RaceLibrary.read(row) ?? LoadBook()
        } catch { return nil }
    }

    /// Reads, changes and writes. A read that failed writes nothing, or a hiccup would erase the wearer's answers.
    @discardableResult
    public static func change(_ store: WhoopStore, now: Int = Int(Date().timeIntervalSince1970),
                              _ edit: @Sendable (inout LoadBook) -> Void) async throws -> LoadBook {
        let row = try await store.raceRecord(.loadBook, id: id)
        let before = row.flatMap { RaceLibrary.read($0) as LoadBook? } ?? LoadBook()
        var after = before
        edit(&after)
        if after != before || row == nil { try await RaceLibrary.write(.loadBook, id: id, after, store: store, now: now) }
        return after
    }
}
