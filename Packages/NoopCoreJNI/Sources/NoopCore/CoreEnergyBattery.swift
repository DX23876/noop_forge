import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The energy battery on Android: `energyBattery.read {maxHR, sex, personal}` over the shared `EnergyBatteryRead`.
/// `personal` is the wearer's stress lens, the one `stress.day` takes.
@MainActor
enum CoreEnergyBattery {
    struct PortionWire: Encodable { var cause: EnergyBattery.Cause; var points: Double; var shown: Int; var text: String }
    struct Wire: Encodable {
        var reading: EnergyBattery.Reading
        var portions: [PortionWire]
        var title: String, valueText: String, morningText: String, bedtimeText: String?, estimateText: String, gapsText: String?
    }
    struct MissingWire: Encodable { var missing: EnergyBattery.Missing; var title: String; var text: String }

    static func read(_ args: [String: Any], reader: StoreReader) async -> String {
        let clock = CoreClock(args), maxHR = (args["maxHR"] as? NSNumber)?.doubleValue ?? Double(StrainScorer.defaultMaxHR())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = clock.timeZone
        let result = await EnergyBatteryRead.read(reader: reader, now: clock.now, calendar: calendar, maxHR: maxHR, sex: args["sex"] as? String ?? "") {
            await DaytimeStressSpan.hours(source: reader, from: $0, to: $1, calendar: calendar, personalBaseline: args["personal"] as? Bool ?? false)
        }
        switch result {
        case .failure(let m): return CoreRead.json(MissingWire(missing: m, title: CorePhrase.text(EnergyBatteryText.missing), text: CorePhrase.text(EnergyBatteryText.reason(m))))
        case .success(let r):
            return CoreRead.json(Wire(
                reading: r, portions: r.portions.map { PortionWire(cause: $0.cause, points: $0.points, shown: $0.shown, text: CorePhrase.text(EnergyBatteryText.cause($0.cause))) },
                title: CorePhrase.text(EnergyBatteryText.title), valueText: CorePhrase.text(EnergyBatteryText.value(r.now)),
                morningText: CorePhrase.text(EnergyBatteryText.morning(r.start)), bedtimeText: r.atBedtime.map { CorePhrase.text(EnergyBatteryText.atBedtime($0)) },
                estimateText: CorePhrase.text(EnergyBatteryText.estimate), gapsText: EnergyBatteryText.gaps(r).map(CorePhrase.text)))
        }
    }
}
