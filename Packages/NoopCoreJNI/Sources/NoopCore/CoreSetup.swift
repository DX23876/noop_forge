import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The first setup for Android (`onboarding.*`): the same pages in the same order (`SetupFlow`), the same words
/// (`SetupText`) and the same answers (`SetupAnswers`) as on the iPhone. Kotlin draws the pages and asks here for
/// everything else.
///
/// Analysis migration required: no.
enum CoreSetup {
    struct Page: Encodable { let id: String, skip: String, progress: Double, skipsAll: Bool, title: String?, line: String?, gesture: String }
    struct Flow: Encodable { let pages: [Page]; let resume: String, later: String }
    struct Choice: Encodable { let id: String, title: String, line: String; var photo: String? = nil }
    struct Value: Encodable { let id: String, title: String, tells: String, appears: String, photo: String }
    struct Person: Encodable { let id: String, name: String, greeting: String, farewell: String, scenes: [Figure.Scene] }
    struct Words: Encodable {
        let labels: [String: String]
        let leadGoals: [Choice], otherGoals: [Choice]
        let experience: [Choice], days: [Choice], places: [Choice], kit: [Choice]
        let values: [Value], people: [Person]
    }
    /// What is stored, and what is to store beside it: `equipment` is nil when the wearer's own selection stays.
    struct Stored: Encodable { let answers: SetupAnswers; let picked: [String]; let homeItems: [String]; let equipment: [String]? }
    struct Goal: Encodable { let metric: String?, target: Int?, text: String? }
    struct End: Encodable { let title: String, line: String; let goal: Goal; let goalTitle: String }

    static func handle(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String? {
        switch op {
        case "onboarding.flow": return CoreRead.json(pages(flow(args), resume: args["resume"] as? String))
        case "onboarding.words": return CoreRead.json(words(args))
        case "onboarding.answers": return CoreRead.json(answers(args))
        case "onboarding.end": return CoreRead.json(await end(args, store: store))
        default: return nil
        }
    }

    private static func device(_ args: [String: Any]) -> SetupDevice {
        SetupDevice(rawValue: args["device"] as? String ?? "") ?? SetupAnswers.load().device ?? .strap
    }

    private static func flow(_ args: [String: Any]) -> SetupFlow {
        SetupFlow(host: .phone, device: device(args), trains: SetupAnswers.load().trains != false, again: args["again"] as? Bool ?? false)
    }

    private static func pages(_ flow: SetupFlow, resume: String?) -> Flow {
        let pages = flow.pages.map { step -> Page in
            let skip: String
            switch flow.skip(step) {
            case .none: skip = "none"
            case .later: skip = "later"
            case .page: skip = "page"
            }
            return Page(id: step.rawValue, skip: skip, progress: flow.progress(step), skipsAll: flow.offersSkipAll(step),
                        title: SetupText.title(step), line: SetupText.line(step), gesture: step.gesture.rawValue)
        }
        return Flow(pages: pages, resume: flow.resume(resume).rawValue, later: flow.afterConnecting.rawValue)
    }

    /// `sex` and `bodyFormulaSex` choose whose pictures stand on the pages, as the profile has them.
    static func words(_ args: [String: Any]) -> Words {
        let person = MedalSeries.Person(sex: args["sex"] as? String ?? "", bodyFormulaSex: args["bodyFormulaSex"] as? String ?? "")
        func goal(_ package: OnboardingPackage) -> Choice {
            Choice(id: package.rawValue, title: SetupText.goal(package), line: package.blurb, photo: SetupText.photo(package, person: person))
        }
        let experience = TrainingExperience.allCases.map { e -> Choice in
            let words = SetupText.experience(e)
            return Choice(id: e.rawValue, title: words.title, line: words.line, photo: SetupText.photo(e, person: person))
        }
        let places = SetupAnswers.Place.allCases.map { p -> Choice in
            let words = SetupText.place(p)
            return Choice(id: p.rawValue, title: words.title, line: words.line, photo: SetupText.photo(p))
        }
        return Words(
            labels: ["skipSetup": SetupText.skipSetup, "noFigure": SetupText.noFigure, "skipPage": SetupText.skipPage, "close": SetupText.close,
                     "again": SetupText.again, "againLine": SetupText.againLine, "noTraining": SetupText.noTraining,
                     "noTrainingLine": SetupText.noTrainingLine, "noTrainingPhoto": SetupText.photo(nil, person: person), "kit": SetupText.kit, "pastHelps": SetupText.pastHelps],
            leadGoals: SetupText.leadGoals.map(goal), otherGoals: SetupText.otherGoals.map(goal), experience: experience,
            days: SetupAnswers.dayOptions.map { Choice(id: "\($0)", title: SetupText.days($0), line: "") }, places: places,
            kit: SetupAnswers.homeKit.map { Choice(id: $0, title: TrainingDisplayNames.equipment($0), line: "") },
            values: SetupValue.allCases.map {
                Value(id: $0.rawValue, title: SetupText.name($0), tells: SetupText.tells($0), appears: SetupText.appears($0),
                      photo: SetupText.photo($0))
            },
            people: Figure.Person.allCases.map {
                Person(id: $0.rawValue, name: $0.name, greeting: SetupText.greeting($0), farewell: SetupText.farewell($0),
                       scenes: Set(SetupStep.allCases.map(\.gesture)).map($0.scene))
            })
    }

    /// Without `set` it only reads. `set` names what was just answered; what it leaves out stays. `equipment` is the
    /// selection Android holds.
    private static func answers(_ args: [String: Any]) -> Stored {
        var a = SetupAnswers.load()
        func stored(_ equipment: [String]?) -> Stored {
            Stored(answers: a, picked: OnboardingPriorities.load().map(\.rawValue), homeItems: a.homeItems.sorted(), equipment: equipment)
        }
        guard let set = args["set"] as? [String: Any] else { return stored(nil) }
        if let picked = set["picked"] as? [String] { OnboardingPriorities.save(picked.compactMap(OnboardingPackage.init(rawValue:))) }
        if let raw = set["device"] as? String { a.device = SetupDevice(rawValue: raw) }
        if let raw = set["experience"] as? String {
            a.experience = TrainingExperience(rawValue: raw)
            a.trains = a.experience != nil
        }
        if let days = (set["days"] as? NSNumber)?.intValue { a.days = days }
        if let raw = set["place"] as? String { a.place = SetupAnswers.Place(rawValue: raw) }
        if let kit = set["kit"] as? [String] { a.kit = kit }
        var store: [String]?
        if set["place"] != nil || set["kit"] != nil {
            store = a.equipmentToStore(current: args["equipment"] as? [String] ?? [])
            if let store { a.writtenEquipment = store }
        }
        a.save()
        return stored(store)
    }

    /// The goal is left out where one of its kind is there already or none fits any more (`canAdd`).
    @MainActor
    private static func end(_ args: [String: Any], store: WhoopStore) async -> End {
        let again = args["again"] as? Bool ?? false
        let next = SetupText.next(device: device(args), connected: args["bonded"] as? Bool ?? false, again: again)
        var proposal = SetupWeeklyGoal.proposal(lead: OnboardingPriorities.load().first?.rawValue, answers: SetupAnswers.load())
        if let wanted = proposal, let metric = PeriodMetric(rawValue: wanted.metric) {
            let goal = PeriodGoal(metric: metric, period: .week, target: Double(wanted.target), threshold: metric.hasThreshold ? metric.defaultThreshold : nil)
            let fits = (try? await CoreGoalState.read(store: store) { $0.periods.canAdd(goal) == nil }) ?? false
            if !fits { proposal = nil }
        }
        return End(title: next.title, line: next.line,
                   goal: Goal(metric: proposal?.metric, target: proposal?.target, text: proposal.map { SetupText.weeklyGoal($0) }),
                   goalTitle: SetupText.weeklyGoal)
    }
}
