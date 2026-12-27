// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation
import StrandTraining

/// The words of a pause (`PlanPauseBook`). Dates stand beside them as data.
public enum PlanPauseText {
    public static let title = CatalogPhrase("planPause.title", "Pause training")
    public static let explain = CatalogPhrase("planPause.explain", "Your plan waits for you. Days in a pause do not count as missed.")
    public static let openEnd = CatalogPhrase("planPause.openEnd", "Until I am back")
    public static let areas = CatalogPhrase("planPause.areas", "Which area is injured?")
    public static let askDoctor = CatalogPhrase("planPause.askDoctor", "I have a fever or chest complaints")
    public static let imBack = CatalogPhrase("planPause.back", "I am back")
    public static let cleared = CatalogPhrase("planPause.cleared", "A doctor has cleared me")
    public static let undo = CatalogPhrase("planPause.undo", "Take the pause back")
    /// The only sentence with fever or chest complaints.
    public static let doctor = CatalogPhrase("planPause.doctor", "Please see a doctor before you train again.")
    public static let rebuild = CatalogPhrase("planPause.rebuild", "You were away for a while. Look at your plan again to see whether it still fits.")
    public static let unknown = CatalogPhrase("planPause.unknownExercises", "The app does not know which muscles these exercises use. Decide for yourself whether to leave them out.")
    public static let assumption = CatalogPhrase("planPause.assumption", "A rule of thumb, not medical advice. Go by how you feel.")

    public static func reason(_ r: PlanPause.Reason) -> CatalogPhrase {
        switch r {
        case .ill: return CatalogPhrase("planPause.reason.ill", "Ill")
        case .injured: return CatalogPhrase("planPause.reason.injured", "Injured")
        case .travelling: return CatalogPhrase("planPause.reason.travelling", "Travelling")
        case .other: return CatalogPhrase("planPause.reason.other", "Something else")
        }
    }

    public static func plan(_ s: PlanPauseBook.State) -> CatalogPhrase? {
        switch s.plan {
        case .none: return nil
        case .waits: return CatalogPhrase("planPause.plan.waits", "Your plan goes on where you left it.")
        case .goesOn: return CatalogPhrase("planPause.plan.goesOn", "The pause is short, so your plan goes on as it stands.")
        case .raceStays: return CatalogPhrase("planPause.plan.raceStays", "Your race keeps its date, so your plan cannot wait. The weeks in between go by without you.")
        case .around: return CatalogPhrase("planPause.plan.around", "Sessions that do not load the injured area stay in your plan.")
        }
    }

    /// How the return begins, nil when it is as before or a doctor comes first.
    public static func wayBack(_ s: PlanPauseBook.State) -> CatalogPhrase? {
        guard !s.pause.seeDoctor, s.pause.back != nil else { return nil }
        let days = s.ease.reduce(0) { $0 + $1.days }
        guard days > 0 else { return CatalogPhrase("planPause.wayBack.none", "You go on as before.") }
        return s.ease.first?.rounds == 2 ? CatalogPhrase("planPause.wayBack.deep", "The first %lld days are easy: first about half of your training, then about three quarters.", [.int(days)])
            : CatalogPhrase("planPause.wayBack.light", "The first %lld days are easy, with about three quarters of your training.", [.int(days)])
    }

    public static func refusal(_ r: PlanPauseBook.Refusal) -> CatalogPhrase {
        switch r {
        case .alreadyPaused: return CatalogPhrase("planPause.refusal.already", "There is already a pause on these days.")
        case .dates: return CatalogPhrase("planPause.refusal.dates", "The day you are back has to be after your first day off.")
        case .seeDoctor: return doctor
        case .notFound: return CatalogPhrase("planPause.refusal.notFound", "This pause no longer exists.")
        }
    }
}
