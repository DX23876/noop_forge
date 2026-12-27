import Foundation
import StrandCore
import StrandTraining

/// A spoken set as the logger shows it before the one tap that saves it, for both phones: what was understood, what is still
/// asked, and why nothing was. `SpokenSet` reads, `NativeWorkoutEngine.write` puts it into the workout; this gives the words.
///
/// Nothing is saved here, and no number appears that was not said, typed or taken from the last set with a word about it.
///
/// Analysis migration required: no.
enum SpokenSetSheet {
    /// A part the exercise needs and nobody said.
    struct Ask: Codable, Equatable, Identifiable {
        var field: String
        var title: String
        /// Beside the field, "kg".
        var unit: String?
        var decimal: Bool
        var id: String { field }
    }
    struct Choice: Codable, Equatable, Identifiable { var id: String; var title: String }
    struct Card: Codable, Equatable, Identifiable {
        var proposal: SpokenSet.Proposal
        /// "Bench press", or what is corrected.
        var title: String
        /// "80 kg × 8"
        var value: String
        var from: String
        /// Why it asks although everything was said.
        var doubt: String?
        /// Quiet sentences under it: the own unit, what came from the last set, what is not recorded.
        var notes: [String]
        /// "Which exercise?" with the ones it can be. While this is open nothing else is asked.
        var choose: String?
        var choices: [Choice]
        var asks: [Ask]
        var yes: String
        var ready: Bool
        var id: String { value + title + from }
    }
    struct Answer: Codable, Equatable {
        /// One, or several the wearer picks from.
        var cards: [Card] = []
        /// Over several cards.
        var several: String?
        /// Why there is no card.
        var refusal: String?
    }
    struct Words: Codable, Equatable {
        var title = String(localized: "Say your set")
        var listening = String(localized: "Listening")
        var example = String(localized: "For example: \"80 kilos for 8\"")
        var stays = String(localized: "What you say is turned into text on this phone. The sound is not kept.")
        var type = String(localized: "Type instead")
        var speak = String(localized: "Speak instead")
        var again = String(localized: "Say it again")
        var stop = String(localized: "Done speaking")
        var read = String(localized: "Read it")
        var field = String(localized: "Your set")
        var denied = String(localized: "Forge may not listen yet. You can type your set, or allow the microphone and speech recognition in the phone's settings.")
        var settings = String(localized: "Open settings")
        var notSaved = String(localized: "This set could not be saved. Try again.")
        var wrong = String(localized: "That is not a number for a set.")
    }

    private static var unit: SpokenSet.WeightUnit { TrainingPreferences.weightUnit == .pounds ? .lb : .kg }

    /// Everything the phone heard for one sentence, best guess first, read at the row of `entry`.
    static func read(_ heard: [String], draft: WorkoutDraft, entry: UUID?, chosen: String? = nil, exercises: [TrainingExercise], language: String) -> Answer {
        let context = SpokenSet.context(draft: draft, entry: entry, chosen: chosen, exercises: exercises, language: language, unit: unit)
        let answers = SpokenSet.read(alternatives: heard, context: context)
        let cards = answers.compactMap(\.proposal).prefix(4).map { card($0, draft: draft, exercises: exercises) }
        guard cards.isEmpty else {
            return Answer(cards: Array(cards), several: cards.count > 1 ? String(localized: "Which one did you mean?") : nil)
        }
        if case .notUnderstood(let why)? = answers.first { return Answer(refusal: refusal(why)) }
        return Answer(refusal: refusal(.empty))
    }

    /// The card again with a typed number in it; nil when that is none a set can have.
    static func fill(_ proposal: SpokenSet.Proposal, field: String, typed: String, draft: WorkoutDraft, exercises: [TrainingExercise]) -> Card? {
        SpokenSet.Field(rawValue: field).flatMap { proposal.filled($0, typed: typed, unit: unit) }.map { card($0, draft: draft, exercises: exercises) }
    }

    static func card(_ p: SpokenSet.Proposal, draft: WorkoutDraft, exercises: [TrainingExercise]) -> Card {
        let definition = p.exercise.flatMap { e in exercises.first { $0.id == e.id } }
        let last = p.kind == .correctsLast ? SpokenSet.lastDone(in: draft, of: p.exercise?.id) : nil
        let before = last.map { draft.exercises[$0.exercise].sets[$0.set] }
        let semantics = p.exercise.flatMap { e in draft.exercises.last { $0.exerciseId == e.id }?.equipmentSnapshot?.loadSemantics }
        let set = NativeWorkoutEngine.preview(p, over: before, definition: definition, semantics: semantics)
        let name = p.exercise?.title
        var notes: [String] = []
        if let before { notes.append(String(localized: "Before: \(summary(before, said: nil))")) }
        if let weight = p.weight, weight.unit != unit { notes.append(String(localized: "That is \(TrainingPreferences.formattedWeight(weight.kg)).")) }
        if [p.weight?.origin, p.reps?.origin, p.leftReps?.origin, p.rightReps?.origin, p.seconds?.origin].contains(where: { $0 == .lastSet || $0 == .lastSetChanged }) {
            notes.append(String(localized: "From your last set"))
        }
        if p.warmup { notes.append(String(localized: "Warm-up")) }
        if !p.notRecorded.isEmpty {
            notes.append(String(localized: "This exercise doesn't record that: \(p.notRecorded.map(fieldName).joined(separator: ", "))"))
        }
        if p.kind == .newSet, let id = p.exercise?.id, !draft.exercises.contains(where: { $0.exerciseId == id }) {
            notes.append(String(localized: "This exercise is not in your workout yet and is added to it."))
        }
        let asksExercise = p.exercise == nil
        // With no name to go by, the exercises of this workout.
        let choices = p.exerciseChoices.isEmpty ? draft.exercises.compactMap { e in exercises.first { $0.id == e.exerciseId } }.map { Choice(id: $0.id, title: ExerciseNameText.title($0)) }
                                                : p.exerciseChoices.map { Choice(id: $0.id, title: $0.title) }
        var seen: Set<String> = []
        let title = p.kind == .correctsLast ? [name, String(localized: "Correct the last set")].compactMap { $0 }.joined(separator: ": ") : name ?? String(localized: "Add this set")
        return Card(proposal: p, title: title, value: summary(set, said: p.weight), from: String(localized: "Heard: \(p.heard)"),
                    doubt: p.certainty == .likely ? String(localized: "Did I get that right?") : nil, notes: notes,
                    choose: asksExercise ? String(localized: "Which exercise?") : nil, choices: asksExercise ? choices.filter { seen.insert($0.id).inserted } : [],
                    asks: asksExercise ? [] : p.missing.filter { $0 != .exercise && $0 != .effort }.map(ask), yes: String(localized: "Save set"), ready: p.isComplete)
    }

    /// "80 kg × 8 · RPE 8". The weight in the unit it was said in.
    static func summary(_ set: NativeWorkoutSet, said weight: SpokenSet.Weight?) -> String {
        var parts: [String] = []
        if let kg = set.weightKg {
            if let weight, weight.kg == kg { parts.append("\(weight.amount.formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.activeLocale))) \(weight.unit.rawValue)") }
            else { parts.append(TrainingPreferences.formattedWeight(kg)) }
        }
        if let left = set.leftReps, let right = set.rightReps { parts.append(left == right ? String(left) : "\(left) / \(right)") }
        else if let count = set.leftReps ?? set.rightReps ?? set.reps { parts.append(String(count)) }
        if let seconds = set.durationS { parts.append(String(format: "%d:%02d", seconds / 60, seconds % 60)) }
        if let metres = set.distanceM {
            let km = metres >= 1000
            parts.append("\((km ? metres / 1000 : metres).formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.activeLocale))) \(km ? "km" : "m")")
        }
        var text = parts.joined(separator: " × ")
        // One number alone could be anything.
        if parts.count == 1, set.weightKg == nil, set.durationS == nil, set.distanceM == nil { text = "× " + text }
        if let effort = set.effort {
            let rating = "\(effort.scale.rawValue.uppercased()) \(effort.value.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.activeLocale)))"
            text = text.isEmpty ? rating : text + " · " + rating
        }
        return text.isEmpty ? "—" : text
    }

    private static func ask(_ field: SpokenSet.Field) -> Ask {
        switch field {
        case .weight: return Ask(field: field.rawValue, title: String(localized: "How much weight?"), unit: unit.rawValue, decimal: true)
        case .reps: return Ask(field: field.rawValue, title: String(localized: "How many reps?"), decimal: false)
        case .left: return Ask(field: field.rawValue, title: String(localized: "How many reps on the left?"), decimal: false)
        case .right: return Ask(field: field.rawValue, title: String(localized: "How many reps on the right?"), decimal: false)
        case .seconds: return Ask(field: field.rawValue, title: String(localized: "How many seconds?"), unit: "s", decimal: false)
        case .distance: return Ask(field: field.rawValue, title: String(localized: "How many meters?"), unit: "m", decimal: true)
        case .exercise, .effort: return Ask(field: field.rawValue, title: fieldName(field), decimal: false)
        }
    }

    private static func fieldName(_ field: SpokenSet.Field) -> String {
        switch field {
        case .exercise: return String(localized: "Exercise")
        case .weight: return String(localized: "Weight")
        case .reps: return String(localized: "Repetitions")
        case .left: return String(localized: "Left repetitions")
        case .right: return String(localized: "Right repetitions")
        case .seconds: return String(localized: "Time")
        case .distance: return String(localized: "Distance")
        case .effort: return "RPE"
        }
    }

    static func refusal(_ why: SpokenSet.Refusal) -> String {
        switch why {
        case .empty: return String(localized: "I didn't hear anything.")
        case .notASet, .unknownWords: return String(localized: "I didn't understand that as a set.")
        case .unclearNumber: return String(localized: "Is that the weight or the reps? Say both, for example \"80 kilos for 8\".")
        case .severalSets: return String(localized: "One set at a time, please.")
        case .unclearUnit: return String(localized: "Kilograms or pounds?")
        case .noLastSet: return String(localized: "There is no set yet to repeat or correct.")
        case .outOfRange: return String(localized: "That number is too high for a set.")
        }
    }
}
