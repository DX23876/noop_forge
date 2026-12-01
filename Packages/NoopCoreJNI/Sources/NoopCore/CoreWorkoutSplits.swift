import Foundation
import StrandAnalytics

/// `workout.splits`: a stored GPS workout's distance splits for Android's session page, rebuilt in the core from the
/// route points (`WorkoutRecordingTimeline.fromRoute`), the same sections and words as the iPhone's
/// `WorkoutRecordingSectionsView`. Every kilometre (or mile) with its time, its pace and its average heart rate;
/// a section with a gap in the route says so instead of a pace.
enum CoreWorkoutSplits {
    struct Row: Encodable { var index: Int, distance: String, time: String, pace: String?, bpm: String?, note: String? }
    struct Output: Encodable { var title: String, rows: [Row] }

    /// `points` are (milliseconds, latitude, longitude); `heartRate` (seconds, bpm).
    static func splits(points: [(ms: Double, lat: Double, lon: Double)], heartRate: [(seconds: Double, bpm: Int)],
                       imperial: Bool) -> Output {
        let length = imperial ? 1609.344 : 1000
        let built = WorkoutRecordingTimeline.fromRoute(points: points.map { (seconds: $0.ms / 1000, lat: $0.lat, lon: $0.lon) },
                                                       heartRate: heartRate, splitLengthM: length)
        let rows = built.timeline.sections(at: built.activeSeconds).map { s -> Row in
            let distance = (s.distanceM ?? 0) / length
            let d = distance.formatted(.number.precision(.fractionLength(0...2))) + (imperial ? " mi" : " km")
            let pace = s.speedMps.map { RunTimesText.time(length / $0) + (imperial ? " /mi" : " /km") }
            return Row(index: s.index, distance: d, time: RunTimesText.time(s.duration),
                       pace: s.interrupted ? nil : pace, bpm: built.timeline.averageBpm(in: s).map(GuidedWorkoutText.bpm),
                       note: s.interrupted ? GuidedWorkoutText.measurementGap : (s.partial ? GuidedWorkoutText.lastSection : nil))
        }
        return Output(title: GuidedWorkoutText.splitsTitle, rows: rows)
    }
}
