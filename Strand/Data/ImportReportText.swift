import Foundation
import StrandImport
import WhoopStore

/// What an import did, in plain words and line by line, one text for both phones: the iPhone and the Mac read it here,
/// Android through `import.file` (`CoreImport`). Counts stand behind their name ("Nights: 12"), so no language needs a
/// plural form.
///
/// Analysis migration required: no. Presentation only.
enum ImportReportText {
    // MARK: another wearable's export

    static func wearable(_ result: WearableImportResult) -> String {
        var lines = [result.brand.displayName + " · " + ImportProblemText.done(result.summary)]
        let counts = [
            (String(localized: "Days"), result.days.count), (String(localized: "Nights"), result.sleeps.count),
            (String(localized: "Workouts"), result.workouts.count),
            (String(localized: "Minutes of heart rate"), result.heartRate.count),
        ]
        lines += counts.filter { $0.1 > 0 }.map(line)
        if result.summary.skippedSpans > 0 {
            lines.append(line((String(localized: "Entries that could not be read"), result.summary.skippedSpans)))
        }
        return lines.joined(separator: "\n")
    }

    // MARK: a nutrition file

    static func nutrition(_ result: NutritionImportResult) -> String {
        var parts = [String(localized: "Imported \(result.importedDays) days (\(result.metricPoints.count) values)")]
        if let first = result.earliestDay, let last = result.latestDay, first != last { parts.append("\(first)-\(last)") }
        if result.skippedRows > 0 {
            parts.append(result.skippedRows == 1 ? String(localized: "1 row skipped")
                                                 : String(localized: "\(result.skippedRows) rows skipped"))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: a file of lab values

    static func markers(_ result: LabMarkerCsvResult) -> String {
        var parts = [String(localized: "Imported \(result.importedReadings) readings (\(result.distinctMarkers) markers)")]
        if let first = result.earliestDay, let last = result.latestDay, first != last { parts.append("\(first)-\(last)") }
        if result.skippedRows > 0 {
            parts.append(result.skippedRows == 1 ? String(localized: "1 row skipped")
                                                 : String(localized: "\(result.skippedRows) rows skipped"))
        }
        // What a lab export lists without a value ("--") is absent by design, so it does not count as a broken row.
        if result.notMeasured > 0 {
            parts.append(result.notMeasured == 1 ? String(localized: "1 not measured")
                                                 : String(localized: "\(result.notMeasured) not measured"))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: a fork's backup

    static func forkBackup(_ report: ForkBackupReport) -> String {
        var lines: [String] = []
        let here = report.alreadyHere.values.reduce(0, +)
        if report.changedAnything {
            if report.addedTotal > 0 { lines.append(String(localized: "Added from your Aura backup:")) }
            lines += added(report)
        } else {
            lines.append(here > 0 ? String(localized: "Nothing new. Everything Forge can use from this backup is already here.")
                                  : String(localized: "This backup holds nothing Forge can use."))
        }
        if report.scoreFrom != nil {
            lines.append(String(localized: "Forge now works out the days with new readings. That can take a few minutes."))
        }
        return (lines + rest(report)).joined(separator: "\n")
    }

    /// The same before the import, as the question the wearer agrees to.
    static func forkBackupPreview(_ report: ForkBackupReport) -> String {
        let here = report.alreadyHere.values.reduce(0, +)
        guard report.changedAnything else {
            return ([here > 0 ? String(localized: "Nothing new. Everything Forge can use from this backup is already here.")
                              : String(localized: "This backup holds nothing Forge can use.")] + rest(report)).joined(separator: "\n")
        }
        return ([String(localized: "What this import does:")] + added(report) + rest(report)).joined(separator: "\n")
    }

    private static func added(_ report: ForkBackupReport) -> [String] {
        var lines = ForkBackupReport.Kind.allCases.compactMap { kind in report.added[kind].map { line((name(kind), $0)) } }
        if report.replacedNights > 0 { lines.append(line((String(localized: "Nights here with the times you corrected in Aura"), report.replacedNights))) }
        return lines
    }

    private static func rest(_ report: ForkBackupReport) -> [String] {
        var lines: [String] = []
        let here = report.alreadyHere.values.reduce(0, +)
        if here > 0 { lines.append(line((String(localized: "Already here and left as they were"), here))) }
        let away = report.keptAway.values.reduce(0, +)
        if away > 0 { lines.append(line((String(localized: "Deleted here, so they stay out"), away))) }
        let notTaken = ForkBackupReport.NotTaken.allCases.compactMap { kind in report.notTaken[kind].map { line((name(kind), $0)) } }
        if !notTaken.isEmpty { lines += [String(localized: "Not taken over yet:")] + notTaken }
        let unknown = report.unknownTables.values.reduce(0, +) + report.unknownSources.values.reduce(0, +) + report.unreadable
        if unknown > 0 { lines.append(line((String(localized: "Entries Forge doesn't know and left out"), unknown))) }
        return lines
    }

    /// One line for the log: kinds and counts, and the names of what is unknown, so a tester's report says what a new
    /// version of that app added. Never a value.
    static func log(_ report: ForkBackupReport) -> String {
        func list(_ counts: [String: Int]) -> String { counts.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",") }
        func keyed<K: RawRepresentable>(_ counts: [K: Int]) -> [String: Int] where K.RawValue == String {
            Dictionary(uniqueKeysWithValues: counts.map { ($0.key.rawValue, $0.value) })
        }
        return "fork backup: added \(list(keyed(report.added))); nights replaced \(report.replacedNights); here \(list(keyed(report.alreadyHere))); "
            + "deleted here \(list(keyed(report.keptAway))); "
            + "not taken \(list(keyed(report.notTaken))); unknown tables \(list(report.unknownTables)); "
            + "columns \(report.unknownColumns.joined(separator: ",")); sources \(report.unknownSources.count); unreadable \(report.unreadable)"
    }

    private static func line(_ entry: (String, Int)) -> String {
        "\(entry.0): \(entry.1.formatted(.number))"
    }

    private static func name(_ kind: ForkBackupReport.Kind) -> String {
        switch kind {
        case .rawSamples: return String(localized: "Strap readings")
        case .nights: return String(localized: "Nights")
        case .correctedNights: return String(localized: "Nights you corrected")
        case .workouts: return String(localized: "Workouts")
        case .strengthSessions: return String(localized: "Strength workouts")
        case .strengthSets: return String(localized: "Sets")
        case .workoutRatings: return String(localized: "Workout ratings")
        case .foodEntries: return String(localized: "Food entries")
        case .ownFoods: return String(localized: "Your own foods")
        case .weights: return String(localized: "Weigh-ins")
        case .bodyMeasures: return String(localized: "Body measurements")
        case .labValues: return String(localized: "Lab values")
        case .journalAnswers: return String(localized: "Journal answers")
        case .cycleEntries: return String(localized: "Cycle entries")
        case .days: return String(localized: "Days")
        case .dayValues: return String(localized: "Daily values")
        case .ecgReadings: return String(localized: "ECG readings")
        case .liveSessions: return String(localized: "Live sessions")
        }
    }

    private static func name(_ kind: ForkBackupReport.NotTaken) -> String {
        switch kind {
        case .soberLog: return String(localized: "Sober log")
        case .medications: return String(localized: "Medications")
        case .trainingPlans: return String(localized: "Training plans")
        case .progressPhotos: return String(localized: "Progress photos")
        case .mealPlans: return String(localized: "Meal plans")
        case .coachChats: return String(localized: "Coach messages")
        case .cycleNotes: return String(localized: "Other cycle notes")
        case .foodsWithoutWeight: return String(localized: "Foods without a serving weight")
        case .otherLogEntries: return String(localized: "Other log entries")
        case .otherRecords: return String(localized: "Other records")
        }
    }
}
