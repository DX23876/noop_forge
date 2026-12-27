import Foundation
import StrandAnalytics
import StrandCore

/// Missing values and gaps in curves for Android: `values.states` (`MetricStates`) and `values.curve` (`CurveGaps`).
/// Analysis migration required: no.
@MainActor
enum CoreValues {
    struct State: Encodable {
        var state: ValueState
        var text: String?, nextText: String?
        init(_ s: ValueState, _ m: MetricStates.Metric? = nil) {
            state = s
            text = ValueStateText.sentence(s, metric: m).map(CorePhrase.text); nextText = ValueStateText.next(s, metric: m).map(CorePhrase.text)
        }
    }

    static func run(_ op: String, _ args: [String: Any], reader: StoreReader) async -> String {
        func int(_ k: String) -> Int? { (args[k] as? NSNumber)?.intValue }
        func double(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        let now = Date(timeIntervalSince1970: double("now") ?? Date().timeIntervalSince1970)
        switch op {
        case "values.states":
            let names = args["metrics"] as? [String]
            let wanted = names.map { $0.compactMap(MetricStates.Metric.init(rawValue:)) } ?? MetricStates.Metric.allCases
            let snapshot = await CoreTodaySnapshot.snapshot(reader: reader, day: nil, hrvEpoch: double("hrvEpoch") ?? 0, recoveryEpoch: double("recoveryEpoch") ?? 0, now: now)
            let days = await CoreRead.dailyRows(from: "2000-01-01", to: StoreReader.localDayKey(now.addingTimeInterval(86_400)), reader: reader)
            let window = await SleepWindowRead.current(reader: reader, now: Int(now.timeIntervalSince1970), alarmWakeMinute: int("alarmWakeMinute"), sleepNeedMinutes: int("sleepNeedMinutes"))
            var facts = await MetricStates.facts(reader: reader, snapshot: snapshot, days: days, window: window, effort: double("effort"), now: now)
            facts.connected = args["connected"] as? Bool
            if wanted.contains(.stress) {
                let r = await CoreStress.result(reader: reader, personalBaseline: args["personalBaseline"] as? Bool ?? false, now: now).result
                facts = await MetricStates.adding(stress: r, to: facts, reader: reader, now: now)
            }
            facts.hasLoad = args["hasLoad"] as? Bool ?? false; facts.loadLearningDay = int("loadLearningDay"); facts.everTrained = args["everTrained"] as? Bool ?? false
            return CoreRead.json(Dictionary(uniqueKeysWithValues: Set(wanted).map { ($0.rawValue, State(MetricStates.resolve($0, facts), $0)) }))
        case "values.curve":
            guard let signal = (args["signal"] as? String).flatMap(CurveGaps.Signal.init(rawValue:)), let from = int("from"), let to = int("to"), to > from,
                  let ts = args["ts"] as? [NSNumber], let values = args["values"] as? [NSNumber], ts.count == values.count else { return #"{"error":"args"}"# }
            struct Wire: Encodable { var joins: Bool; var stretches: [CurveGaps.Stretch]; var texts: [String: String] }
            var known = await CurveReasons.read(reader: reader, from: from, to: to)
            if signal == .stress, args["masked"] is [NSNumber] {
                known += (args["masked"] as? [NSNumber] ?? []).map { .init(from: $0.intValue, to: $0.intValue + DaytimeStress.bucketSeconds, why: .moved) }
            }
            let s = CurveGaps.lay(zip(ts, values).map { .init(ts: $0.intValue, value: $1.doubleValue) }, signal: signal, from: from, to: to, known: known)
            let texts = s.compactMap(\.why).reduce(into: [String: String]()) { $0[$1.id] = ValueStateText.sentence($1).map(CorePhrase.text) }
            return CoreRead.json(Wire(joins: signal.joins, stretches: s, texts: texts))
        default: return #"{"error":"unknownOp"}"#
        }
    }
}
