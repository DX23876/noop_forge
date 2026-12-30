import Foundation

/// The decision behind the Training Load alert: one notification when training becomes more than the wearer copes with
/// (`StrainReading.holdsBack`), and not again until that is over. A large amount alone never sends it. Pure, so the
/// iPhone's notifier and the Android worker decide the same way; what to say and how to post it stay with each platform.
public enum TrainingLoadAlert {
    /// Whether to post, and the new episode state. The episode is tracked while the alert is off, so turning it on
    /// during a hard stretch does not post for one already under way.
    public static func decide(enabled: Bool, tooMuch: Bool, episodeOpen: Bool) -> (notify: Bool, episodeOpen: Bool) {
        guard tooMuch else { return (false, false) }
        return (enabled && !episodeOpen, true)
    }
}
