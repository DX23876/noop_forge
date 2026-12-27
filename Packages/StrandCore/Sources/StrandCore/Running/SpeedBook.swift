import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

/// What the page "Speed and best times" is made of beyond the single readings, for both phones: whether one is getting fitter with
/// its reasons not to say so, the paces when no run carries an outlook, and the one sentence that stands on the page Endurance.
///
/// Analysis migration required: no. Computed when shown, stored nowhere.
public enum SpeedBook {
    public struct Fitness: Sendable {
        public enum Shown: String, Sendable { case up, steady, down, unclear, early, nothing, medication }
        public var shown: Shown
        public var reading: RunFitness.Reading?
        public var missing: RunFitness.Missing?
        /// Weather to fetch, and whether to ask for it first.
        public var needs: [HeatNeed]
        public var asksWeather: Bool

        /// The answer in one sentence.
        public var text: CatalogPhrase {
            typealias T = RunningText.Fitness
            if shown == .medication { return T.medication }
            return reading.map(T.direction) ?? T.missing(missing ?? .notSteady)
        }
        /// The months can be compared, so the sentence is an answer and not a reason for having none.
        public var isAnswer: Bool { [.up, .steady, .down, .unclear].contains(shown) }
    }

    /// `onMedication`: the wearer takes something that changes their pulse, so a pulse says nothing about fitness. `usedToHeat` is
    /// read from the heat form when it is left out.
    public static func fitness(store: WhoopStore, profile: AthleteProfile, onMedication: Bool, weather: [HeatHour] = [], usedToHeat: Bool? = nil,
                               now: Int, timeZone: TimeZone) async throws -> Fitness {
        guard !onMedication else { return Fitness(shown: .medication, reading: nil, missing: nil, needs: [], asksWeather: false) }
        let gate = try await PastWeather.gate(weather, store: store)
        let used: Bool
        if let usedToHeat { used = usedToHeat } else { used = await HeatBook.usedToHeat(store: store, weather: gate.weather, now: now, timeZone: timeZone) }
        let (reading, needs, missing) = await RunningBook.fitness(store: store, profile: profile, weather: gate.weather, usedToHeat: used, now: now, timeZone: timeZone)
        let shown = reading.map { $0.direction.flatMap { Fitness.Shown(rawValue: $0.rawValue) } ?? .early } ?? .nothing
        return Fitness(shown: shown, reading: reading, missing: missing, needs: gate.needs(needs), asksWeather: gate.asks(needs))
    }

    /// The sentence on the page Endurance: whether one is getting fitter where that can be said, else the best time over 5 km or
    /// the longest distance there is, else why nothing can be said yet. `distance` is `RouteText.distance` in the app's language.
    public static func answer(_ fitness: Fitness, bests: RouteBook.Bests?, distance: (Double) -> String) -> CatalogPhrase {
        if fitness.isAnswer { return fitness.text }
        let boards = bests?.boards ?? []
        guard let board = boards.first(where: { $0.distanceM == 5_000 }) ?? boards.last, let best = board.places.first else { return fitness.text }
        return RouteText.fastest(best.seconds, distance: distance(board.distanceM))
    }

    /// The run or the measured fitness the pace zones rest on: the runs of the last eight weeks, each workout once.
    public static func anchor(store: WhoopStore, measured: (day: String, value: Double)?, now: Int, timeZone: TimeZone) async -> RunAnchor.Anchor? {
        let rows = await SessionMeasures.rows(store: store, from: now - (RunAnchor.windowDays + 1) * 86_400, to: now)
        let runs = RunAnchor.performances(SessionMeasures.group(rows).map { group in
            let row = group[0].row
            return (day: WallClock.reading(row.startTs, timeZone: timeZone).day, sport: row.sport, meters: group.lazy.compactMap(\.row.distanceM).first,
                    seconds: row.durationS ?? Double(row.endTs - row.startTs))
        })
        return RunAnchor.resolve(performances: runs, measured: measured, today: WallClock.reading(now, timeZone: timeZone).day)
    }

    /// Whether the best times of a sport stand on the page "Speed and best times". Where none was recorded, Endurance keeps its own.
    public static func hasBests(sport: String, store: WhoopStore, timeZone: TimeZone) async -> Bool {
        let family = SessionMeasures.family(sport: sport)
        guard !BestTimes.distances(family).isEmpty else { return false }
        return (try? await RouteBook.bests(family, store: store, timeZone: timeZone))?.boards.isEmpty == false
    }
}
