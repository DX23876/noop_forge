import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining

/// The words and units of a progress track, shared by the iPhone's pages and the Android core.
///
/// Analysis migration required: no.
struct ProgressTrackText {
    let track: ProgressTrack
    let weightUnit: TrainingWeightUnit
    let distanceSystem: UnitSystem

    /// The wearer's chosen tracks, one id per line. Empty means the app chooses.
    static let chosenKey = "trainingProgress.tracks"

    static func name(_ track: ProgressTrack, titles: [String: String]) -> String {
        switch track.subject {
        case .lift(let id): return titles[id].map { ExerciseNameText.title(id: id, fallback: $0) } ?? String(localized: "Exercise")
        case .sport(let label, _): return WorkoutSource.localizedDisplaySport(label)
        }
    }

    var verdict: String {
        switch track.direction {
        case .better: return String(localized: "Better")
        case .worse: return String(localized: "Worse")
        case .unclear: return String(localized: "No clear trend yet")
        case .tooFew: return String(localized: "Too few sessions")
        case .none: return ""
        }
    }

    /// The change behind the verdict, only while there is a verdict; else how often it was trained.
    var detail: String {
        switch track.direction {
        case .better, .worse:
            if let change = track.weeklyChange {
                if track.measure == .repetitions {
                    let reps = change.formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always()))
                    return String(localized: "\(reps) repetitions a week")
                }
                let value = TrainingPreferences.displayWeight(change, unit: weightUnit)
                    .formatted(.number.precision(.fractionLength(1)).sign(strategy: .always()))
                let weight = "\(value) \(weightUnit.symbol)"
                return String(localized: "\(weight) a week")
            }
            if let percent = track.changePercent {
                let n = Int(abs(percent).rounded())
                return percent < 0 ? String(localized: "\(n) % fewer heartbeats for the same distance")
                    : String(localized: "\(n) % more heartbeats for the same distance")
            }
            return sessions
        case .unclear, .tooFew, .none:
            return sessions
        }
    }

    private var sessions: String { String(localized: "Sessions in eight weeks: \(track.recentSessions)") }

    /// What the curve shows, in one sentence.
    var measureTitle: String {
        switch track.measure {
        case .oneRepMaxKg: return String(localized: "Estimated most you could lift once (\(weightUnit.symbol))")
        case .repetitions: return String(localized: "Repetitions in your best set")
        case .beatsPerKm:
            return distanceSystem == .imperial ? String(localized: "Heartbeats per mile, fewer is better")
                : String(localized: "Heartbeats per kilometre, fewer is better")
        case .minutes: return String(localized: "Minutes per session")
        }
    }

    var explanation: String {
        switch track.measure {
        case .oneRepMaxKg, .repetitions:
            return String(localized: "Better or worse is read from the last six weeks and only when your sessions agree on it.")
        case .beatsPerKm:
            return String(localized: "Better or worse is read from the last eight weeks. Heat, hills and poor sleep can also cost heartbeats.")
        case .minutes:
            return String(localized: "This sport has no distance to compare, so there is no better or worse.")
        }
    }

    func display(_ value: Double) -> Double {
        switch track.measure {
        case .oneRepMaxKg: return TrainingPreferences.displayWeight(value, unit: weightUnit)
        case .beatsPerKm: return distanceSystem == .imperial ? value * 1.609344 : value
        case .repetitions, .minutes: return value
        }
    }

    func format(_ value: Double) -> String {
        let shown = display(value)
        switch track.measure {
        case .oneRepMaxKg: return shown.formatted(.number.precision(.fractionLength(0...1))) + " " + weightUnit.symbol
        case .repetitions, .beatsPerKm: return shown.formatted(.number.precision(.fractionLength(0)))
        case .minutes: return shown.formatted(.number.precision(.fractionLength(0))) + " min"
        }
    }

    /// The last points for the small curve, turned so that up is always better.
    var curve: [Double] { track.points.suffix(12).map { track.measure.lowerIsBetter ? -$0.value : $0.value } }
}
