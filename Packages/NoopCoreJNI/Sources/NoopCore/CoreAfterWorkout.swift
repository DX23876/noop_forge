import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// One card after a workout on Android (`afterWorkout.read`), over the shared `AfterWorkout`.
@MainActor
enum CoreAfterWorkout {
    struct CardWire: Encodable {
        var card: String?
        var also: [String]
        var stop: CoreSpan.StopWire?
        var bests: [BestTimes.Mark]
        var medals: [Medals.Medal]
        /// The good news as one line, words and units written; none while the question about the stop is open.
        var news: AfterWorkoutNews?
        /// For `conversation.ask`: ask with it before the card appears on Today.
        var voiceId: String
    }

    /// `deviceId`, `startTs`, `sport`, `source`, `lastActionTs`? and the arguments of `training.guidance`.
    /// The workout as named, or for a page that knows only its start (`startTs`) the stored one that began then.
    private static func workout(_ args: [String: Any], store: WhoopStore) async -> (WorkoutKey, String)? {
        if let key = CoreMeasures.key(args) { return (key, args["source"] as? String ?? "") }
        guard let start = (args["startTs"] as? NSNumber)?.intValue,
              let key = await SessionMeasures.key(startTs: start, sport: args["sport"] as? String, store: store) else { return nil }
        let row = try? await store.workouts(deviceId: key.deviceId, from: start, to: start, limit: 10).first { $0.sport == key.sport }
        return (key, row?.source ?? "")
    }

    static func read(_ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        guard let (key, source) = await workout(args, store: store) else { return #"{"error":"args"}"# }
        let clock = CoreClock(args), dismissed = args["dismissedWorkouts"] as? [String] ?? []
        _ = CoreRunning.miles(args)
        do {
            let guidance = await CoreTrainingGuidance.snapshot(args, store: store, reader: reader, now: clock.now)
            let quiet = guidance.safety.noCelebrations
            let read = try await CoreMedals.sync(clock, dismissed: dismissed, quiet: quiet, store: store, reader: reader)
            let a = try await AfterWorkout.read(key, source: source, lastActionTs: (args["lastActionTs"] as? NSNumber)?.intValue, medals: read.records, quiet: quiet,
                                                reader: reader, dismissed: dismissed, timeZone: clock.timeZone)
            let day = WallClock.reading(key.startTs, timeZone: clock.timeZone).day
            let earned = quiet ? nil : MedalCollection.earned(read.standings, on: day, start: key.startTs, person: CoreMedals.person(args))
            // The wearer's switch for badges and records holds for this line too.
            let wanted = (try? await CoreGoalState.read(store: store) { _ in GoalPrefs.motivationEnabled }) ?? true
            return CoreRead.json(CardWire(card: a.card?.rawValue, also: a.also.map(\.rawValue), stop: a.stop.map(stop), bests: a.bests, medals: a.medals, news: wanted ? AfterWorkoutNews(a, earned: earned) : nil, voiceId: a.voiceId))
        } catch { return #"{"error":"read"}"# }
    }

    private static func stop(_ s: ForgottenStop.Suggestion) -> CoreSpan.StopWire {
        CoreSpan.StopWire(suggestion: s, line: CorePhrase.text(StopText.line(s)), unsureText: s.motionKnown ? nil : CorePhrase.text(StopText.unsure))
    }
}
