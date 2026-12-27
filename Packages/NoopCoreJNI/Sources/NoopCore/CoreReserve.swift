import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The reserve in hard intervals on Android: every `reserve.*` operation over the shared `ReserveBook`.
@MainActor
enum CoreReserve {
    struct NoneWire: Encodable { var refusal: String; var title: String; var text: String }
    struct ReserveWire: Encodable { var reserve: EffortReserve; var title = CorePhrase.text(ReserveText.title), explainText = CorePhrase.text(ReserveText.explain), aboutText = CorePhrase.text(ReserveText.about) }
    struct EffortWire: Encodable { var effort: EffortReserve.Effort; var text: String }
    struct RideWire: Encodable {
        var reserve: EffortReserve, course: EffortReserve.Course
        var efforts: [EffortWire]
        var title: String, lowestText: String, explainText: String, aboutText: String, tooLowText: String?
    }
    struct LiveWire: Encodable {
        /// 0 to 1, and the steps a screen shows.
        var left: Double, percent: Int
        var watts: Double?, secondsLeft: Double?
        /// The last ten minutes, a value a second.
        var recent: [Double]
        var text: String, lastsText: String?, silentText: String?, tooLowText: String?
    }

    static func run(_ op: String, _ args: [String: Any], reader: StoreReader) async -> String {
        let clock = CoreClock(args), maxHR = (args["maxHR"] as? NSNumber)?.doubleValue
        switch op {
        case "reserve.read":
            // Once at the start of a ride; `reserve.live` takes the answer's `reserve` back every second.
            switch await ReserveBook.learn(reader: reader, maxHeartRate: maxHR, day: WallClock.reading(clock.now, timeZone: clock.timeZone).day) {
            case .success(let r): return CoreRead.json(ReserveWire(reserve: r))
            case .failure(let why): return none(.threshold(why))
            }
        case "reserve.ride":
            guard let key = CoreMeasures.key(args) else { return #"{"error":"args"}"# }
            switch await ReserveBook.ride(key, reader: reader, maxHeartRate: maxHR) {
            case .failure(let why): return none(why)
            case .success(let r):
                return CoreRead.json(RideWire(
                    reserve: r.reserve, course: r.course, efforts: r.course.efforts.map { EffortWire(effort: $0, text: CorePhrase.text(ReserveText.effort($0))) },
                    title: CorePhrase.text(ReserveText.title), lowestText: CorePhrase.text(ReserveText.left(r.course.lowest)), explainText: CorePhrase.text(ReserveText.explain),
                    aboutText: CorePhrase.text(ReserveText.about), tooLowText: r.course.tooLow ? CorePhrase.text(ReserveText.tooLow) : nil))
            }
        default: return #"{"error":"unknownOp"}"#
        }
    }

    /// `reserve.live {reserve, at}`: the running recording (`sensors.live.*`); null while no power was measured.
    static func live(_ args: [String: Any], recording: SensorRecording = .shared) -> String {
        guard let sent: EffortReserve = CoreMeasures.decode(args["reserve"]),
              let reserve = EffortReserve(lastingW: sent.lastingW, capacityJ: sent.capacityJ, efforts: sent.efforts) else { return #"{"error":"args"}"# }
        let at = (args["at"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970
        guard let c = ReserveBook.live(reserve, recording: recording, at: at), let left = c.left.last else { return "null" }
        let seconds = c.watts.flatMap { reserve.secondsLeft(c.tank, at: $0) }
        return CoreRead.json(LiveWire(left: left, percent: EffortReserve.shown(left), watts: c.watts, secondsLeft: seconds, recent: c.left.suffix(600),
                                      text: CorePhrase.text(ReserveText.left(left)), lastsText: ReserveText.lasts(seconds).map(CorePhrase.text),
                                      silentText: c.watts == nil ? CorePhrase.text(ReserveText.silent) : nil, tooLowText: c.tooLow ? CorePhrase.text(ReserveText.tooLow) : nil))
    }

    private static func none(_ r: ReserveBook.Refusal) -> String {
        let name: String
        switch r { case .noPower: name = "noPower"; case .threshold(let t): name = t.rawValue }
        // A ride without power says so; "not enough hard rides" would be the wrong reason.
        return CoreRead.json(NoneWire(refusal: name, title: CorePhrase.text(r == .noPower ? ReserveText.title : ReserveText.notEnough), text: CorePhrase.text(ReserveText.missing(r))))
    }
}
