import Foundation
import StrandAnalytics
import StrandCore
import StrandImport
import WhoopStore

/// One builder for a workout's GPX or FIT file, used by the workout detail's share buttons and by the
/// Shortcuts action, so the two exports of one workout cannot carry different data.
///
/// It reads everything itself from the row's own sources: the recorded segments or the stored polyline for
/// the track, the measured point times and heights where they belong to every point, the recorded pauses,
/// and for a FIT the session's raw heart rate from the devices the curve card plots
/// (`Repository.workoutHrSamples`). A workout without a route still makes a FIT from its heart rate; GPX
/// has nothing to say without a track.
///
/// The way leaves out the private places (`RouteFiles`), on every path a file can take.
enum WorkoutFileExport {

    /// The file name: `noop-route-<start>` for a track, `noop-workout-<start>` for a file without one.
    static func fileName(_ format: RouteExporter.Format, row: WorkoutRow, hasRoute: Bool) -> String {
        "\(hasRoute ? "noop-route" : "noop-workout")-\(row.startTs).\(format.ext)"
    }

    /// Why there is no file, in the wearer's words.
    struct Refusal: Error { let text: String }

    /// The file's bytes and name.
    /// - Throws: `Refusal` when there is nothing to put in it or the private places cannot be read. Without those no way leaves the phone.
    static func build(_ format: RouteExporter.Format, row: WorkoutRow,
                      repo: Repository) async throws -> (data: Data, name: String) {
        let recordings = (try? await repo.workoutRecordings(for: row)) ?? []
        // A shortened workout exports the part that lies within it, as its page shows it.
        let way = WorkoutRouteWindow.way(of: row, recordings: recordings)
        let segments = way.segments, track = way.track, measured = way.points
        let aligned = measured.count == track.count && !track.isEmpty
        var offset = 0
        let boundaries = segments.map { segment in
            defer { offset += segment.count }
            return offset
        }
        let pauses = recordings.flatMap { $0.timeline.pauses ?? [] }.map {
            RouteExporter.Pause(start: Int($0.startUnixSeconds), end: Int($0.endUnixSeconds ?? Double(row.endTs)))
        }
        let pulse = format == .fit
            ? await repo.workoutHrSamples(from: row.startTs, to: row.endTs, source: row.source)
                .map { ActivityHRSample(ts: $0.ts, bpm: $0.bpm) }
            : []
        let unreadable = Refusal(text: String(localized: "This could not be read."))
        guard track.count >= 2 || (format == .fit && !pulse.isEmpty) else { throw unreadable }
        guard let store = await repo.storeHandle() else { throw unreadable }
        let recorded = RouteFiles.Way(route: track.map { RoutePoint(lat: $0.lat, lon: $0.lon) },
                                      times: aligned ? measured.map { Int($0.tMs / 1000) } : nil,
                                      heights: aligned ? measured.map(\.altitudeM) : nil, starts: boundaries)
        let shown = try await cut(recorded, from: row.startTs, to: row.endTs, store: store)
        let hasRoute = shown.route.count >= 2
        guard hasRoute || (format == .fit && !pulse.isEmpty) else { throw Refusal(text: RouteFiles.nothing.words) }
        let data = RouteExporter.render(
            format, route: hasRoute ? shown.route : [],
            startTs: row.startTs, endTs: row.endTs, sport: row.sport,
            distanceM: row.distanceM, energyKcal: row.energyKcal, avgHr: row.avgHr, maxHr: row.maxHr,
            recordedTimes: hasRoute ? shown.times : nil,
            segmentStarts: hasRoute ? shown.starts : [],
            activeDurationS: recordings.isEmpty ? nil : row.durationS,
            elevations: hasRoute ? shown.heights : nil,
            heartRate: pulse, pauses: pauses)
        return (data, fileName(format, row: row, hasRoute: hasRoute))
    }

    /// The way without the private places.
    static func cut(_ way: RouteFiles.Way, from: Int, to: Int, store: WhoopStore) async throws -> RouteFiles.Way {
        do {
            return try await RouteFiles.cut(way, from: from, to: to, store: store)
        } catch let r as WayBook.PlaceRefusal {
            throw Refusal(text: WayText.refusal(r).words)
        }
    }
}
