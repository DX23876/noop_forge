import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The skill ladders as both phones show them, in finished words, and what can be done with a step.
///
/// Analysis migration required: no. A step goes into a routine only on the wearer's tap.
struct SkillLadderCard: Codable, Equatable, Identifiable {
    struct Step: Codable, Equatable, Identifiable {
        var id: String
        var number: Int
        var name: String
        var mark: String
        var state: String?
        /// `done`, `now`, `later`.
        var stands: String
        /// Days met and days needed.
        var days: Int
        var needed: Int
    }

    /// `SkillLadder`.
    var id: String
    var name: String
    var photo: String
    var share: Double
    var reached: Bool
    var started: Bool
    /// "Step 2 of 5", or that it is reached.
    var line: String
    /// The name of the step now.
    var nowName: String
    var since: String?
    var steps: [Step]

    static func make(_ p: SkillLadders.Progress, person: MedalSeries.Person?, exercises: [TrainingExercise]) -> SkillLadderCard {
        let titles = Dictionary(exercises.map { ($0.id, $0.title) }, uniquingKeysWith: { a, _ in a })
        let steps = p.steps.enumerated().map { n, s -> Step in
            let now = n == p.current && !p.reached
            return Step(id: s.exerciseId, number: n + 1, name: SkillLadderText.step(s.exerciseId, english: titles[s.exerciseId] ?? s.exerciseId),
                        mark: SkillLadderText.mark(s).words, state: now ? SkillLadderText.state(s).words : nil,
                        stands: s.passed ? "done" : (now ? "now" : "later"), days: s.days, needed: s.needed)
        }
        let turn: MedalSeries.Person = [.pullUp, .dip, .handstand].contains(p.ladder) ? .woman : .man
        return SkillLadderCard(id: p.ladder.rawValue, name: SkillLadderText.name(p.ladder).words, photo: photo(p.ladder) + "_" + (person ?? turn).rawValue,
                               share: p.share, reached: p.reached, started: p.started,
                               line: p.reached ? SkillLadderText.reached.words : SkillLadderText.stepOf(p.current + 1, p.steps.count).words,
                               nowName: steps.indices.contains(p.current) ? steps[p.current].name : "",
                               since: p.reachedOn.map { SkillLadderText.since(StudioDateText.dayOfMonth($0)).words }, steps: steps)
    }

    private static func photo(_ l: SkillLadder) -> String {
        switch l {
        case .pullUp: return "pullup"
        case .pushUp: return "pushup"
        case .dip: return "dip"
        case .pistol: return "pistol"
        case .handstand: return "handstand"
        }
    }

    /// The ladders for the page: the one worked on first, the reached ones last, else the fixed order.
    static func sorted(_ all: [SkillLadders.Progress]) -> [SkillLadders.Progress] {
        let first = SkillLadders.latest(all)?.ladder
        func rank(_ p: SkillLadders.Progress) -> Int { p.ladder == first ? 0 : (p.reached ? 3 : (p.started ? 1 : 2)) }
        return all.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map(\.element)
    }
}

enum SkillLadderActions {
    /// A workout of the wearer's own that a step can go into. `has`: the step is in it already.
    struct Workout: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var has: Bool
    }

    static func workouts(_ p: SkillLadders.Progress, store: WhoopStore) async -> [Workout] {
        let step = p.ladder.steps[p.current]
        return await own(store).map { r in Workout(id: r.id.uuidString, title: r.title, has: r.exercises.contains { step.holds($0.exerciseId) }) }
    }

    /// Puts the step of now into a workout. False when that was not possible.
    static func add(_ p: SkillLadders.Progress, to id: String, store: WhoopStore, now: Int) async -> Bool {
        guard let routine = await own(store).first(where: { $0.id.uuidString == id }),
              var placed = SkillLadders.placed(p.ladder, step: p.current, in: routine) else { return false }
        placed.updatedAt = now
        return (try? await store.upsertTrainingRoutine(placed)) != nil
    }

    /// The step on its own, as a routine the logger starts.
    static func start(_ p: SkillLadders.Progress, today: String, store: WhoopStore, now: Int) async -> UUID? {
        let session = SkillLadders.session(p, title: SkillLadderText.name(p.ladder).words, weekday: StudioDay.weekday(today) ?? .monday)
        return (try? await StudioPlanSync.keepDaySession(store: store, session, today: today, addsSets: false, now: now)) ?? nil
    }

    /// The wearer's own workouts, without those a Studio plan writes itself: a step put in there would be gone with the next week.
    private static func own(_ store: WhoopStore) async -> [TrainingRoutine] {
        let carriers = Set(((try? await store.trainingPrograms()) ?? []).filter(StudioPlanSync.isCarrier).map(\.id))
        return ((try? await store.trainingRoutines()) ?? []).filter { r in !(r.programId.map(carriers.contains) ?? false) }
    }
}
