import Foundation

/// What one import of a fork's backup did (`WhoopStore.importForkBackup`), counted per kind of data.
///
/// Three groups, so a screen can say in plain words what happened: added here, already here (this store's own value
/// stayed), and not taken over. Tables and columns this build does not know are listed by name and counted, never
/// interpreted.
public struct ForkBackupReport: Sendable, Equatable, Codable {
    /// What this store has a place for. The order is the order a report lists them in.
    public enum Kind: String, Sendable, Codable, CaseIterable {
        /// Per-second strap readings, all streams together.
        case rawSamples
        /// Imported nights (never the other app's own computed ones).
        case nights
        /// Nights whose times the wearer corrected.
        case correctedNights
        case workouts
        /// Strength sessions that carry sets, and their sets.
        case strengthSessions, strengthSets
        case workoutRatings
        case foodEntries, ownFoods
        case weights, bodyMeasures
        case labValues
        case journalAnswers
        case cycleEntries
        /// Imported day rows (a WHOOP export, Apple Health, another wearable) and their single day values.
        case days, dayValues
        case ecgReadings
        case liveSessions
    }

    /// What the backup holds and this store has no place for yet.
    public enum NotTaken: String, Sendable, Codable, CaseIterable {
        case soberLog, medications
        case trainingPlans, progressPhotos, mealPlans, coachChats
        /// Cycle notes without a counterpart here, and period days without a flow level.
        case cycleNotes
        /// Foods saved without a serving weight: nothing to scale them by.
        case foodsWithoutWeight
        /// Day-log entries of kinds this store does not keep.
        case otherLogEntries
        case otherRecords
    }

    public var added: [Kind: Int] = [:]
    public var alreadyHere: [Kind: Int] = [:]
    /// Entries of the backup the wearer deleted here since; they stay away (`RemovedEntry`).
    public var keptAway: [Kind: Int] = [:]
    /// Nights here that nobody had corrected and that took over the times the wearer corrected in the other app.
    public var replacedNights = 0
    public var notTaken: [NotTaken: Int] = [:]
    /// Tables no build of this import knows, with their row counts.
    public var unknownTables: [String: Int] = [:]
    /// `table.column` the backup fills and this store has no column for.
    public var unknownColumns: [String] = []
    /// Rows under a source this store does not know, by source id.
    public var unknownSources: [String: Int] = [:]
    /// Rows that could not be read: a broken value, or a time outside any possible one.
    public var unreadable = 0
    /// First and last moment of what was added, in unix seconds.
    public var earliest: Int?
    public var latest: Int?
    /// UTC days that received readings, nights or workouts, and the first moment from which days are scored again.
    public var rawDays = 0
    public var scoreFrom: Int?

    public init() {}

    public var addedTotal: Int { added.values.reduce(0, +) }
    /// Whether the store is another one than before.
    public var changedAnything: Bool { addedTotal > 0 || replacedNights > 0 }

    mutating func count(_ kind: Kind, added new: Int, of held: Int) {
        if new > 0 { added[kind, default: 0] += new }
        if held > new { alreadyHere[kind, default: 0] += held - new }
    }

    mutating func keepAway(_ kind: Kind) { keptAway[kind, default: 0] += 1 }

    mutating func leave(_ kind: NotTaken, _ rows: Int = 1) {
        if rows > 0 { notTaken[kind, default: 0] += rows }
    }

    mutating func cover(_ ts: Int) {
        earliest = Swift.min(earliest ?? ts, ts)
        latest = Swift.max(latest ?? ts, ts)
    }
}

/// Why a file was not imported. Nothing was written in any of these cases.
public enum ForkBackupError: Error, Equatable, Sendable {
    /// Not a database, or a damaged one.
    case unreadable
    /// This app's own backup: it is restored, not added.
    case ownBackup
    /// A database without the tables that mark the fork's.
    case notRecognised
    /// The phone has too little free space for the rows.
    case notEnoughSpace
}
