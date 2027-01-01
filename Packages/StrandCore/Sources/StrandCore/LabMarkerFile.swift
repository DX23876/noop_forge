import Foundation
import StrandImport
import WhoopStore

/// A file of lab values the wearer picked, read and stored the same on every phone.
///
/// Analysis migration required: no. Lab values are entered, nothing is derived from them here.
public enum LabMarkerFile {
    /// Reads `data` and stores its readings under `deviceId`. A WHOOP biomarker export has its own columns and is told by its header, every other
    /// file is date, marker, value, unit. Nothing is stored when the answer says `fileTooLarge` or holds no reading.
    public static func add(_ data: Data, deviceId: String, to store: WhoopStore) async throws -> LabMarkerCsvResult {
        let isWhoop = WhoopBiomarkerExportParser.matches(data: data)
        let result = isWhoop ? WhoopBiomarkerExportParser.parse(data: data) : LabMarkerCsvImport.parse(data: data)
        guard !result.fileTooLarge, result.importedReadings > 0 else { return result }
        let source = isWhoop ? WhoopBiomarkerExportParser.sourceId : LabMarkerCsvImport.sourceId
        try await store.upsertLabMarkers(result.rows.map { r in
            let taken = noonEpoch(r.day)
            return LabMarkerRow(id: "\(r.markerKey)-\(taken)-\(UUID().uuidString.prefix(8))", deviceId: deviceId, markerKey: r.markerKey,
                                category: r.category.rawValue, day: r.day, takenAt: taken, value: r.value, valueText: nil, unit: r.unit,
                                source: source, note: r.note, referenceText: nil)
        })
        return result
    }

    /// Noon UTC of a `yyyy-MM-dd` day in epoch seconds, 0 for anything else. The same file read again, also after a flight, lands on the same
    /// readings (device, marker, `takenAt`, source), and no day is missing because its local midnight was skipped by a clock change.
    public static func noonEpoch(_ day: String) -> Int {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard parts.count == 3 else { return 0 }
        let noon = DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)
        guard noon.isValidDate(in: calendar), let date = calendar.date(from: noon) else { return 0 }
        return Int(date.timeIntervalSince1970)
    }
}
