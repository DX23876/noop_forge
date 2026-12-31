import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The session for a day without a plan on Android (`studio.day.*`) over the shared `StudioController.daySession`.
///
/// Ops: `today` {minutes?, place?} what stands for today: `state` is stop, paused, waiting, planned, done, rest or session, with
/// the session and up to two others. On a planned day `plan` says what the plan has: sessions (`planned`), done or rest; `hero` is the Training tab's head; `start` {session} keeps a strength session as a routine for the logger and answers its
/// id, every other session starts the guided player with what `today` gave.
///
/// Analysis migration required: no.
@MainActor
enum CoreDaySession {
    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        switch op {
        case "studio.day.today":
            if let demo = PlanDemoStates.day(args["demo"] as? String) {
                var out = answer(demo, studio: studio)
                let plan = demo == .planned ? await planned(into: &out, studio: studio, host: host) : nil
                hero(TrainingHero.read(demo, planned: plan), into: &out)
                return CoreStudio.object(out)
            }
            let equipment = (args["equipmentProfiles"] as? String) ?? UserDefaults.standard.string(forKey: EquipmentProfiles.settingsKey)
            let pain = (args["painReports"] as? String) ?? UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey)
            let day = await studio.daySession(guidance: host.guidanceSnapshot, minutes: (args["minutes"] as? NSNumber)?.intValue,
                                              place: (args["place"] as? String).flatMap(PlanIntent.Place.init(rawValue:)),
                                              maxHeartRate: host.maxHeartRate, limits: host.limits,
                                              equipmentProfiles: equipment, painReports: pain, repo: host)
            var out = answer(day, studio: studio)
            let plan = day == .planned ? await planned(into: &out, studio: studio, host: host) : nil
            hero(TrainingHero.read(day, planned: plan), into: &out)
            return CoreStudio.object(out)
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

    /// What the followed plan has for today (`StudioController.plannedDay`): `plan` is sessions, done or rest.
    private static func planned(into out: inout [String: Any], studio: StudioController, host: CoreStudio.Host) async -> PlannedDaySession.Answer? {
        guard let answer = await studio.plannedDay(repo: host) else { return nil }
        switch answer {
        case .done: out["plan"] = "done"; out["text"] = DaySessionText.day(.done).map(CorePhrase.text)
        case .rest(let words): out["plan"] = "rest"; out["text"] = words
        case .sessions(let items):
            out["plan"] = "sessions"
            out["planId"] = studio.active?.id
            out["profile"] = studio.active.flatMap { CoreStudio.encode($0.setup.effectiveProfile(studio.profile)) }
            out["planned"] = items.map { item -> [String: Any] in
                var row: [String: Any] = ["id": item.id, "title": item.title, "photo": StudioKind.photo(item.family)]
                row["howLong"] = item.howLong
                switch item.start {
                case .guided(let session): row["start"] = "guided"; row["session"] = CoreStudio.encode(session)
                case .routine(let routine): row["start"] = "routine"; row["routineId"] = routine.id.uuidString
                case .none: break
                }
                return row
            }
        }
        return answer
    }

    /// The head of the Training tab (`TrainingHero`). An option starts as planned (`id` is its row in `planned`), choose (it
    /// has no start of its own) or suggested (with its `session` for `studio.day.start`).
    private static func hero(_ hero: TrainingHero, into out: inout [String: Any]) {
        var card: [String: Any] = ["photo": hero.photo]
        card["source"] = hero.source
        card["words"] = hero.words
        card["planIsOpen"] = hero.planIsOpen
        card["options"] = hero.options.map { option -> [String: Any] in
            var row: [String: Any] = ["id": option.id, "title": option.title, "photo": option.photo]
            row["line"] = option.line
            switch option.start {
            case .planned: row["start"] = option.needsChoice ? "choose" : "planned"
            case .suggested(let choice): row["start"] = "suggested"; row["session"] = CoreStudio.encode(choice.session)
            }
            return row
        }
        out["hero"] = card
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
