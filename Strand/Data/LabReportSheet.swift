import Foundation
import StrandCore
import StrandImport
import WhoopStore

/// The one page a lab report is looked at before anything is stored (round B, "Read a report"), for both phones: which values
/// can be taken over with one tap, which the wearer checks one by one and why, and what was left out. `LabReport` reads; this
/// puts it into rows and words, takes a corrected number, stores what was ticked and takes it back.
///
/// The picture and its text are never stored. Nothing here judges a value: a row names the range it will be compared with, the one
/// printed on the report before any general one.
///
/// Analysis migration required: no.
enum LabReportSheet {
    struct Value: Codable, Equatable, Identifiable {
        var id: String
        var finding: LabReport.Finding
        var title: String
        /// "55 µg/L", or "<0.5 mg/L" where the laboratory gave a limit.
        var text: String
        /// The line of the report it was read from.
        var line: String
        /// "range 30 to 400 · your report"; nil without a range that can honestly be used.
        var range: String?
        /// The day of its own column, said only when it is not the day of the sheet.
        var dayText: String?
        /// What to check before it is ticked, one sentence each. Empty: it can go with the others.
        var doubts: [String]
        /// What the health records already hold for this day.
        var note: String?
        /// Ticked from the start.
        var takes: Bool
    }
    struct Left: Codable, Equatable { var title: String?; var line: String; var reason: String }
    struct Choice: Codable, Equatable, Identifiable { var day: String; var title: String; var id: String { day } }
    struct Sheet: Codable, Equatable {
        var clear: [Value]
        var check: [Value]
        var left: [Left]
        /// The day of the sample (`yyyy-MM-dd`); nil asks the wearer.
        var day: String?
        /// The days the report can mean, to tap instead of the calendar.
        var days: [Choice]
        /// Said before anything is ticked.
        var notes: [String]
        /// Why there is nothing to show.
        var problem: String?
        var words = Words()

        var values: [Value] { clear + check }
        /// A value without a day of its own needs the day of the sheet.
        func needsDay(_ ticked: Set<String>) -> Bool { day == nil && values.contains { ticked.contains($0.id) && $0.finding.day == nil } }
    }

    struct Words: Codable, Equatable {
        var intro = String(localized: "Take a picture of a report or choose a file. Forge reads the values on this phone and shows them to you before anything is saved.")
        var stays = String(localized: "The picture and its text stay on this phone and are gone once you leave this page.")
        var camera = String(localized: "Take a picture")
        /// Between two pictures, on a phone whose camera takes one page at a time.
        var taken = String(localized: "The picture is taken. Add another page or have it read.")
        var nextPage = String(localized: "Take another page")
        var readNow = String(localized: "Read it now")
        var photos = String(localized: "Choose photos")
        var file = String(localized: "Choose a file")
        var cameraOff = String(localized: "Forge may not use the camera. Choose a photo or a file, or allow the camera in the settings of this phone.")
        var reading = String(localized: "Reading your report. This can take a minute.")
        var unreadable = String(localized: "This file could not be opened. Try another one or take a picture of the report.")
        var clear = String(localized: "Clearly read")
        var check = String(localized: "Please check these")
        var checkHint = String(localized: "Compare each one with your report and tick it if it is right.")
        var left = String(localized: "Not taken over")
        var typeIn = String(localized: "Type it in")
        var day = String(localized: "Day of the sample")
        var needsDay = String(localized: "The report names no clear day. Choose the day the sample was taken.")
        var change = String(localized: "Change the number")
        var done = String(localized: "Done")
        var noNumber = String(localized: "This cannot be the number for this value. Check it with your report.")
        var save = String(localized: "Take over the ticked values")
        var saved = String(localized: "The ticked values are in your health records.")
        var failed = String(localized: "Not saved. Try again.")
        var undo = String(localized: "Undo")
        var undone = String(localized: "Taken back. Your health records are as they were.")
        var again = String(localized: "Read another report")
        var noDiagnosis = String(localized: "Forge copies the numbers and does not judge your health. Ask your doctor what a result means.")
        var lock = String(localized: "You can put a lock on your health records, so that only you open them.")
        var lockYes = String(localized: "Lock my health records")
        var lockNoCode = String(localized: "This phone has no code, so it cannot check that it is you. Set a code in the phone's settings first.")
        var locked = String(localized: "Your health records are locked now.")
    }

    /// The most pages of a scanned file that are read; each takes a few seconds.
    static let maxPages = 12

    // MARK: Reading

    /// - Parameter pages: how many pages the file has; more than `maxPages` is said.
    static func read(_ answer: LabReport.Answer, pages: Int = 0, store: WhoopStore?, deviceId: String) async -> Sheet {
        var sheet = Sheet(clear: [], check: [], left: [], day: answer.suggestedDay, days: [], notes: [], problem: nil)
        if answer.textTooLarge {
            sheet.problem = String(localized: "This file holds too much text for one report. Choose the pages with the values.")
            return sheet
        }
        if pages > maxPages { sheet.notes.append(String(localized: "Only the first \(maxPages) pages were read.")) }
        if answer.severalPeople { sheet.notes.append(String(localized: "Two dates of birth stand on these pages, so they may be about two people. Take over only your own values.")) }
        if sheet.day == nil {
            var seen = Set<String>()
            sheet.days = answer.dates.flatMap { $0.day.map { [$0] } ?? $0.alternatives }.filter { seen.insert($0).inserted }.prefix(4).map { Choice(day: $0, title: dayText($0)) }
        }
        for (index, finding) in answer.findings.enumerated() {
            let value = await row(finding, id: "\(index)", sheetDay: sheet.day, store: store, deviceId: deviceId)
            if value.doubts.isEmpty { sheet.clear.append(value) } else { sheet.check.append(value) }
        }
        sheet.left = answer.unassigned.map { Left(title: $0.markerKey.map(title), line: $0.line, reason: reason($0.reason)) }
        if answer.findings.isEmpty {
            sheet.problem = answer.unassigned.isEmpty
                ? String(localized: "No values were found. A sharper picture in good light can help, or type them in.")
                : String(localized: "No value could be taken over for certain. Below is what the report says and why it was left out.")
        }
        return sheet
    }

    /// The same sheet for another day of the sample: what the health records hold is a question of the day.
    static func on(_ day: String, _ sheet: Sheet, store: WhoopStore?, deviceId: String) async -> Sheet {
        var out = sheet
        out.day = day
        for index in out.clear.indices { out.clear[index] = await held(out.clear[index], sheetDay: day, store: store, deviceId: deviceId) }
        for index in out.check.indices { out.check[index] = await held(out.check[index], sheetDay: day, store: store, deviceId: deviceId) }
        return out
    }

    /// The number as the wearer reads it off the paper, in the unit of the row; nil when it is no number a living person can have.
    static func corrected(_ value: Value, typed: String) -> Value? {
        let plain = typed.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let number = Double(plain), number.isFinite, LabReport.isPossible(number, markerKey: value.finding.markerKey) else { return nil }
        var out = value
        out.finding.value = number
        out.finding.bound = nil
        out.finding.converted = false
        // The number is no longer in doubt; whether it was taken fasting and which marker it is still are.
        out.finding.doubts = value.finding.doubts.filter { $0 == .fasting || $0 == .name }
        out.doubts = out.finding.doubts.map(doubt)
        out.text = figure(out.finding)
        out.note = nil
        out.takes = true
        return out
    }

    private static func row(_ finding: LabReport.Finding, id: String, sheetDay: String?, store: WhoopStore?, deviceId: String) async -> Value {
        let doubts = finding.doubts.map(doubt)
        let range = LabReferenceRanges.range(markerKey: finding.markerKey, unit: finding.unit, referenceText: finding.referenceText)
        let value = Value(id: id, finding: finding, title: title(finding.markerKey), text: figure(finding), line: finding.line,
                          range: range.flatMap { LabBookFormat.rangeCaption($0, key: finding.markerKey) },
                          dayText: finding.day.flatMap { $0 == sheetDay ? nil : dayText($0) }, doubts: doubts, note: nil, takes: doubts.isEmpty)
        return await held(value, sheetDay: sheetDay, store: store, deviceId: deviceId)
    }

    /// Whether the health records hold this marker for the day already, so a report read twice is not a second result.
    private static func held(_ value: Value, sheetDay: String?, store: WhoopStore?, deviceId: String) async -> Value {
        var out = value
        out.note = nil
        out.takes = value.doubts.isEmpty
        guard let day = value.finding.day ?? sheetDay, let store,
              let rows = try? await store.labMarkers(deviceId: deviceId, markerKey: value.finding.markerKey).filter({ $0.day == day }) else { return out }
        let new = marker(value.finding, day: day, deviceId: deviceId)
        if rows.contains(where: { $0.value == new.value && $0.unit == new.unit && (new.value != nil || $0.valueText == new.valueText) }) {
            out.note = String(localized: "This value is in your health records already.")
            out.takes = false
        } else if let other = rows.first(where: { $0.takenAt == new.takenAt && $0.source == new.source }) {
            let there = other.value.map { UnitFormatter.localizedMark(LabBookFormat.value($0, key: other.markerKey)) + " " + other.unit } ?? other.valueText ?? ""
            out.note = String(localized: "Your health records hold \(there) for this day. Taking this one over replaces it.")
            out.takes = false
        }
        return out
    }

    // MARK: Storing

    /// What was stored and what stood there before, for the way back.
    struct Receipt: Codable, Equatable { var saved: [LabMarkerRow]; var before: [LabMarkerRow] }
    enum Saved { case stored(Receipt), refused(String), failed }

    static func save(_ sheet: Sheet, ticked: Set<String>, store: WhoopStore, deviceId: String) async -> Saved {
        let chosen = sheet.values.filter { ticked.contains($0.id) }
        guard !chosen.isEmpty else { return .refused(String(localized: "Tick at least one value.")) }
        guard !sheet.needsDay(ticked) else { return .refused(sheet.words.needsDay) }
        var rows: [LabMarkerRow] = []
        for value in chosen {
            guard let day = value.finding.day ?? sheet.day else { continue }
            let row = marker(value.finding, day: day, deviceId: deviceId)
            // Two readings of one marker for one day cannot both be the result; the wearer says which.
            if let twin = rows.first(where: { $0.markerKey == row.markerKey && $0.takenAt == row.takenAt }) {
                if twin.value == row.value, twin.valueText == row.valueText { continue }
                return .refused(String(localized: "\(value.title) is ticked twice for the same day. Leave one of them out."))
            }
            rows.append(row)
        }
        do {
            var before: [LabMarkerRow] = []
            for row in rows {
                before += try await store.labMarkers(deviceId: deviceId, markerKey: row.markerKey).filter { $0.takenAt == row.takenAt && $0.source == row.source }
            }
            try await store.upsertLabMarkers(rows)
            return .stored(Receipt(saved: rows, before: before))
        } catch { return .failed }
    }

    static func undo(_ receipt: Receipt, store: WhoopStore) async -> Bool {
        do {
            for row in receipt.saved where !receipt.before.contains(where: { $0.markerKey == row.markerKey && $0.takenAt == row.takenAt }) {
                // The store keeps the id a reading had first, so it is found by what it is.
                for there in try await store.labMarkers(deviceId: row.deviceId, markerKey: row.markerKey) where there.takenAt == row.takenAt && there.source == row.source {
                    _ = try await store.deleteLabMarker(id: there.id)
                }
            }
            try await store.upsertLabMarkers(receipt.before)
            return true
        } catch { return false }
    }

    private static func marker(_ finding: LabReport.Finding, day: String, deviceId: String) -> LabMarkerRow {
        let epoch = LabBookFormat.noonEpoch(day)
        let kept = finding.marker(takenAt: Date(timeIntervalSince1970: TimeInterval(epoch)))
        return LabMarkerRow(id: "\(kept.markerKey)-\(epoch)-\(UUID().uuidString.prefix(8))", deviceId: deviceId, markerKey: kept.markerKey,
                            category: kept.category.rawValue, day: day, takenAt: epoch, value: kept.value, valueText: kept.valueText, unit: kept.unit,
                            source: kept.source, note: nil, referenceText: kept.referenceText)
    }

    // MARK: Words

    private static func title(_ key: String) -> String {
        MarkerCatalog.definition(for: key)?.displayName.localizedCatalogValue ?? key
    }

    private static func figure(_ finding: LabReport.Finding) -> String {
        let sign = switch finding.bound { case .below: "<"; case .above: ">"; case nil: "" }
        return "\(sign)\(UnitFormatter.localizedMark(LabBookFormat.value(finding.value, key: finding.markerKey))) \(finding.unit)"
    }

    static func dayText(_ day: String) -> String {
        let read = DateFormatter()
        read.locale = Locale(identifier: "en_US_POSIX")
        read.timeZone = TimeZone(identifier: "UTC")
        read.dateFormat = "yyyy-MM-dd"
        guard let date = read.date(from: day) else { return day }
        let write = DateFormatter()
        write.locale = AppLanguage.activeLocale
        write.timeZone = read.timeZone
        write.setLocalizedDateFormatFromTemplate("dMMMyyyy")
        return write.string(from: date)
    }

    static func doubt(_ doubt: LabReport.Doubt) -> String {
        switch doubt {
        case .fasting: return String(localized: "The report says glucose, not whether you had fasted. Tick it only if you had.")
        case .name: return String(localized: "The report uses a shorter name. Check that it is the same value.")
        case .columns: return String(localized: "Name and number stand apart on the report. Check that they belong together.")
        case .flag: return String(localized: "The mark beside the number does not fit the printed range. Check the number.")
        case .range: return String(localized: "Several ranges are printed here, so none was taken over.")
        case .recognition: return String(localized: "The number was hard to read. Compare it with your report.")
        }
    }

    static func reason(_ reason: LabReport.Reason) -> String {
        switch reason {
        case .unknown: return String(localized: "Forge does not know this name.")
        case .unit: return String(localized: "The unit is missing or is not one Forge knows for this value.")
        case .several: return String(localized: "Several numbers stand here and nothing says which one counts.")
        case .specimen: return String(localized: "This was not measured in blood.")
        case .kind: return String(localized: "This is a related value, not the same one.")
        case .value: return String(localized: "The number could not be read.")
        case .columns: return String(localized: "Names and numbers could not be put together.")
        case .twice: return String(localized: "This stands on the report twice with different numbers.")
        }
    }

    // MARK: Demo

    /// An invented report for the photo tools: values that are clear, one that asks, and lines that are left out.
    static let demoText = """
    Blood sample taken 12.11.2026
    Ferritin 55 µg/l 30 - 400
    Haemoglobin 14.8 g/dl 13.5 - 17.5
    LDL cholesterol 118 mg/dl < 130
    TSH 1.9 mU/l 0.4 - 4.0
    CRP < 0.5 mg/l < 5.0
    Glucose 92 mg/dl 70 - 99
    Urine protein 8 mg/dl < 15
    Zinc 13.2 µmol/l 9 - 18
    """
}
