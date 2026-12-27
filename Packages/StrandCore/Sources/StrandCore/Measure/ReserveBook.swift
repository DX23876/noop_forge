// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-endurance-strings.md until the catalogue has them)
import Foundation
import StrandTraining
import WhoopStore

// ReserveBook.swift: the reserve in hard intervals, live and for a stored ride, for both phones.
//
// Analysis migration required: no. Computed when shown.

public enum ReserveBook {

    /// The wearer's reserve on a day, from the rides of the eight weeks before it. Reads weeks of rides: ask once when a
    /// ride begins and keep the answer for that ride.
    public static func learn(reader: StoreReader, maxHeartRate: Double?, day: String) async -> Result<EffortReserve, ThresholdRefusal> {
        let sessions = await SessionMeasures.radarSessions(reader: reader, days: ThresholdLearning.windowDays, today: day, families: [.cycling])
        return EffortReserve.learn(rides: sessions.map(\.ride), maxHeartRate: maxHeartRate, today: day)
    }

    public enum Refusal: Error, Equatable, Sendable {
        /// The ride has no measured power.
        case noPower
        case threshold(ThresholdRefusal)
    }

    /// The reserve along a stored ride, with what the wearer could do in the weeks up to it, the ride itself included.
    public static func ride(_ key: WorkoutKey, reader: StoreReader, maxHeartRate: Double?) async -> Result<(reserve: EffortReserve, course: EffortReserve.Course), Refusal> {
        guard let s = await SessionMeasures.session(store: reader.store, key: key), let power = s.series[.power]?.grid else { return .failure(.noPower) }
        switch await learn(reader: reader, maxHeartRate: maxHeartRate, day: s.day) {
        case .failure(let r): return .failure(.threshold(r))
        case .success(let reserve): return reserve.course(power).map { .success((reserve, $0)) } ?? .failure(.noPower)
        }
    }

    /// The reserve now, from what the recording holds. Reading it again gives the same number, also after the app was
    /// closed and came back; nil while no power was measured.
    public static func live(_ reserve: EffortReserve, recording: SensorRecording = .shared, at now: Double) -> EffortReserve.Course? {
        guard now.isFinite, now > 0, now < 1e11, let power = recording.power() else { return nil }
        return reserve.course(power, until: Int(now) + 1)
    }
}

/// The words of the reserve.
public enum ReserveText {
    public static let title = CatalogPhrase("reserve.title", "Reserve for hard efforts")
    /// What the number means.
    public static let explain = CatalogPhrase("reserve.explain", "What is left for riding harder than you can hold for long. It empties above that power and fills up again below it.")
    public static let about = CatalogPhrase("reserve.about", "An estimate from your own hard rides. On some days you have more or less.")

    public static func left(_ share: Double) -> CatalogPhrase {
        let p = EffortReserve.shown(share)
        return p == 0 ? CatalogPhrase("reserve.empty", "Reserve used up") : CatalogPhrase("reserve.left", "About %lld percent left", [.int(p)])
    }
    /// At the present power; nil when it can be held on or lasts longer than a quarter of an hour, where the model ends.
    public static func lasts(_ seconds: Double?) -> CatalogPhrase? {
        guard let s = seconds, s > 0, s <= 900 else { return nil }
        if s < 60 { return CatalogPhrase("reserve.lasts.seconds", "At this power about %lld seconds more", [.int(max(5, Int((s / 5).rounded()) * 5))]) }
        let m = Int((s / 60).rounded())
        return m == 1 ? CatalogPhrase("reserve.lasts.minute", "At this power about one minute more")
            : CatalogPhrase("reserve.lasts.minutes", "At this power about %lld minutes more", [.int(m)])
    }
    public static func effort(_ e: EffortReserve.Effort) -> CatalogPhrase {
        CatalogPhrase("reserve.effort", "Used about %lld percent, %lld percent left at the end", [.int(EffortReserve.shown(e.used)), .int(EffortReserve.shown(e.after))])
    }
    public static let tooLow = CatalogPhrase("reserve.tooLow", "You went on after the reserve read empty. You can do more than your stored hard rides show.")
    public static let silent = CatalogPhrase("reserve.silent", "No power reading. It counts as a rest.")

    public static let notEnough = CatalogPhrase("reserve.notEnough", "Not enough hard rides yet")
    /// Under `notEnough`: what is missing.
    public static func missing(_ r: ReserveBook.Refusal) -> CatalogPhrase {
        switch r {
        case .noPower: return CatalogPhrase("reserve.missing.power", "This ride has no measured power.")
        case .threshold(.noSessions): return CatalogPhrase("reserve.missing.rides", "It takes rides with a power meter from the last eight weeks.")
        case .threshold(.noHeartRate): return CatalogPhrase("reserve.missing.heartRate", "It takes heart rate during your rides, to see which efforts were really hard.")
        case .threshold(.tooFewEfforts), .threshold(.noWeight):
            return CatalogPhrase("reserve.missing.efforts", "It takes three all-out efforts of different length, between 3 and 15 minutes, within eight weeks.")
        case .threshold(.effortsTooSimilar): return CatalogPhrase("reserve.missing.lengths", "Your hard efforts are too alike in length. One short and one long all-out effort would help.")
        case .threshold(.poorFit): return CatalogPhrase("reserve.missing.fit", "Your hard efforts do not fit together yet. More all-out efforts would help.")
        }
    }
}
