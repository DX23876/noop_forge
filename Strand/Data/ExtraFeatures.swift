import SwiftUI

/// The switches of the Extras page: what a person has to want before the app shows anything of it. Off until the wearer
/// turns one on; off again hides the matter and deletes nothing. The keys are the same on both phones and in a backup.
///
/// The cycle keeps its own switches (`AppModel.cycleAwarenessKey`); Extras is a second door to them.
///
/// Analysis migration required: no. Presentation only.
enum ExtraFeatures {
    static let soberKey = "extras.sober"
    static let medicationKey = "extras.medication"
    /// Read by nobody: whether the figure stands anywhere is `Figure.person` in the store. The key stays because older backups carry it.
    static let figureKey = "extras.figure"
    /// Forgecore stands under Experiments, not under Extras, and is on until the wearer turns it off.
    static let forgecoreKey = "experiments.forgecore"

    /// Whether one is on, for code that is no view (reminders, the plus).
    static func isOn(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? (key == forgecoreKey) }
}

/// The same switches for a view, drawn again when one of them is flipped.
struct ExtraSwitches: DynamicProperty {
    @AppStorage(ExtraFeatures.soberKey) private(set) var sober = false
    @AppStorage(ExtraFeatures.medicationKey) private(set) var medication = false
    @AppStorage(ExtraFeatures.forgecoreKey) private(set) var forgecore = true
}
