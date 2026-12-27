import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The heat form on Android: every `heat.*` operation over the shared `HeatBook`. Nothing here fetches weather.
@MainActor
enum CoreHeat {
    struct PulseWire: Encodable { var change: HeatForm.PulseChange; var text: String; var reasonText: String? }
    struct PageWire: Encodable {
        var page: HeatBook.Page
        var title: String, line: String?, daysText: String, methodText: String, safetyText: String, sunText: String?, missingText: String?, askText: String, suggestionText: String
        var pulse: [PulseWire]
        /// Ask for the weather of past workouts (`weather.past.*`): some is missing and nobody was asked yet.
        var askWeather: Bool
        /// The advice for this hour and its words, first on the page when there is one.
        var advice: HeatForm.Advice?
        var adviceText: String?
    }
    struct AdviceWire: Encodable { var load: Double; var heatClass: HeatClass; var advice: HeatForm.Advice; var text: String? }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        let badArgs = #"{"error":"args"}"#
        do {
            switch op {
            case "heat.read":
                // `weather`: hours beside those the core keeps, [{lat, lon, ts, conditions}]. A list that cannot be read is an error,
                // not "no weather": the phone would ask for all of it again.
                var weather: [HeatHour] = []
                if let raw = args["weather"] {
                    guard let read: [HeatHour] = CoreMeasures.decode(raw) else { return badArgs }
                    weather = read
                }
                let gate = try await PastWeather.gate(weather, store: store)
                var p = try await HeatBook.page(store: store, weather: gate.weather, now: clock.now, timeZone: clock.timeZone)
                let missing = p.needs
                p.needs = gate.needs(missing)
                let advice = await HeatBook.now(p.state, store: store, now: clock.now, timeZone: clock.timeZone)
                return CoreRead.json(PageWire(
                    page: p, title: CorePhrase.text(HeatText.title(p.state.phase)), line: HeatText.line(p.state, advice: advice ?? .none).map(CorePhrase.text),
                    daysText: CorePhrase.text(HeatText.days(p.state.heatDays14)), methodText: CorePhrase.text(HeatText.method), safetyText: CorePhrase.text(HeatText.safety),
                    sunText: p.sessions.contains { $0.heat.sunEstimated } ? CorePhrase.text(HeatText.sunEstimated) : nil,
                    missingText: HeatText.missing(missing.count).map(CorePhrase.text), askText: CorePhrase.text(HeatText.ask),
                    suggestionText: CorePhrase.text(HeatText.suggestion),
                    pulse: p.pulse.map { PulseWire(change: $0, text: CorePhrase.text(HeatText.pulse($0)), reasonText: HeatText.pulseReason($0.direction).map(CorePhrase.text)) },
                    askWeather: gate.asks(missing), advice: advice, adviceText: advice.flatMap(HeatText.advice).map(CorePhrase.text)))
            case "heat.answer":
                // `hot`: true, false, or left out to take the answer back.
                guard let key = CoreMeasures.key(args) else { return badArgs }
                try await HeatBook.answer(args["hot"] as? Bool, for: key, store: store, now: clock.now)
                return #"{"ok":true}"#
            case "heat.advice":
                guard let c: RaceConditions = CoreMeasures.decode(args["conditions"]), let lat = (args["lat"] as? NSNumber)?.doubleValue,
                      let lon = (args["lon"] as? NSNumber)?.doubleValue,
                      let a = HeatBook.advice(c, lat: lat, lon: lon, now: clock.now, usedToHeat: args["usedToHeat"] as? Bool ?? false) else { return badArgs }
                return CoreRead.json(AdviceWire(load: a.load, heatClass: HeatClass.of(load: a.load), advice: a.advice, text: HeatText.advice(a.advice).map(CorePhrase.text)))
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch {
            return #"{"error":"read"}"#
        }
    }
}
