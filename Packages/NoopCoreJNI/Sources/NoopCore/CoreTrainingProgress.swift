import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// "Your progress" for Android: every lift and sport as a track, worded by `ProgressTrackText`, and which are shown first.
///
/// Analysis migration required: no.
enum CoreTrainingProgress {
    struct Point: Encodable {
        let day: String
        let startTs: Int
        /// In the wearer's unit.
        let value: Double
        let text: String
    }

    struct Track: Encodable {
        let id: String, name: String
        let isLift: Bool
        /// The kind of sport, for its symbol; nil for a lift.
        let modality: String?
        let direction: String
        let verdict: String, detail: String, measureTitle: String, explanation: String
        let lowerIsBetter: Bool
        let unit: String
        let decimals: Int
        let curve: [Double]
        let points: [Point]
        /// The index of the best point, or of the longest session where nothing is better or worse.
        let best: Int?
    }

    struct Page: Encodable { let tracks: [Track], shown: [String] }

    static func read(reader: StoreReader, chosen: [String], miles: Bool, dismissedWorkouts: [String],
                     now: Int = Int(Date().timeIntervalSince1970)) async -> Page {
        let days = ResolvedStrengthHistory.allHistoryDays
        let offset = TimeZone.current.secondsFromGMT()
        let fusion = await TrainingSessionResolver.read(reader: reader, from: now - days * 86_400, to: now + 86_400,
                                                        dismissedDetectedSpans: dismissedWorkouts)
        let strength = await StrengthHistoryReader.read(store: reader.store, days: days, now: now) { fusion }
        let rows = fusion.sessions.filter { $0.kind != .strength }.map(\.row)
        let tracks = ProgressTracks.build(workouts: strength.workouts, templates: strength.templates,
                                          sessions: CardioPreparation.sessions(rows: rows, loadByStart: [:], offset: offset).0,
                                          through: StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(now))),
                                          tzOffsetSeconds: offset)
        let titles = strength.templates.mapValues(\.title)
        let unit = TrainingPreferences.weightUnit
        return Page(tracks: tracks.map { track in
            wire(ProgressTrackText(track: track, weightUnit: unit, distanceSystem: miles ? .imperial : .metric),
                 name: ProgressTrackText.name(track, titles: titles))
        }, shown: ProgressTracks.shown(tracks, stored: chosen).map(\.id))
    }

    private static func wire(_ text: ProgressTrackText, name: String) -> Track {
        let track = text.track
        var modality: String?
        if case .sport(_, let kind) = track.subject { modality = kind.rawValue }
        let unit: String
        switch track.measure {
        case .oneRepMaxKg: unit = text.weightUnit.symbol
        case .minutes: unit = "min"
        case .repetitions, .beatsPerKm: unit = ""
        }
        return Track(id: track.id, name: name, isLift: track.isLift, modality: modality, direction: track.direction.rawValue,
                     verdict: text.verdict, detail: text.detail, measureTitle: text.measureTitle, explanation: text.explanation,
                     lowerIsBetter: track.measure.lowerIsBetter, unit: unit, decimals: track.measure == .oneRepMaxKg ? 1 : 0,
                     curve: text.curve,
                     points: track.points.map { Point(day: $0.day, startTs: $0.startTs, value: text.display($0.value), text: text.format($0.value)) },
                     best: track.best.flatMap { best in track.points.firstIndex(of: best) })
    }
}
