import Foundation
import StrandCore
import StrandTraining

// What a pause of the training says about itself, on its own page and on the plan's card, for both phones. The sentences about
// the way back are the core's (`PlanPauseText`); this adds the days.
//
// Analysis migration required: no.

enum PlanPauseWords {
    static func day(_ key: String) -> String { "\(StudioDateText.weekday(key)) \(StudioDateText.dayOfMonth(key))" }

    /// "Paused since Mon 15 Dec, back on Fri 19 Dec". With fever or chest complaints no day is named.
    static func head(_ s: PlanPauseBook.State) -> String {
        let from = day(s.pause.from), back = s.pause.back.map(day)
        switch s.phase {
        case .planned:
            return back.map { String(localized: "Pause from \(from), back on \($0)") } ?? String(localized: "Pause from \(from)")
        case .paused:
            return back.map { String(localized: "Paused since \(from), back on \($0)") } ?? String(localized: "Paused since \(from)")
        case .wayBack, .over:
            return back.map { String(localized: "Back since \($0)") } ?? String(localized: "Paused since \(from)")
        }
    }

    /// What it means for the plan, the return and the race, one sentence each. The doctor's sentence stands alone.
    static func follows(_ s: PlanPauseBook.State) -> [String] {
        guard !s.pause.seeDoctor else { return [PlanPauseText.doctor.words] }
        var out = [PlanPauseText.plan(s)?.words, PlanPauseText.wayBack(s)?.words].compactMap { $0 }
        if s.phase != .wayBack, let next = s.next { out.append(String(localized: "Your next session: \(day(next))")) }
        if s.phase == .wayBack, let until = s.easyUntil { out.append(String(localized: "Easier days until \(day(until))")) }
        if s.rebuild { out.append(PlanPauseText.rebuild.words) }
        return out
    }

    /// The quiet line under a way back: where the numbers come from.
    static func note(_ s: PlanPauseBook.State) -> String? { s.ease.isEmpty || s.pause.seeDoctor ? nil : PlanPauseText.assumption.words }

    /// What the plan's card says while a pause holds it or while it comes back gently; nil for a plan that simply runs.
    struct CardNote {
        /// On the photo, in place of the week.
        let head: String
        /// In place of today's sessions.
        let text: String
        /// The way out of the pause: "I am back" or "A doctor has cleared me". Nil on the way back.
        let button: String?
        /// Today has sessions all the same: the pause goes around an injured area, or the plan is on its way back.
        let trains: Bool
    }

    static func card(_ plan: StudioPlan, today: String) -> CardNote? {
        guard let entry = (plan.pauses ?? []).last(where: { $0.pause.covers(today) || $0.pause.rounds(on: today) > 0 }) else { return nil }
        let s = PlanPauseBook.state(entry.pause, plan: plan, today: today)
        if s.phase == .wayBack {
            let week = plan.weekIndex(of: today).map { String(localized: "Week \($0 + 1) of \(plan.totalWeeks)") + " · " } ?? ""
            return CardNote(head: week + String(localized: "Coming back gently"), text: follows(s).last ?? "", button: nil, trains: true)
        }
        let button = entry.pause.seeDoctor ? PlanPauseText.cleared.words : PlanPauseText.imBack.words
        return CardNote(head: head(s), text: follows(s).joined(separator: " "), button: button, trains: entry.around && !entry.pause.seeDoctor)
    }
}
