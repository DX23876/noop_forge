import StrandAnalytics
import StrandDesign

/// `@AppStorage` in this app is `StoredSetting`: same keys, same stored values, but a view is updated only when its own
/// setting changed. SwiftUI's own type updates every view that has a dot in its key on every save (see `StoredSetting`).
typealias AppStorage = StoredSetting

/// The settings that stand on pages all over the app, mostly through a helper that writes a weight, a time or a week. A
/// change rebuilds every open page once. Only what the wearer changes now and then belongs here.
enum AppWideSettings {
    static func followEverywhere() {
        FollowsSettings.everywhere([
            UnitPrefs.systemKey, UnitPrefs.distanceSystemKey, UnitPrefs.temperatureKey, UnitPrefs.skinTempDisplayKey,
            UnitPrefs.effortScaleKey, ClockFormatPreference.defaultsKey,
            TrainingPreferences.weightUnitKey, TrainingPreferences.weekStartKey,
            CoachFeaturePrefs.enabledKey,
            Baselines.hrvBaselineEpochKey, Baselines.recoveryBaselineEpochKey,
            WindDownNudge.Key.sleepNeed, WindDownNudge.Key.lead, WindDownNudge.Key.wake, WindDownNudge.Key.perDayWake,
            WhoopModel.selectedKey,
        ])
    }
}
