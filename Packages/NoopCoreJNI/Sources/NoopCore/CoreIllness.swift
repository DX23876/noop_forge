import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The illness heads-up for Android from the reading the iPhone runs (`IllnessSignalReading`, phase 3 Q70 and Q76):
/// the z-scores, the engine, the distance and the cycle context are worked out here, so the Kotlin z-score is gone.
/// Kotlin words the fired signals ("RHR up") and draws the card. Analysis migration required: no.
enum CoreIllness {
    struct Wire: Encodable {
        let score: Double, level: String, firedSignals: [String], suppressedBy: [String], signalCount: Int, copy: String
        let message: String?
        let baselineTrusted: Bool
        let restingHR: Double?, skinTemp: Double?, hrv: Double?, respiration: Double?
        let distance: Double, deviatingFeatures: Int, distanceFires: Bool, usedDiagonalFallback: Bool
        let cycleAdjusted: Bool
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
        let labels = args["labels"] as? [String: String] ?? [:]
        let context = IllnessSignalEngine.Context(alcohol: flag("alcohol"), stress: flag("stress"), sauna: flag("sauna"),
                                                  hardOrLateWorkout: flag("hardOrLateWorkout"),
                                                  travelPhaseJump: flag("travel"), alreadyUnwell: flag("alreadyUnwell"))
        guard let out = IllnessSignalReading.evaluate(days, context: context, labels: labels, cycle: cycle) else {
            return "null"
        }
        func z(_ r: IllnessSignalEngine.SignalReading?) -> Double? { r.flatMap { $0.present ? $0.zIllnessward : nil } }
        let r = out.result, i = out.prepared.inputs
        return CoreRead.json(Wire(score: r.score, level: r.level.rawValue, firedSignals: r.firedSignals,
                                  suppressedBy: r.suppressedBy, signalCount: r.signalCount, copy: r.copy,
                                  message: r.message?.rawValue, baselineTrusted: out.prepared.baselineTrusted,
                                  restingHR: z(i.restingHR), skinTemp: z(i.skinTemp), hrv: z(i.hrv),
                                  respiration: z(i.respiration), distance: out.distance.distance,
                                  deviatingFeatures: out.distance.deviatingFeatures, distanceFires: out.distance.fires,
                                  usedDiagonalFallback: out.distance.usedDiagonalFallback,
                                  cycleAdjusted: out.cycleAdjusted))
    }
}
