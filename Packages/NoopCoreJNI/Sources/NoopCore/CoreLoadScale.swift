import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The Training Load scale for Android, part of `training.guidance`: every word, figure and mark as the iPhone's page
/// shows them (`TrainingLoadScale`, `TrainingLoadScaleText`). `training.loadBook` keeps the answer and the switch.
enum CoreLoadScale {
    struct Lane: Encodable {
        var kind: String, title: String
        /// `LoadAmountWord` raw value and its text; both nil while the amount is not rated.
        var word: String?, wordText: String?
        var amount: String
        var sentence: String?, gap: String?
        var mark: Int?, markText: String?
        /// The edges of the line (`AmountScale.edges`), in the unit of `points`: minutes or working sets.
        var good: Int?, aLot: Int?
        var usual: Int?, usualText: String?
        var points: [Int?]
        var strengthDays: [Bool]
        var firstDay: String, lastDay: String
        var summary: String
    }

    struct Output: Encodable {
        var headline: String
        /// The photo behind it (`TrainingLoadScaleText.photo`).
        var photo: String
        var message: String
        var holdsBack: Bool
        var reasons: [String]
        var doctor: String?
        var lanes: [Lane]
        var unrated: Bool
        var asksFeeling: Bool
        var question: String
        var feelings: [Feeling]
        var skip: String
        var unratedTitle: String, unratedNote: String
    }

    struct Feeling: Encodable { var value: String, text: String }

    static func output(_ s: TrainingLoadScale, nights: RecoveryState, person: MedalSeries.Person? = nil) -> Output {
        Output(headline: TrainingLoadScaleText.headline(s), photo: TrainingLoadScaleText.photo(s, person: person), message: s.strain.message.rawValue, holdsBack: s.strain.holdsBack,
               reasons: TrainingLoadScaleText.reasons(s, nights: nights), doctor: TrainingLoadScaleText.doctor(s.strain),
               lanes: [s.strength, s.cardio].compactMap { $0 }.map { lane($0, scale: s) }, unrated: s.unrated, asksFeeling: s.asksFeeling,
               question: TrainingLoadScaleText.feelingQuestion,
               feelings: [WeekFeeling.fresh, .normal, .wornOut].map { Feeling(value: $0.rawValue, text: TrainingLoadScaleText.feeling($0)) },
               skip: TrainingLoadScaleText.skip, unratedTitle: TrainingLoadScaleText.unratedTitle, unratedNote: TrainingLoadScaleText.unratedNote)
    }

    static func lane(_ l: TrainingLoadScale.Lane, scale: TrainingLoadScale) -> Lane {
        let rated = !scale.unrated, edges = AmountScale.edges(l.reading.lane)
        return Lane(kind: l.reading.lane.rawValue, title: TrainingLoadScaleText.lane(l.reading.lane),
                    word: rated ? l.reading.word.rawValue : nil, wordText: rated ? TrainingLoadScaleText.word(l.reading.word) : nil,
                    amount: TrainingLoadScaleText.amount(l.reading), sentence: TrainingLoadScaleText.sentence(l, scale: scale),
                    gap: TrainingLoadScaleText.gap(l), mark: rated ? l.mark.value : nil, markText: rated ? TrainingLoadScaleText.mark(l) : nil,
                    good: rated ? edges.good : nil, aLot: rated ? edges.aLot : nil, usual: l.usual, usualText: TrainingLoadScaleText.usual(l),
                    points: l.points.map(\.amount), strengthDays: l.points.map(\.isStrengthDay), firstDay: l.points.first?.day ?? "",
                    lastDay: l.points.last?.day ?? "", summary: TrainingLoadScaleText.spoken(l, scale: scale))
    }

    /// `feeling`: a `WeekFeeling`, or "skip"; `unrated`: the switch. Whatever is absent stays as it was.
    static func change(_ args: [String: Any], store: WhoopStore, today: String) async -> String {
        let answer = args["feeling"] as? String, unrated = args["unrated"] as? Bool
        let changed = try? await LoadBook.change(store) { book in
            if let answer { book.answer(WeekFeeling(rawValue: answer), on: today) }
            if let unrated { book.unrated = unrated }
        }
        return CoreRead.json(["saved": changed != nil])
    }
}
