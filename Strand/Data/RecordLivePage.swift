import Foundation
import StrandCore
import StrandTraining

/// The record while it is run, beside the live workout: warm-up, the way itself, and what stands at the end. Both phones keep
/// the attempt themselves and ask this for the words.
///
/// Analysis migration required: no. It is a guide; the time that counts is read from the recorded route.
struct RecordLivePage: Codable, Equatable {
    enum Phase: String, Codable { case warmUp, running, gone, finished }

    var phase: Phase
    /// "5 km under 25:00".
    var goal: String
    var head: String
    var line: String?
    /// How much of the distance is run, 0 to 1.
    var share: Double
    var spent: String?
    var left: String?
    /// `ahead`, `behind`, `even`.
    var tone: String?
    var button: String
    var stop: String

    static func make(_ a: RecordAttempt, distanceM: Double, movingS: Double, miles: Bool) -> RecordLivePage {
        let goal = RecordDayText.goal(.run(meters: a.meters, under: a.under), distance: RouteText.distance(a.meters).words, weight: "").words
        typealias T = RecordDayText.Live
        guard let r = a.reading(distanceM: distanceM, movingS: movingS) else {
            return RecordLivePage(phase: .warmUp, goal: goal, head: T.warmUp.words, line: T.hold(RunningText.pace(a.paceS, miles: miles)).words, share: 0,
                                  button: T.begin.words, stop: T.stop.words)
        }
        let spent = RunningText.clock(r.spentS)
        if r.done {
            return RecordLivePage(phase: .finished, goal: goal, head: T.finished.words, line: T.finishedNote.words, share: 1, spent: nil, button: T.again.words,
                                  stop: T.stop.words)
        }
        let unit = miles ? 1_609.344 : 1_000.0
        let far = r.leftM / unit
        let left = far.formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: ExerciseTitles.languageTag))) + (miles ? " mi" : " km")
        // Behind by more than the rest can bring back: said kindly, once, instead of an impossible pace.
        if r.needsS == nil, r.leftM >= 100 {
            return RecordLivePage(phase: .gone, goal: goal, head: T.gone.words, line: nil, share: r.share, spent: spent, left: left, button: T.again.words,
                                  stop: T.stop.words)
        }
        let ahead = r.aheadS ?? 0
        let tone = abs(ahead) < 2 ? "even" : (ahead > 0 ? "ahead" : "behind")
        let head = r.aheadS == nil ? T.hold(RunningText.pace(a.paceS, miles: miles)).words : T.ahead(ahead).words
        let line = r.aheadS == nil ? nil : r.needsS.map { T.rest(RunningText.pace($0, miles: miles)).words }
        return RecordLivePage(phase: .running, goal: goal, head: head, line: line, share: r.share, spent: spent, left: left, tone: tone, button: T.again.words,
                              stop: T.stop.words)
    }
}
