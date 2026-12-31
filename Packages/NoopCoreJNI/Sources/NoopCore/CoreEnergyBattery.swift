import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The energy battery on Android: `energyBattery.read {maxHR, age, sex}` over the shared `EnergyBatteryRead`. `maxHR` is the
/// profile's maximum heart rate.
@MainActor
enum CoreEnergyBattery {
    struct PortionWire: Encodable { var cause: EnergyBattery.Cause; var points: Double; var shown: Int; var text: String }
    struct StretchWire: Encodable { var phase: EnergyBattery.Phase; var start: Int; var end: Int; var text: String }
    struct Wire: Encodable {
        var reading: EnergyBattery.Reading
        var portions: [PortionWire]
        /// The battery as shares of its whole, so Android draws what the iPhone does.
        var picture: EnergyBattery.Picture
        var title: String, whatText: String, valueText: String, morningText: String, bedtimeText: String?, estimateText: String, gapsText: String?
        /// Notes that apply today: why it differs from Charge, a measured maximum heart rate, no stress yet.
        var chargeText: String?, maximumText: String?, stressText: String?, trainingText: String?
        var stretches: [StretchWire]
    }
    struct MissingWire: Encodable { var missing: EnergyBattery.Missing; var title: String; var text: String }

    static func reading(_ args: [String: Any], reader: StoreReader) async -> Result<EnergyBattery.Reading, EnergyBattery.Missing> {
        let clock = CoreClock(args), maxHR = (args["maxHR"] as? NSNumber)?.doubleValue ?? Double(StrainScorer.defaultMaxHR())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = clock.timeZone
        return await EnergyBatteryRead.read(reader: reader, now: clock.now, calendar: calendar, maxHR: maxHR, age: (args["age"] as? NSNumber)?.doubleValue ?? 0, sex: args["sex"] as? String ?? "") {
            await DaytimeStressSpan.hours(source: reader, from: $0, to: $1, calendar: calendar)
        }
    }

    static func read(_ args: [String: Any], reader: StoreReader) async -> String {
        switch await reading(args, reader: reader) {
        case .failure(let m): return CoreRead.json(MissingWire(missing: m, title: CorePhrase.text(EnergyBatteryText.missing), text: CorePhrase.text(EnergyBatteryText.reason(m))))
        case .success(let r):
            return CoreRead.json(Wire(
                reading: r, portions: r.portions.map { PortionWire(cause: $0.cause, points: $0.points, shown: $0.shown, text: CorePhrase.text(EnergyBatteryText.cause($0.cause))) },
                picture: r.picture, title: CorePhrase.text(EnergyBatteryText.name), whatText: CorePhrase.text(EnergyBatteryText.what), valueText: CorePhrase.text(EnergyBatteryText.value(r.now)),
                morningText: CorePhrase.text(EnergyBatteryText.morning(r.start)), bedtimeText: r.atBedtime.map { CorePhrase.text(EnergyBatteryText.atBedtime($0)) },
                estimateText: CorePhrase.text(EnergyBatteryText.estimate), gapsText: EnergyBatteryText.gaps(r).map(CorePhrase.text),
                chargeText: EnergyBatteryText.morningNote(r).map(CorePhrase.text), maximumText: EnergyBatteryText.maximum(r).map(CorePhrase.text),
                stressText: r.stressKnown ? nil : CorePhrase.text(EnergyBatteryText.noStress),
                trainingText: r.points(.load) < -0.5 ? CorePhrase.text(EnergyBatteryText.training) : nil,
                stretches: r.stretches.map { StretchWire(phase: $0.phase, start: $0.start, end: $0.end, text: CorePhrase.text(EnergyBatteryText.phase($0.phase))) }))
        }
    }
}
