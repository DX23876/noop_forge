// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-running-strings.md until the catalogue has them)
import Foundation
import StrandTraining

/// The words of the session for a day without a plan (`StudioDaySession`), for both phones: what, how long, how hard and
/// why, one short sentence each.
///
/// Analysis migration required: no. Words only.
public enum DaySessionText {
    public static let title = CatalogPhrase("daySession.title", "Your session for today")
    public static let instead = CatalogPhrase("daySession.instead", "Or this instead")
    public static let restToo = CatalogPhrase("daySession.restToo", "Resting today is fine too.")
    public static let start = CatalogPhrase("daySession.start", "Start")

    public static func day(_ d: StudioDaySession.Day) -> CatalogPhrase? {
        switch d {
        case .stop: return CatalogPhrase("daySession.stop", "No session today. Have the warning sign looked at first.")
        case .paused(.doctor): return PlanPauseText.doctor
        case .paused(.away): return CatalogPhrase("daySession.paused", "Your training is paused. Nothing is asked of you until you are back.")
        case .waiting: return CatalogPhrase("daySession.waiting", "Your session comes once your night is read.")
        case .planned: return CatalogPhrase("daySession.planned", "You follow a plan. It has your sessions.")
        case .done: return CatalogPhrase("daySession.done", "You trained today. That is enough.")
        case .rest: return CatalogPhrase("daySession.rest", "Rest is today's session. Your body uses it to get stronger.")
        case .session: return nil
        }
    }

    public static func what(_ c: StudioDaySession.Choice) -> CatalogPhrase {
        let hard = c.effort.isHard
        switch c.family {
        case .running: return hard ? CatalogPhrase("daySession.what.runHard", "A run with fast parts") : CatalogPhrase("daySession.what.run", "An easy run")
        case .cycling: return hard ? CatalogPhrase("daySession.what.rideHard", "A ride with hard parts") : CatalogPhrase("daySession.what.ride", "An easy ride")
        case .swimming: return hard ? CatalogPhrase("daySession.what.swimHard", "A swim with fast parts") : CatalogPhrase("daySession.what.swim", "An easy swim")
        case .rowing: return hard ? CatalogPhrase("daySession.what.rowHard", "Rowing with hard parts") : CatalogPhrase("daySession.what.row", "Easy rowing")
        case .hiking: return CatalogPhrase("daySession.what.hike", "A hike")
        case .strength: return CatalogPhrase("daySession.what.strength", "Strength training")
        case .mobility: return CatalogPhrase("daySession.what.mobility", "Mobility exercises")
        default: return c.effort == .steady ? CatalogPhrase("daySession.what.briskWalk", "A brisk walk") : CatalogPhrase("daySession.what.walk", "A relaxed walk")
        }
    }

    /// A followed plan with nothing for today and no next session to name.
    public static let planRest = CatalogPhrase("daySession.planRest", "Today is a rest day in your plan.")

    public static func howLong(_ c: StudioDaySession.Choice) -> CatalogPhrase { about(minutes: c.minutes) }
    public static func about(minutes: Int) -> CatalogPhrase { CatalogPhrase("daySession.long", "About %lld minutes.", [.int(minutes)]) }

    public static func howHard(_ c: StudioDaySession.Choice) -> CatalogPhrase {
        switch c.family {
        case .strength: return CatalogPhrase("daySession.hard.strength", "End each set when you could still do two or three more.")
        case .mobility: return CatalogPhrase("daySession.hard.mobility", "Gently, and never into pain.")
        default: break
        }
        if c.effort.isHard { return CatalogPhrase("daySession.hard.hard", "In the hard parts you only get a few words out, in between it is easy.") }
        switch c.effort {
        case .recovery: return CatalogPhrase("daySession.hard.recovery", "Very easy, it should feel like almost nothing.")
        case .easy: return CatalogPhrase("daySession.hard.easy", "Easy enough to talk in whole sentences.")
        default: return CatalogPhrase("daySession.hard.steady", "Brisk enough to breathe deeper, and you can still talk.")
        }
    }

    public static func why(_ w: StudioDaySession.Why) -> CatalogPhrase {
        switch w {
        case .easyDay: return CatalogPhrase("daySession.why.easyDay", "Today is a day to take it easy.")
        case .otherLane: return CatalogPhrase("daySession.why.otherLane", "You did a lot of the other kind lately, so today it is this one's turn.")
        case .readyForHard: return CatalogPhrase("daySession.why.readyForHard", "You are rested and your last hard session was some days ago.")
        case .strengthWaited: return CatalogPhrase("daySession.why.strengthWaited", "Your muscles have had time to recover since your last strength training.")
        case .strengthFirst: return CatalogPhrase("daySession.why.strengthFirst", "You have not done any strength training for a while.")
        case .cardioWaited: return CatalogPhrase("daySession.why.cardioWaited", "You have not done this for some days.")
        case .usualSport: return CatalogPhrase("daySession.why.usualSport", "This is what you usually do, at a length you know.")
        case .firstSteps: return CatalogPhrase("daySession.why.firstSteps", "A good way to begin while the app gets to know you.")
        case .smallRoom: return CatalogPhrase("daySession.why.smallRoom", "Shorter than usual, because you did a lot this week.")
        }
    }
}
