import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The test week for strength on Android (`studio.strengthTest.*`), a door onto the shared `StrengthTestPage.swift`.
///
/// Ops: `offer` what stands before the start; `start` {days, place?} makes the week; `state` where it stands; `set`
/// {exerciseId, weightKg, reps, left}, `hurts` {exerciseId}, `undo` {exerciseId} while training; `confirm` {weights: {id: kg}}
/// takes weights over; `end` puts it away. While the limits, a pause or the morning's advice speak against it the standing is
/// `waits` with a `text`, and `set` is refused as `waits`: the open day stays open. Every op takes the weight settings of `CoreStrengthRound.mirrorSettings`.
///
/// Analysis migration required: no.
@MainActor
enum CoreStrengthTest {
    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        CoreStrengthRound.mirrorSettings(args)
        var h = StrengthTestHost(store: host.reader.store, repo: host, limits: host.limits, guidance: host.guidanceSnapshot, now: CoreClock(args).now)
        if let own = args["equipmentProfiles"] as? String { h.equipmentProfiles = own }
        if let own = args["painReports"] as? String { h.painReports = own }
        let id = args["exerciseId"] as? String
        do { switch op {
        case "studio.strengthTest.offer":
            struct Wire: Encodable {
                let offer: StrengthTestOffer
                enum CodingKeys: String, CodingKey { case freeDays, suggested }
                func encode(to encoder: Encoder) throws {
                    try offer.encode(to: encoder)
                    var c = encoder.container(keyedBy: CodingKeys.self)
                    try c.encode(offer.freeDays, forKey: .freeDays)
                    try c.encode(offer.suggested, forKey: .suggested)
                }
            }
            return CoreRead.json(Wire(offer: try await studio.strengthTestOffer(h)))
        case "studio.strengthTest.start":
            let weekdays = Set((args["days"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }.compactMap(TrainingWeekday.init(rawValue:)))
            let place = (args["place"] as? String).flatMap(PlanIntent.Place.init(rawValue:)) ?? .gym
            return CoreRead.json(try await studio.startStrengthTest(weekdays: weekdays, place: place, h))
        case "studio.strengthTest.state":
            return CoreRead.json(try await studio.strengthTestState(h) ?? StrengthTestState(standing: "none"))
        case "studio.strengthTest.set":
            guard let id, let kg = (args["weightKg"] as? NSNumber)?.doubleValue, let reps = (args["reps"] as? NSNumber)?.intValue,
                  let left = (args["left"] as? String).flatMap(StrengthTestWeek.Left.init(rawValue:)) else { throw StrengthTestRefusal.args }
            return CoreRead.json(try await studio.strengthTest(.set(weightKg: kg, reps: reps, left: left), exerciseId: id, h))
        case "studio.strengthTest.hurts", "studio.strengthTest.undo":
            guard let id else { throw StrengthTestRefusal.args }
            return CoreRead.json(try await studio.strengthTest(op.hasSuffix("undo") ? .undo : .hurts, exerciseId: id, h))
        case "studio.strengthTest.confirm":
            guard let raw = args["weights"] as? [String: Any] else { throw StrengthTestRefusal.args }
            return CoreRead.json(try await studio.confirmStrengthTest(raw.compactMapValues { ($0 as? NSNumber)?.doubleValue }, h))
        case "studio.strengthTest.end":
            try await studio.endStrengthTest(h)
            return CoreRead.json(StrengthTestState(standing: "none"))
        default: return nil
        } } catch let why as StrengthTestRefusal {
            var out = ["error": why.rawValue]
            out["text"] = why.text
            return CoreRead.json(out)
        } catch { return CoreStudio.error("store") }
    }
}
