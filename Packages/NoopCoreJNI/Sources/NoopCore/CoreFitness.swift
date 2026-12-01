import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// Android's doors to the running times and the fitness test (Training Load plan Q35, Q36, Q40, Q78): the same
/// anchor, predictions, paces and test rule the iPhone shows, with every word from `RunTimesText` and
/// `FitnessTestText`. Android formats only its distance unit.
public enum CoreFitness {

    /// Takes the stored test list (`FitnessFieldTests.settingsKey`) from the host's arguments into the core's own
    /// settings, so `MeasuredVO2` reads the tests Android keeps.
    static func sync(_ args: [String: Any]) {
        if let raw = args[FitnessFieldTests.settingsKey] as? String {
            UserDefaults.standard.set(raw, forKey: FitnessFieldTests.settingsKey)
        }
    }

    public struct Prediction: Encodable {
        var distance: String, name: String, time: String, range: String, note: String?
    }

    public struct Pace: Encodable {
        var zone: String, name: String
        /// Seconds per kilometre, fastest and slowest.
        var fastSecPerKm: Double, slowSecPerKm: Double
        /// The range in words per unit ("6:45 to 8:03 /km"), so the host only picks its unit.
        var rangeKm: String, rangeMi: String
    }

    public struct RunTimes: Encodable {
        var title: String, source: String
        var predictions: [Prediction]
        var agedNote: String?
        var pacesTitle: String, pacesCaption: String
        var paces: [Pace]
    }

    public struct TestRow: Encodable {
        var title: String, subtitle: String
    }

    /// "Your running times" from the Cardio sessions and the measured VO₂max, as `CardioView.forgeRunTimes`.
    static func runTimes(reader: StoreReader, sessions: [CardioSessionMetrics], manualVO2: (day: String, value: Double)?,
                         today: String, now: Int) async -> RunTimes? {
        let runs = RunAnchor.performances(sessions.map {
            (day: $0.day, sport: $0.sport, meters: $0.distanceM, seconds: $0.durationS)
        })
        let readings = await CoreTrainingLoad.vo2maxReadings(reader: reader, now: now)
        let measured = MeasuredVO2.resolve(manual: manualVO2,
                                           appleHealth: readings.apple.map { (day: $0.day, value: $0.value) },
                                           healthConnect: readings.healthConnect.map { (day: $0.day, value: $0.value) },
                                           strapTests: FitnessFieldTests.stored(), through: today)
        guard let anchor = RunAnchor.resolve(performances: runs, measured: measured.map { ($0.day, $0.value) },
                                             today: today) else { return nil }
        return RunTimes(
            title: String(localized: "Your running times"), source: RunTimesText.source(anchor),
            predictions: RunAnchor.predictions(anchor).map {
                Prediction(distance: $0.distance.rawValue, name: RunTimesText.distance($0.distance),
                           time: RunTimesText.time($0.seconds), range: RunTimesText.range($0),
                           note: $0.needsLongRuns ? RunTimesText.marathonNote : nil)
            },
            agedNote: anchor.aged ? RunTimesText.agedNote : nil,
            pacesTitle: RunTimesText.pacesTitle, pacesCaption: RunTimesText.pacesCaption,
            paces: RunAnchor.Zone.allCases.map { z in
                let p = RunAnchor.pace(z, vdot: anchor.vdot)
                let mile = 1.609344
                return Pace(zone: z.rawValue, name: RunTimesText.zone(z), fastSecPerKm: p.lowerBound,
                            slowSecPerKm: p.upperBound,
                            rangeKm: RunTimesText.paceRange(fast: RunTimesText.time(p.lowerBound),
                                                            slow: RunTimesText.time(p.upperBound) + " /km"),
                            rangeMi: RunTimesText.paceRange(fast: RunTimesText.time(p.lowerBound * mile),
                                                            slow: RunTimesText.time(p.upperBound * mile) + " /mi"))
            })
    }

    /// The fitness test row: the last valid test, or the offer.
    static func testRow(today: String) -> TestRow {
        let current = FitnessFieldTests.current(FitnessFieldTests.stored(), on: today)
        return TestRow(title: FitnessTestText.title, subtitle: current.map(FitnessTestText.last) ?? FitnessTestText.offer)
    }

    struct Progress: Encodable {
        /// "going", "done" or "failed".
        var state: String
        var vo2max: Double?
        /// The banner's line.
        var line: String
    }

    /// `fitness.progress`: the test rule (`FitnessFieldTests.progress`) for one tick of an Android workout:
    /// `kind`, `elapsedSeconds`, `meters`, `pulse` (optional), `weightKg`, `age`, `male`.
    static func progress(_ args: [String: Any]) -> Progress {
        func d(_ k: String) -> Double { (args[k] as? NSNumber)?.doubleValue ?? 0 }
        let kind = (args["kind"] as? String).flatMap(FitnessFieldTests.Kind.init(rawValue:)) ?? .walkMile
        let p = FitnessFieldTests.progress(kind: kind, elapsedSeconds: d("elapsedSeconds"), meters: d("meters"),
                                           pulse: (args["pulse"] as? NSNumber)?.doubleValue, weightKg: d("weightKg"),
                                           age: Int(d("age")), male: args["male"] as? Bool ?? false)
        switch p {
        case .metersLeft(let m):
            return Progress(state: "going", vo2max: nil, line: FitnessTestText.metersLeft(Int(m.rounded())))
        case .secondsLeft(let s):
            return Progress(state: "going", vo2max: nil, line: FitnessTestText.timeLeft(RunTimesText.time(s)))
        case .done(let v):
            return Progress(state: "done", vo2max: v, line: FitnessTestText.done(v))
        case .failed:
            return Progress(state: "failed", vo2max: nil,
                            line: kind == .walkMile ? FitnessTestText.noPulse : FitnessTestText.noRoute)
        }
    }

    /// `fitness.record`: stores a result (`kind`, `vo2max`) and returns the list as Android keeps it.
    static func record(_ args: [String: Any], today: String) -> String {
        guard let kind = (args["kind"] as? String).flatMap(FitnessFieldTests.Kind.init(rawValue:)),
              let v = (args["vo2max"] as? NSNumber)?.doubleValue, v > 0 else {
            return FitnessFieldTests.encode(FitnessFieldTests.stored())
        }
        FitnessFieldTests.record(.init(kind: kind, day: args["day"] as? String ?? today, vo2max: v))
        return FitnessFieldTests.encode(FitnessFieldTests.stored())
    }

    struct Texts: Encodable {
        var title, walkName, runName, walkHow, runHow, strapNeeded, start, warning, paused: String
    }

    static func texts() -> Texts {
        typealias T = FitnessTestText
        return Texts(title: T.title, walkName: T.walkName, runName: T.runName, walkHow: T.walkHow, runHow: T.runHow,
                     strapNeeded: T.strapNeeded, start: T.start, warning: T.warning, paused: T.paused)
    }
}
