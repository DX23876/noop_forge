import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The session for a day without a plan on Android (`studio.day.*`) over the shared `StudioController.daySession`.
///
/// Ops: `today` {minutes?, place?} what stands for today: `state` is stop, paused, waiting, planned, done, rest or session, with
/// the session and up to two others; `start` {session} keeps a strength session as a routine for the logger and answers its
/// id, every other session starts the guided player with what `today` gave.
///
/// Analysis migration required: no.
@MainActor
enum CoreDaySession {
    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        switch op {
        case "studio.day.today":
            if let demo = PlanDemoStates.day(args["demo"] as? String) { return CoreStudio.object(answer(demo, studio: studio)) }
            let equipment = (args["equipmentProfiles"] as? String) ?? UserDefaults.standard.string(forKey: EquipmentProfiles.settingsKey)
            let pain = (args["painReports"] as? String) ?? UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey)
            let day = await studio.daySession(guidance: host.guidanceSnapshot, minutes: (args["minutes"] as? NSNumber)?.intValue,
                                              place: (args["place"] as? String).flatMap(PlanIntent.Place.init(rawValue:)),
                                              maxHeartRate: host.maxHeartRate, limits: host.limits,
                                              equipmentProfiles: equipment, painReports: pain, repo: host)
            return CoreStudio.object(answer(day, studio: studio))
        case "studio.day.start":
            guard let session = CoreStudio.decode(StudioSession.self, args["session"]) else { return CoreStudio.error("session") }
            guard session.family.isStrength else {
                return CoreStudio.object(["start": "guided", "session": CoreStudio.encode(session) as Any,
                                          "profile": CoreStudio.encode(studio.profile) as Any])
            }
            guard let id = try? await StudioPlanSync.keepDaySession(store: host.reader.store, session, today: studio.today, now: CoreClock(args).now) else {
                return CoreStudio.error("session")
            }
            return CoreStudio.object(["start": "routine", "routineId": id.uuidString])
        default: return nil
        }
    }

    static func answer(_ day: StudioDaySession.Day, studio: StudioController) -> [String: Any] {
        var out: [String: Any] = ["title": CorePhrase.text(DaySessionText.title), "instead": CorePhrase.text(DaySessionText.instead)]
        out["text"] = DaySessionText.day(day).map(CorePhrase.text)
        out["line"] = StudioController.dayLine(day)
        out["startText"] = CorePhrase.text(DaySessionText.start)
        switch day {
        case .stop: out["state"] = "stop"
        case .paused(let p): out["state"] = "paused"; out["seeDoctor"] = p == .doctor
        case .waiting: out["state"] = "waiting"
        case .planned: out["state"] = "planned"
        case .done: out["state"] = "done"
        case .rest(let gentle):
            out["state"] = "rest"
            out["others"] = gentle.map { choice($0, studio: studio) }
        case .session(let first, let others):
            out["state"] = "session"
            out["session"] = choice(first, studio: studio)
            out["others"] = others.map { choice($0, studio: studio) }
            out["restToo"] = CorePhrase.text(DaySessionText.restToo)
        }
        return out
    }

    private static func choice(_ c: StudioDaySession.Choice, studio: StudioController) -> [String: Any] {
        ["what": CorePhrase.text(DaySessionText.what(c)), "howLong": CorePhrase.text(DaySessionText.howLong(c)),
         "howHard": CorePhrase.text(DaySessionText.howHard(c)), "why": CorePhrase.text(DaySessionText.why(c.why)), "whyKey": c.why.rawValue,
         "minutes": c.minutes, "family": c.family.rawValue, "photo": StudioKind.photo(c.family), "symbol": StudioKind.symbol(c.family), "tint": StudioKind.tint(c.family).token, "effort": c.effort.rawValue, "hard": c.effort.isHard,
         "card": CoreStudioKit.sessionCard(c.session, studio: studio), "session": CoreStudio.encode(c.session) as Any]
    }
}
