import Foundation
import StrandCore
import StrandTraining
import WhoopStore

// The test week for strength (`StrengthTestWeek`) on both phones: which exercises are tested, which weights exist, where the
// answers are kept and how the confirmed weights reach the plan.
//
// Analysis migration required: no. The answers are the wearer's input (`raceRecord`, strengthTest).

extension TrainingPreferences {
    /// What can be put on for an exercise where the wearer trains today, in the unit they use: their own weights first, a bar
    /// with their plates, else even steps.
    static func loadable(for equipmentIds: [String]) -> Loadable {
        let ids = equipmentIds.map(TrainingDisplayNames.canonicalEquipment), pounds = weightUnit == .pounds
        if let own = ownedLoads(for: equipmentIds) { return .list(own) }
        if !WeightIncrement.barbellEquipmentIds.isDisjoint(with: ids) {
            let bar = UserDefaults.standard.object(forKey: pounds ? "training.plateCalculator.barLbKg" : "training.plateCalculator.barKg") as? Double
            let plates = (UserDefaults.standard.string(forKey: pounds ? imperialPlatePairsKey : platePairsKey) ?? (pounds ? defaultImperialPlatePairsKg : defaultPlatePairs))
                .split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }.filter { $0 > 0 }
            return .bar(barKg: bar ?? (pounds ? 45 / UnitFormatter.poundsPerKilogram : 20), platePairsKg: plates)
        }
        return .steps(max(0.5, weightStep(for: equipmentIds)))
    }
}

extension StudioController {
    private static let largeMuscles: Set<String> = ["quads", "quadriceps", "hamstrings", "glutes", "lats", "back", "upper_back", "lower_back", "traps"]

    func gear(_ exerciseId: String) -> Loadable {
        TrainingPreferences.loadable(for: exercises.first { $0.id == exerciseId }?.equipmentIds ?? [])
    }

    /// Whether a set of it is counted by an outside weight: only then there is a weight to find.
    private func takesWeight(_ exerciseId: String) -> Bool {
        guard let e = exercises.first(where: { $0.id == exerciseId }) else { return false }
        return e.mode == .weightReps && [.totalExternalLoad, .perImplement, .machineValue].contains(e.effectiveLoadSemantics)
    }

    /// The exercises of the followed plan, else of a full week the engine makes for the place and the equipment.
    func strengthTestLifts(place: PlanIntent.Place, limits: PlanLimits, equipmentProfiles: String?, painReports: String?) async -> [(lift: StrengthTestWeek.Lift, muscle: String?)] {
        var weeks: [StudioSession] = []
        if let active { weeks = active.week(active.weekIndex(of: today) ?? 0) }
        if !weeks.contains(where: { $0.family.isStrength }) {
            let steps = StudioFirstSteps(wish: .strength, minutes: 60, place: place, startedOn: today)
            var b = StudioBuilderState()
            b.goals = steps.wish.goals
            b.setup = steps.setup(experience: profile.experience)
            b.availability = steps.probe(today: today)
            b.openEndedWeeks = StudioFirstSteps.weeks
            var request = b.request(profile: profile, limits: limits, today: today, age: age, preferred: [], equipmentProfiles: equipmentProfiles, painReports: painReports)
            request.startDay = today
            weeks = await solved(request)?.week(0) ?? []
        }
        let held = ExerciseSwap.held(ExerciseSwap.decode(painReports), today: today)
        return weeks.flatMap { s -> [String] in if case .strength(let c) = s.content { return c.exercises.map(\.exerciseId) } else { return [] } }
            .filter { takesWeight($0) && !held.contains($0) }
            .map { id in
                let muscle = exercises.first { $0.id == id }?.primaryMuscleId
                return (.init(exerciseId: id, large: muscle.map(Self.largeMuscles.contains) ?? false), muscle)
            }
    }

    /// The repetitions the plan asks for, the top of the range; ten without a plan.
    func plannedReps(_ exerciseId: String) -> Int {
        guard let active else { return 10 }
        for s in active.week(active.weekIndex(of: today) ?? 0) {
            guard case .strength(let c) = s.content, let e = c.exercises.first(where: { $0.exerciseId == exerciseId }),
                  let work = e.sets.first(where: { $0.kind != .warmup }), let reps = work.repsMax ?? work.repsMin else { continue }
            return min(20, max(3, reps))
        }
        return 10
    }

    /// Takes confirmed weights into the test week and into the followed plan's coming weeks.
    func takeStrengthWeights(_ weights: [String: Double], test: StrengthTestWeek, now: Int, repo: any StudioRepository) async -> StrengthTestWeek {
        var test = test
        for (id, kg) in weights where kg.isFinite && (0.5...500).contains(kg) && test.records.contains(where: { $0.exerciseId == id && !$0.pain }) { test.confirmed[id] = kg }
        if let active {
            let fitted = test.applied(to: active, now: now)
            if fitted != active { await update(fitted, repo: repo) }
        }
        return test
    }
}
