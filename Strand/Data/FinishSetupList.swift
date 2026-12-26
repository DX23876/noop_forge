import Foundation
import StrandCore

/// The words of "Finish setting up" (`FinishSetup`) and of the notes about what moved (`MovedNotes`), once for both
/// phones: the iPhone reads them here, Android through `setup.finish` and `moved.take`.
enum FinishSetupList {
    static var title: String { String(localized: "Finish setting up") }

    static func progress(done: Int, of total: Int) -> String { String(localized: "\(done) of \(total) done") }

    static func title(_ item: FinishSetup.Item) -> String {
        switch item {
        case .backup: return String(localized: "Backup")
        case .importData: return String(localized: "Bring in old data")
        case .alarm: return String(localized: "Alarm")
        case .appearance: return String(localized: "Appearance")
        case .coachMemory: return String(localized: "Coach memory")
        }
    }

    /// What the point is good for, in one sentence.
    static func reason(_ item: FinishSetup.Item) -> String {
        switch item {
        case .backup: return String(localized: "A copy in a folder you choose, so a lost phone does not mean lost data.")
        case .importData: return String(localized: "With your past from another app, Forge knows your usual values from the first day.")
        case .alarm: return String(localized: "Your strap wakes you with a quiet buzz on your wrist.")
        case .appearance: return String(localized: "Pick the colours and the background you like to look at every day.")
        case .coachMemory: return String(localized: "The coach finds what you wrote earlier, even in other words. One download of about 330 MB.")
        }
    }

    /// Said before the backup is put aside.
    static var withoutBackup: String { String(localized: "Without a backup, everything Forge has stored is gone if this phone is lost.") }

    static func target(_ item: FinishSetup.Item) -> HelpTarget {
        switch item {
        case .backup: return .backupSync
        case .importData: return .dataSources
        case .alarm: return .alarms
        case .appearance: return .appearance
        case .coachMemory: return .coachSettings
        }
    }

    /// Where a moved thing is now.
    static func text(_ note: MovedNotes.Note) -> String {
        switch note {
        case .settings: return String(localized: "Settings are now behind the person at the top right, under the gear.")
        case .history: return String(localized: "Trends, the weekly report and all measures are now under History and comparison.")
        case .data: return String(localized: "Import, backup and sources are now under Data, on the You page.")
        case .strap: return String(localized: "Your strap is now on the You page, with its battery and its settings.")
        }
    }
}
