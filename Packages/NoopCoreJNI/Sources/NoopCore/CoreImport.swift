import Foundation
import StrandCore
import StrandImport
import WhoopStore

/// Fork (DX23876), Android without Room (`docs/fork/android/CORE-ONLY-PLAN.md`, decision 8): a file the wearer
/// picked, parsed by `StrandImport` and written into the core's store by the importers the Apple apps use
/// (`WhoopImporter`, `AppleHealthImport`, `XiaomiImporter`, `WearableImporter`), so Android reads a file exactly as
/// iOS does. The Android app copies the picked document to `path` first.
enum CoreImport {
    struct Wire: Encodable {
        let source: String
        let recordCount: Int
        let earliest: String?
        let latest: String?
        let counts: [String: Int]
        let skippedSpans: Int
        let message: String
    }

    /// A failed import: `message` for the screen, `detail` for the log.
    struct Failure: Encodable {
        let error: String
        let message: String
        let detail: String
    }

    /// The words for a cause the Android side saw itself, before the core had the file (`import.problemText`).
    static func problemText(_ args: [String: Any]) -> String {
        let source = (args["source"] as? String).flatMap(ImportProblemText.Source.init(rawValue:))
        let problem = (args["problem"] as? String).flatMap(ImportProblem.init(rawValue:)) ?? .unknown
        return CoreRead.json(["message": ImportProblemText.message(problem, source ?? .whoop)])
    }

    static func run(kind: String, path: String, deviceId: String, store: WhoopStore) async -> String {
        let url = URL(fileURLWithPath: path)
        if kind == "activity" { return await activity(url: url, store: store) }
        if kind == ImportProblemText.Source.nutrition.rawValue { return await nutrition(url: url, store: store) }
        if kind == ImportProblemText.Source.markers.rawValue { return await markers(url: url, deviceId: deviceId, store: store) }
        if kind == ImportProblemText.Source.forkBackup.rawValue { return await forkBackup(url: url, store: store) }
        do {
            let summary: ImportSummary
            var message: String?
            switch kind {
            case "whoop": summary = try await WhoopImporter.importExport(url: url, into: store, deviceId: deviceId)
            case "appleHealth": summary = try await AppleHealthImport.importExport(url: url, into: store, deviceId: deviceId)
            case "xiaomi": summary = try await XiaomiImporter.importExport(url: url, into: store, deviceId: deviceId)
            case "wearable":
                let result = try await WearableImporter.importExport(url: url, into: store)
                summary = result.summary
                message = ImportReportText.wearable(result)
            default: return #"{"error":"unknownKind"}"#
            }
            try? await store.checkpointWAL()
            return CoreRead.json(Wire(source: summary.sourceKind.rawValue, recordCount: summary.recordCount,
                                      earliest: summary.earliest.map(day), latest: summary.latest.map(day),
                                      counts: summary.countsByCategory, skippedSpans: summary.skippedSpans,
                                      message: message ?? ImportProblemText.done(summary)))
        } catch { return failed(error, url: url, source: ImportProblemText.Source(rawValue: kind) ?? .whoop) }
    }

    /// A tracker's daily totals (`NutritionCsvImporter`), stored as the iPhone's Data Sources page stores them.
    private static func nutrition(url: URL, store: WhoopStore) async -> String {
        do {
            let result = NutritionCsvImporter.parse(data: try Data(contentsOf: url))
            guard result.importedDays > 0 else {
                return CoreRead.json(Failure(error: ImportProblem.nothingUsable.rawValue,
                                             message: ImportProblemText.message(.nothingUsable, .nutrition),
                                             detail: "no usable rows (\(result.skippedRows) skipped)"))
            }
            let points = result.metricPoints.map { MetricPoint(day: $0.day, key: $0.key, value: $0.value) }
            try await store.upsertMetricSeries(points, deviceId: NutritionCsvImporter.sourceId)
            try? await store.checkpointWAL()
            return CoreRead.json(Wire(source: NutritionCsvImporter.sourceId, recordCount: points.count,
                                      earliest: result.earliestDay, latest: result.latestDay,
                                      counts: ["metricSeries": points.count], skippedSpans: 0,
                                      message: ImportReportText.nutrition(result)))
        } catch { return failed(error, url: url, source: .nutrition) }
    }

    /// A file of lab values (`LabMarkerFile`), stored as the iPhone's Lab Book stores it.
    private static func markers(url: URL, deviceId: String, store: WhoopStore) async -> String {
        do {
            let result = try await LabMarkerFile.add(try Data(contentsOf: url, options: [.mappedIfSafe]), deviceId: deviceId, to: store)
            guard !result.fileTooLarge, result.importedReadings > 0 else {
                let problem: ImportProblem = result.fileTooLarge ? .tooLarge : .nothingUsable
                return CoreRead.json(Failure(error: problem.rawValue, message: ImportProblemText.message(problem, .markers),
                                             detail: "no usable rows (\(result.skippedRows) skipped)"))
            }
            try? await store.checkpointWAL()
            return CoreRead.json(Wire(source: LabMarkerCsvImport.sourceId, recordCount: result.importedReadings,
                                      earliest: result.earliestDay, latest: result.latestDay,
                                      counts: ["labMarker": result.importedReadings], skippedSpans: 0,
                                      message: ImportReportText.markers(result)))
        } catch { return failed(error, url: url, source: .markers) }
    }

    private static func failed(_ error: Error, url: URL, source: ImportProblemText.Source) -> String {
        let failure = ImportFailure(error, file: url)
        return CoreRead.json(Failure(error: failure.problem.rawValue, message: ImportProblemText.message(failure.problem, source),
                                     detail: failure.technical))
    }

    /// A fork's backup, added to this store (`ForkBackupFile`). Nights and workouts the wearer deleted on Android are
    /// in the store's own tables, so nothing about them is passed in.
    private static func forkBackup(url: URL, store: WhoopStore) async -> String {
        do {
            return wire(try await ForkBackupFile.add(url, to: store, scratchRoot: url.deletingLastPathComponent()), words: ImportReportText.forkBackup)
        } catch { return failed(error, url: url, source: .forkBackup) }
    }

    static func preview(path: String, store: WhoopStore) async -> String {
        guard path.hasPrefix("/") else { return #"{"error":"invalid"}"# }
        let url = URL(fileURLWithPath: path)
        do {
            return wire(try await ForkBackupFile.preview(url, for: store, scratchRoot: url.deletingLastPathComponent()), words: ImportReportText.forkBackupPreview)
        } catch { return failed(error, url: url, source: .forkBackup) }
    }

    private static func wire(_ report: ForkBackupReport, words: (ForkBackupReport) -> String) -> String {
        func date(_ ts: Int?) -> String? { ts.map { day(Date(timeIntervalSince1970: TimeInterval($0))) } }
        var counts = Dictionary(uniqueKeysWithValues: report.added.map { ($0.key.rawValue, $0.value) })
        if report.replacedNights > 0 { counts["replacedNights"] = report.replacedNights }
        return CoreRead.json(Wire(source: ImportProblemText.Source.forkBackup.rawValue, recordCount: report.addedTotal,
                                  earliest: date(report.earliest), latest: date(report.latest), counts: counts,
                                  skippedSpans: report.unreadable, message: words(report)))
    }

    /// One workout file (GPX, TCX or FIT) through the shared `ActivityFileImport`, the path the iPhone takes.
    /// The staged copy carries the picked file's own name, which decides the format.
    private static func activity(url: URL, store: WhoopStore) async -> String {
        do {
            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            switch await ActivityFileImport.importFile(.init(name: url.lastPathComponent, data: data), store: store) {
            case .imported(_, let startTs):
                try? await store.checkpointWAL()
                let began = day(Date(timeIntervalSince1970: TimeInterval(startTs)))
                return CoreRead.json(Wire(source: ActivityFileImporter.sourceId, recordCount: 1, earliest: began, latest: began,
                                          counts: ["workout": 1], skippedSpans: 0, message: ""))
            case .tooLarge: throw ImportFailure(problem: .tooLarge, technical: "file too large")
            case .noActivity: throw ImportFailure(problem: .nothingUsable, technical: "no usable activity")
            case .failed(let failure): throw failure
            }
        } catch { return failed(error, url: url, source: .activity) }
    }

    private static func day(_ date: Date) -> String { StoreReader.localDayKey(date) }
}
