import Foundation

/// Reads one spoken or typed strength set ("80 kilos for 8", "same again", "last one was 7") into a proposal.
///
/// Speech recognition is the phone's work; this gets its text. The answer is only ever a proposal: nothing is saved,
/// and a number that was not said is never made up. What comes from the last set says so (`Origin`), and what is still
/// missing is listed. Where a sentence holds anything beyond a set (a question, another subject, a number whose meaning
/// is open) the whole of it is "not understood", since half a sentence is how a wrong set gets logged.
///
/// Analysis migration required: no.
public enum SpokenSet {
    public enum WeightUnit: String, Codable, Sendable, CaseIterable {
        case kg, lb
        public var kilograms: Double { self == .kg ? 1 : 0.45359237 }
    }

    /// Where a value comes from.
    public enum Origin: String, Codable, Sendable {
        case said
        /// Taken from the last set, because the wearer said "the same".
        case lastSet
        /// The last set's weight plus or minus what was said.
        case lastSetChanged
    }

    public enum Field: String, Codable, Sendable, CaseIterable {
        case exercise, weight, reps, left, right, seconds, distance, effort
    }

    public enum Kind: String, Codable, Sendable {
        case newSet
        /// Corrects the set logged last; only the values present change.
        case correctsLast
    }

    /// `likely`: an assumption was needed, for example two bare numbers read as weight and repetitions, or a misspelt
    /// exercise. The page should show it more openly as a question.
    public enum Certainty: String, Codable, Sendable { case clear, likely }

    public struct Weight: Codable, Equatable, Sendable {
        /// What gets stored. For a bodyweight exercise it is the added weight.
        public var kg: Double
        /// The amount in the unit it was said in, or the wearer's own unit when none was said.
        public var amount: Double
        public var unit: WeightUnit
        public var origin: Origin
    }

    public struct Count: Codable, Equatable, Sendable {
        public var value: Int
        public var origin: Origin
    }

    /// An exercise a name could mean.
    public struct Exercise: Codable, Equatable, Sendable {
        public var id: String
        /// The name in the language of the call.
        public var title: String
    }

    public struct Proposal: Codable, Equatable, Sendable {
        public var kind: Kind
        /// The exercise this set belongs to: the one named, or the open one. Nil when none is open and none, or more
        /// than one, fits.
        public var exercise: Exercise?
        /// True when the exercise was named in the sentence.
        public var exerciseWasNamed: Bool
        /// Filled when the name fits several exercises, best first. The page asks which.
        public var exerciseChoices: [Exercise]
        public var weight: Weight?
        /// The wearer said that no weight was used.
        public var bodyweightOnly: Bool
        public var reps: Count?
        public var leftReps: Count?
        public var rightReps: Count?
        public var seconds: Count?
        public var metres: Double?
        public var effort: TrainingEffortRating?
        public var warmup: Bool
        /// What the exercise still needs before the set can be saved. Empty for a correction.
        public var missing: [Field]
        /// Values that were said but that this exercise does not record.
        public var notRecorded: [Field]
        public var certainty: Certainty
        /// The recogniser's text this was read from.
        public var heard: String
    }

    public enum Refusal: String, Codable, Sendable {
        case empty
        /// A question, a refusal or another subject.
        case notASet
        /// Words that are neither part of a set nor an exercise.
        case unknownWords
        /// A number whose meaning is open ("8" while an exercise with weight is open), or two values for one thing.
        case unclearNumber
        /// More than one set in one sentence ("3 sets of 10").
        case severalSets
        /// "Pfund", "livre" and "斤" mean different weights to different people.
        case unclearUnit
        /// "Same again" or "last one was" without a set to refer to.
        case noLastSet
        /// Beyond what a set can hold (RPE 14, 5000 kg).
        case outOfRange
    }

    public enum Answer: Equatable, Sendable {
        case proposal(Proposal)
        case notUnderstood(Refusal)

        public var proposal: Proposal? { if case .proposal(let value) = self { return value } else { return nil } }
    }

    /// What is open while somebody speaks.
    public struct Context: Sendable {
        public var language: String
        /// The wearer's own weight unit, used when none is said.
        public var unit: WeightUnit
        /// Every exercise a name may mean.
        public var exercises: [TrainingExercise]
        public var currentExerciseId: String?
        /// The set done last, of `lastSetExerciseId`.
        public var lastSet: NativeWorkoutSet?
        public var lastSetExerciseId: String?
        /// Exercises the wearer trains; they win between equal names.
        public var recentExerciseIds: Set<String>

        public init(language: String, unit: WeightUnit, exercises: [TrainingExercise], currentExerciseId: String? = nil,
                    lastSet: NativeWorkoutSet? = nil, lastSetExerciseId: String? = nil, recentExerciseIds: Set<String> = []) {
            self.language = language; self.unit = unit; self.exercises = exercises
            self.currentExerciseId = currentExerciseId; self.lastSet = lastSet
            self.lastSetExerciseId = lastSetExerciseId ?? (lastSet == nil ? nil : currentExerciseId)
            self.recentExerciseIds = recentExerciseIds
        }
    }

    /// Several answers for the alternatives a recogniser offers, best first and without repeats. More than one means
    /// that the alternatives disagree, and the page lets the wearer pick instead of taking the first.
    public static func read(alternatives: [String], context: Context) -> [Answer] {
        let answers = alternatives.prefix(8).map { read($0, context: context) }
        var out: [Answer] = []
        for answer in answers {
            guard case .proposal(let proposal) = answer else { continue }
            let known = out.contains {
                guard var other = $0.proposal else { return false }
                other.heard = proposal.heard
                return other == proposal
            }
            if !known { out.append(answer) }
        }
        // The recogniser's own order decides, except that an answer without assumptions goes first.
        let clear = out.filter { $0.proposal?.certainty == .clear }, likely = out.filter { $0.proposal?.certainty != .clear }
        let sorted = clear + likely
        return sorted.isEmpty ? [answers.first ?? .notUnderstood(.empty)] : sorted
    }

    public static func read(_ text: String, context: Context) -> Answer {
        func answer(_ text: String, tolerant: Bool = false, chatty: Bool = false) -> Answer {
            var reading = Reading(text: text, context: context)
            reading.tolerant = tolerant || chatty
            reading.chatty = chatty
            do { return .proposal(try reading.proposal()) }
            catch let refusal as Refused { return .notUnderstood(refusal.why) }
            catch { return .notUnderstood(.notASet) }
        }
        let first = answer(text)
        func asked(_ answer: Answer) -> Answer? {
            guard case .proposal(var proposal) = answer else { return nil }
            proposal.certainty = .likely
            proposal.heard = text
            return .proposal(proposal)
        }
        guard first == .notUnderstood(.unknownWords) else {
            // "80 for 8, didn't stop once": what stands beside the set.
            return first == .notUnderstood(.notASet) ? asked(answer(text, chatty: true)) ?? first : first
        }
        // A slip of the finger, then words nobody knows around a set that is whole. Both are always asked.
        let mended = SpokenText.mended(text, language: context.language, phrases: SpokenSetWord.phrases(context.language))
        for (said, tolerant) in [(mended, false), (text, true), (mended, true)] {
            if let said, let found = asked(answer(said, tolerant: tolerant)) { return found }
        }
        return asked(answer(text, chatty: true)) ?? first
    }

    struct Refused: Error { var why: Refusal }
}
