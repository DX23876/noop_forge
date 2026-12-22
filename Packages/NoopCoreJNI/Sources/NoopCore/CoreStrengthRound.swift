import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The second strength round for the Android screens (`training.round.*`): what is offered today, the answers, the
/// questions after a session, structure changes, changes that can be taken back, the exercise search, the training max
/// and strength for endurance. The rules are `StrengthRound`'s and the package's; this only carries arguments.
///
/// Analysis migration required: no.
enum CoreStrengthRound {
    static func perform(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String? {
        func string(_ key: String) -> String? { args[key] as? String }
        func uuid(_ key: String) -> UUID? { string(key).flatMap(UUID.init(uuidString:)) }
        func int(_ key: String) -> Int? { (args[key] as? NSNumber)?.intValue }
        func ok(_ done: Bool) -> String { done ? #"{"ok":true}"# : #"{"ok":false}"# }
        let today = StoreReader.localDayKey(Date())
        let now = Int(Date().timeIntervalSince1970)

        switch op {
        case "training.round.offers":
            return CoreRead.json(await StrengthRound.offers(store: store, history: await history(store, reader, args)))
        case "training.round.takeDay":
            guard let choice = string("choice").flatMap(StrengthAdjustments.DayChoice.init(rawValue:)) else { return ok(false) }
            StrengthRound.change { $0.take(day: today, choice: choice, offerId: string("offerId")) }
            return ok(true)
        case "training.round.takeDayBack":
            StrengthRound.change { $0.takeBack(day: today) }
            return ok(true)
        case "training.round.ease":
            guard let id = string("exerciseId") else { return ok(false) }
            StrengthRound.change { $0.ease(id, from: today, offerId: string("offerId")) }
            return ok(true)
        case "training.round.stopEasing":
            guard let id = string("exerciseId") else { return ok(false) }
            StrengthRound.change { $0.stopEasing(id) }
            return ok(true)
        case "training.round.acceptDose":
            guard let offer = decode(MuscleDoseOffer.self, args["offer"]) else { return ok(false) }
            StrengthRound.change { $0.accept(offer, today: today) }
            return ok(true)
        case "training.round.resetDose":
            guard let program = uuid("programId"), let muscle = string("muscleId") else { return ok(false) }
            StrengthRound.change { $0.resetDose(programId: program, muscleId: muscle) }
            return ok(true)
        case "training.round.decline":
            guard let id = string("offerId") else { return ok(false) }
            StrengthRound.change { $0.decline(id, today: today) }
            return ok(true)

        case "training.round.questions":
            guard let id = uuid("workoutId") else { return "[]" }
            return CoreRead.json(await StrengthRound.questions(store: store, workoutId: id))
        case "training.round.answerQuestion":
            guard let answer = decode(MuscleSessionFeedback.self, args["answer"]) else { return ok(false) }
            return ok((try? await store.saveMuscleFeedback(answer)) == true)
        case "training.round.structure":
            guard let id = uuid("workoutId") else { return "null" }
            return CoreRead.json(await StrengthRound.structure(store: store, workoutId: id))
        case "training.round.applyStructure":
            guard let id = uuid("workoutId"), let chosen = args["changes"] as? [String],
                  let change = await StrengthRound.applyStructure(store: store, workoutId: id, chosen: Set(chosen))
            else { return ok(false) }
            return CoreRead.json(Applied(ok: true, changeId: change.uuidString))
        case "training.round.changes":
            return CoreRead.json(((try? await store.trainingChanges()) ?? []).map {
                Undoable(id: $0.id.uuidString, at: $0.at, source: $0.source.rawValue,
                         routineIds: $0.routinesAfter.map(\.id.uuidString), planId: $0.planId)
            })
        case "training.round.undoChange":
            guard let id = uuid("id") else { return ok(false) }
            return ok((try? await store.undoTrainingChange(id: id, now: now)) == true)

        case "training.round.search":
            let library = (try? await store.trainingExercises()) ?? []
            return CoreRead.json(ExerciseSearch.ranked(string("query") ?? "", in: library,
                                                       recent: Set(args["recent"] as? [String] ?? []),
                                                       limit: int("limit") ?? 60).map(\.id))
        case "training.round.trainingMax":
            guard let exercise = ((try? await store.trainingExercises()) ?? []).first(where: { $0.id == string("exerciseId") })
            else { return "null" }
            let resolved = await history(store, reader, args)
            let days = TrainingHistoryWindow.allDays
            let workouts = (try? await store.nativeWorkouts(from: now - days * 86_400, to: now + 86_400)) ?? []
            let library = (try? await store.trainingExercises()) ?? []
            return CoreRead.json(StrengthRound.trainingMax(
                exercise: exercise, plan: decode(TrainingMaxPlan.self, args["plan"]),
                performance: TrainingPerformanceHistory(native: workouts, resolved: resolved, exercises: library)))
        case "training.round.endurance":
            // Preview, and with "create" the routines saved to the library: `titles` name them, the mobility session last.
            guard let sport = string("sport").flatMap(EnduranceStrength.Sport.init(rawValue:)) else { return "null" }
            let phase = string("phase").flatMap(EnduranceStrength.Phase.init(rawValue:))
                ?? EnduranceStrength.phase(daysToRace: int("daysToRace"))
            let gear = string("gear").flatMap(EnduranceStrength.Gear.init(rawValue:)) ?? .gym
            let library = Dictionary(((try? await store.trainingExercises()) ?? []).map { ($0.id, $0) },
                                     uniquingKeysWith: { a, _ in a })
            let titles = args["titles"] as? [String] ?? []
            var routines = EnduranceStrength.routines(sport, phase: phase, gear: gear, library: library, titles: titles, now: now)
            if args["mobility"] as? Bool == true {
                routines.append(EnduranceStrength.mobilityRoutine(sport, library: library, title: titles.last ?? "", now: now))
            }
            if args["create"] as? Bool == true {
                for routine in routines where (try? await store.upsertTrainingRoutine(routine)) == nil { return ok(false) }
            }
            return CoreRead.json(Endurance(phase: phase, prescription: EnduranceStrength.prescription(sport, phase: phase),
                                           routines: routines))
        case "training.round.clock":
            return CoreRead.json(await clock(store: store, now: int("now") ?? now))
        default:
            return nil
        }
    }

    private struct Applied: Encodable { let ok: Bool; let changeId: String }
    private struct Undoable: Encodable {
        let id: String
        let at: Int
        let source: String
        let routineIds: [String]
        let planId: String?
    }
    private struct Endurance: Encodable {
        let phase: EnduranceStrength.Phase
        let prescription: EnduranceStrength.Prescription
        let routines: [TrainingRoutine]
    }

    /// What the running clocks read: each circuit of the draft, the timer, and the repetition a held set is at. The
    /// draft's timer keeps every start, so the reading survives the app being closed.
    struct Clock: Encodable {
        struct Circuit: Encodable {
            let groupId: String
            let run: CircuitRun
            let moment: CircuitMoment?
        }
        let circuits: [Circuit]
        let timerRemaining: Int?
        let timerOver: Int?
        let hold: RepetitionHold.Moment?
        let rules: RestTimerRules
    }

    static func clock(store: WhoopStore, now: Int) async -> Clock? {
        guard let draft = (try? await store.workoutDraft()) ?? nil else { return nil }
        let rules = TrainingPreferences.restRules
        let circuits = (draft.circuits ?? []).map { run in
            Clock.Circuit(groupId: run.plan.groupId.uuidString, run: run, moment: CircuitClock.moment(
                run, stations: draft.exercises.filter { $0.supersetId == run.plan.groupId }.count,
                pauses: draft.pauseIntervals ?? [], now: now))
        }
        let reading = draft.timer.map { rules.reading($0, now: now) }
        var hold: RepetitionHold.Moment?
        if let timer = draft.timer, timer.kind == .timedSet,
           let set = draft.exercises.first(where: { $0.id == timer.exerciseId })?.sets.first(where: { $0.id == timer.setId }),
           let holdS = set.holdPerRepS, let reps = ProgressionReference.reps(of: set) {
            hold = RepetitionHold(reps: reps, holdS: holdS).moment(elapsed: NativeWorkoutEngine.timedSeconds(timer, now: now))
        }
        return Clock(circuits: circuits, timerRemaining: reading?.remaining, timerOver: reading?.over, hold: hold, rules: rules)
    }

    private static func history(_ store: WhoopStore, _ reader: StoreReader, _ args: [String: Any]) async -> ResolvedStrengthHistory {
        let now = Int(Date().timeIntervalSince1970), days = TrainingHistoryWindow.allDays
        return await StrengthHistoryReader.read(store: store, days: days) {
            await TrainingSessionResolver.read(reader: reader, from: now - days * 86_400, to: now + 86_400,
                                               dismissedDetectedSpans: args["dismissedWorkouts"] as? [String] ?? [])
        }
    }

    /// `value` as `T`: an object or its JSON text.
    static func decode<T: Decodable>(_ type: T.Type, _ value: Any?) -> T? {
        let data = (value as? String).map { Data($0.utf8) }
            ?? (value as? [String: Any]).flatMap { try? JSONSerialization.data(withJSONObject: $0) }
        return data.flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}

extension CoreTraining {
    /// The draft changes of the second strength round for `training.changeDraft`: timed sets, supersets of any members,
    /// circuits and the hold per repetition. False when `args` names none of them or the engine refused it.
    static func changeStrengthRound(_ draft: inout WorkoutDraft, args: [String: Any],
                                    now: Int = Int(Date().timeIntervalSince1970)) -> Bool {
        func uuid(_ key: String) -> UUID? { (args[key] as? String).flatMap(UUID.init(uuidString:)) }
        func int(_ key: String) -> Int? { (args[key] as? NSNumber)?.intValue }
        do {
            switch args["change"] as? String {
            case "startTimedSet":
                guard let exercise = uuid("exercise"), let set = uuid("set") else { return false }
                return try NativeWorkoutEngine.startTimedSet(set, ofExercise: exercise, in: &draft, now: now)
            case "finishTimedSet":
                // The set is ticked off with the time it was held; the rest runs on the page.
                guard let place = NativeWorkoutEngine.finishTimedSet(in: &draft, now: now) else { return false }
                draft.exercises[place.exercise].sets[place.set].isCompleted = true
            case "holdPerRep":
                guard let exercise = uuid("exercise"), let set = uuid("set"),
                      let e = draft.exercises.firstIndex(where: { $0.id == exercise }),
                      let s = draft.exercises[e].sets.firstIndex(where: { $0.id == set }) else { return false }
                draft.exercises[e].sets[s].holdPerRepS = int("seconds").flatMap { $0 > 0 ? min(60, $0) : nil }
            case "formSuperset":
                let members = (args["exercises"] as? [String] ?? []).compactMap(UUID.init(uuidString:))
                try NativeWorkoutEngine.formSuperset(members, in: &draft)
            case "setCircuit":
                guard let plan = CoreStrengthRound.decode(CircuitPlan.self, args["circuit"]) else { return false }
                try NativeWorkoutEngine.setCircuit(plan, in: &draft)
            case "removeCircuit":
                guard let group = uuid("group") else { return false }
                NativeWorkoutEngine.removeCircuit(of: group, in: &draft)
            case "startCircuit":
                guard let group = uuid("group") else { return false }
                try NativeWorkoutEngine.startCircuit(group, in: &draft, now: now)
            case "logRound":
                guard let group = uuid("group") else { return false }
                try NativeWorkoutEngine.logCircuitRound(group, in: &draft, now: now)
            case "undoRound":
                guard let group = uuid("group") else { return false }
                try NativeWorkoutEngine.undoCircuitRound(group, in: &draft)
            case "finishCircuit":
                guard let group = uuid("group") else { return false }
                try NativeWorkoutEngine.finishCircuit(group, extraReps: int("extraReps"), in: &draft, now: now)
            default:
                return false
            }
            return true
        } catch {
            return false
        }
    }
}
