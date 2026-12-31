import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining

/// What the Training tab opens on (owner 2026-12-31): a photo with today's session, or the words of a day that has none.
///
/// What stands there, in this order: what the followed plan has open today, the first that can be started leading; without a plan
/// what would do today; otherwise the day's words and the free choice. It is never simply the last workout. Everything else that
/// fits today is offered beside it, and the free choice always is.
/// Both phones draw this answer; the photo is somebody of the wearer's sex (`WearerPicture.training`).
///
/// Analysis migration required: no.
struct TrainingHero {
    enum Start {
        /// The followed plan's own session.
        case planned(PlannedDaySession.Item)
        /// What would do today without a plan.
        case suggested(StudioDaySession.Choice)
    }

    struct Option: Identifiable {
        let id: String
        let title: String
        let line: String?
        let photo: String
        let start: Start

        /// A coach day, a football practice or a walking plan has no start of its own: the free choice starts it.
        var needsChoice: Bool {
            if case .planned(let item) = start, case .none = item.start { return true }
            return false
        }
    }

    /// Where the sessions come from: the plan, or a suggestion. Nil without a session.
    var source: String?
    /// The first one leads; empty on a day with nothing to do.
    var options: [Option] = []
    /// What the day says instead of a session. A tap on them opens the day's page: what is gentle enough on a rest day, the pause.
    var words: String?
    /// The photo of a day without a session: the shoes that stay by the door where the day says so, else somebody training.
    var photo: String { options.first?.photo ?? (words == nil ? WearerPicture.training(.strength) : "msg_rest_shoes") }

    /// The plan still has a session open today. The week's line asks this too: another workout done today does not close it.
    var planIsOpen: Bool {
        options.contains { option in if case .planned = option.start { return true } else { return false } }
    }

    /// Two suggestions can carry one name (a walk for the plan, a walk for today): the first one stands for both.
    static func namedOnce(_ options: [Option]) -> [Option] {
        var seen = Set<String>()
        return options.filter { seen.insert($0.title).inserted }
    }

    static func read(_ day: StudioDaySession.Day?, planned: PlannedDaySession.Answer?) -> TrainingHero {
        switch day {
        case .planned?:
            switch planned {
            case .sessions(let items)?:
                let all: [Option] = items.map { Option(id: $0.id, title: $0.title, line: $0.howLong, photo: WearerPicture.training($0.family), start: .planned($0)) }
                let ready: [Option] = all.filter { !$0.needsChoice }
                let choosing: [Option] = all.filter { $0.needsChoice }
                return TrainingHero(source: String(localized: "Today in your plan"), options: ready + choosing)
            case .done?: return TrainingHero(words: DaySessionText.day(.done)?.words)
            case .rest(let words)?: return TrainingHero(words: words)
            case nil: return TrainingHero()
            }
        case .session(let first, let others)?:
            let all: [Option] = ([first] + others).map { choice in
                Option(id: choice.session.id, title: DaySessionText.what(choice).words, line: DaySessionText.howLong(choice).words,
                       photo: WearerPicture.training(choice.family), start: .suggested(choice))
            }
            return TrainingHero(source: String(localized: "Suggested for today"), options: namedOnce(all))
        case let other?: return TrainingHero(words: DaySessionText.day(other)?.words)
        case nil: return TrainingHero()
        }
    }
}
