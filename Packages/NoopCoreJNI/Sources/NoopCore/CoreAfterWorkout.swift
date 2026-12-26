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
        /// For `conversation.ask`: ask with it before the card appears on Today.
        var voiceId: String
    }

    /// `deviceId`, `startTs`, `sport`, `source`, `lastActionTs`? and the arguments of `training.guidance`.
    static func read(_ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        guard let key = CoreMeasures.key(args) else { return #"{"error":"args"}"# }
        let clock = CoreClock(args), dismissed = args["dismissedWorkouts"] as? [String] ?? []
        do {
            let guidance = await CoreTrainingGuidance.snapshot(args, store: store, reader: reader, now: clock.now)
            let quiet = guidance.safety.noCelebrations
            let medals = try await Medals.sync(reader: reader, goals: try await CoreMedals.reachedGoals(store: store, timeZone: clock.timeZone), dismissedDetectedSpans: dismissed,
                                               now: clock.now, timeZone: clock.timeZone, quiet: quiet).medals
            let a = try await AfterWorkout.read(key, source: args["source"] as? String ?? "", lastActionTs: (args["lastActionTs"] as? NSNumber)?.intValue, medals: medals, quiet: quiet,
                                                reader: reader, dismissed: dismissed, timeZone: clock.timeZone)
            return CoreRead.json(CardWire(card: a.card?.rawValue, also: a.also.map(\.rawValue), stop: a.stop.map(stop), bests: a.bests, medals: a.medals, voiceId: a.voiceId))
        } catch { return #"{"error":"read"}"# }
    }

    private static func stop(_ s: ForgottenStop.Suggestion) -> CoreSpan.StopWire {
        CoreSpan.StopWire(suggestion: s, line: CorePhrase.text(StopText.line(s)), unsureText: s.motionKnown ? nil : CorePhrase.text(StopText.unsure))
    }
}
