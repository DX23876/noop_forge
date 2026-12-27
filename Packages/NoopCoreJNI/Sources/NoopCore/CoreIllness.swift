import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The illness heads-up for Android from the reading the iPhone runs (`IllnessSignalReading`, phase 3 Q70 and Q76):
/// the z-scores, the engine, the distance and the cycle context are worked out here, so the Kotlin z-score is gone.
/// Kotlin draws the card and the banner. Analysis migration required: no.
enum CoreIllness {
    struct Wire: Encodable {
        let score: Double, level: String, firedSignals: [String], suppressedBy: [String], signalCount: Int, copy: String
        /// The banner's and the notification's words, for a raised or already-unwell level (`IllnessHintText.alert`).
        let alert: String?
        let message: String?
        let baselineTrusted: Bool
        let restingHR: Double?, skinTemp: Double?, hrv: Double?, respiration: Double?
        let distance: Double, deviatingFeatures: Int, distanceFires: Bool, usedDiagonalFallback: Bool
        let cycleAdjusted: Bool
        /// A body signal for the messages page (`BodySignalRule`, plan B2), nil when there is none to tell.
        let body: Body?
    }

    /// The message a body signal becomes: its kind, episode id and figures, and the day Kotlin records as the
    /// family's last (`BodySignalRule.lastDayKey`).
    struct Body: Encodable {
        let kind: String, id: String, numbers: [String: Double], day: String
    }

    /// `today.illnessHint`: the hint's words (`IllnessHintText`) over the same days the reading reads, under the
    /// reading's `message`. Without one the journal says which it is, as the reading does: feeling unwell logged in the
    /// last two days is `alreadyUnwell`.
    static func hint(args: [String: Any], reader: StoreReader, now: Date = Date()) async -> String {
        let today = StoreReader.localDayKey(now)
        let from = CycleSnapshot.add(-historyDays, to: today) ?? today
        let days = StoreReader.mergeDaily(imported: await reader.unionDailyMetrics(from: from, to: today),
                                          computed: await reader.unionComputedDailyMetrics(from: from, to: today))
            .sorted { $0.day < $1.day }
        var message = args["message"] as? String
        if message == nil, await causes(days: days, reader: reader).contains(.sick) {
            message = IllnessSignalEngine.Message.alreadyUnwell.rawValue
        }
        return CoreRead.json(IllnessHintText.hint(days: days, message: message))
    }

    /// What the journal names for the last two days (`JournalCause`), as `AppModel.evaluateIllness` reads it: a cause
    /// the wearer logged quietens the reading.
    static func causes(days: [DailyMetric], reader: StoreReader) async -> Set<JournalCause> {
        let recent = days.suffix(2).map(\.day)
        guard let from = recent.first, let to = recent.last else { return [] }
        return JournalCause.present(in: await JournalAnswers.read(reader: reader, from: from, to: to)
            .filter { $0.answeredYes && recent.contains($0.day) }.map { (question: $0.question, notes: $0.notes) })
    }

    private static func alert(_ r: IllnessSignalEngine.Result, cycleAdjusted: Bool) -> String {
        let words = IllnessHintText.alert(message: r.message, signals: r.firedSignals)
        return cycleAdjusted ? words + " " + IllnessHintText.probablyCycle : words
    }

    /// The history a reading needs: the baseline's month and the earlier cycles the wearer's own rise is learned from.
    static let historyDays = CycleCurrentPhase.illnessHistoryDays

    static func run(args: [String: Any], reader: StoreReader, now: Date = Date()) async -> String {
        let today = StoreReader.localDayKey(now)
        let from = CycleSnapshot.add(-historyDays, to: today) ?? today
        let days = StoreReader.mergeDaily(imported: await reader.unionDailyMetrics(from: from, to: today),
                                          computed: await reader.unionComputedDailyMetrics(from: from, to: today))
            .sorted { $0.day < $1.day }
        func flag(_ k: String) -> Bool { args[k] as? Bool ?? false }
        // The cycle context only for the audience, with tracking on and no profile state that switches it off, read
        // the way the iPhone reads it (`CycleCurrentPhase.illnessContext`).
        let applies = CycleAudience.applies(sex: args["sex"] as? String ?? "",
                                            bodyFormulaSex: args["bodyFormulaSex"] as? String ?? "",
                                            trackingOn: flag("cycleTracking"),
                                            context: CycleContext.stored(args["context"] as? String))
        let cycle = await CycleCurrentPhase.illnessContext(reader: reader, applies: applies, today: today, days: days)
        let labels = IllnessSignalReading.prepare(days).map {
            IllnessHintText.labels($0.deltas, fahrenheit: flag("fahrenheit"))
        } ?? [:]
        let named = await causes(days: days, reader: reader)
        let context = IllnessSignalEngine.Context(
            alcohol: named.contains(.alcohol), stress: named.contains(.stress),
            hardOrLateWorkout: named.contains(.hardWorkout), travelPhaseJump: named.contains(.travel),
            alreadyUnwell: named.contains(.sick))
        guard let out = IllnessSignalReading.evaluate(days, context: context, labels: labels, cycle: cycle) else {
            return "null"
        }
        func z(_ r: IllnessSignalEngine.SignalReading?) -> Double? { r.flatMap { $0.present ? $0.zIllnessward : nil } }
        let r = out.result, i = out.prepared.inputs
        let raised = r.level == .raised || r.level == .alreadyUnwell
        let body = BodySignalRule.evaluate(days, today: today, illnessRaised: raised,
                                           cycleSecondHalf: cycle?.inSecondHalf ?? false,
                                           lastRaisedDay: args["bodyLastDay"] as? String)
            .map { finding -> Body in
                let m = AppMessageText.message(for: finding, now: Int(now.timeIntervalSince1970))
                return Body(kind: m.kind.rawValue, id: m.id, numbers: m.numbers, day: today)
            }
        return CoreRead.json(Wire(score: r.score, level: r.level.rawValue, firedSignals: r.firedSignals,
                                  suppressedBy: r.suppressedBy, signalCount: r.signalCount, copy: r.copy,
                                  alert: raised ? alert(r, cycleAdjusted: out.cycleAdjusted) : nil,
                                  message: r.message?.rawValue, baselineTrusted: out.prepared.baselineTrusted,
                                  restingHR: z(i.restingHR), skinTemp: z(i.skinTemp), hrv: z(i.hrv),
                                  respiration: z(i.respiration), distance: out.distance.distance,
                                  deviatingFeatures: out.distance.deviatingFeatures, distanceFires: out.distance.fires,
                                  usedDiagonalFallback: out.distance.usedDiagonalFallback,
                                  cycleAdjusted: out.cycleAdjusted, body: body))
    }
}
