import SwiftUI
import StrandDesign

/// Where a tap on one score of a widget goes: that score's own page, through the deep link the fitness widgets
/// already use (`noop://metric/<catalog key>`, `FitnessWidgetLink`), so Charge opens Charge, Effort opens Effort and
/// Rest opens Rest instead of whatever page the app was left on.
enum WidgetScoreLink {
    static let charge = URL(string: "noop://metric/recovery")!
    static let effort = URL(string: "noop://metric/strain")!
    static let rest = URL(string: "noop://metric/sleep_performance")!
}

/// The age of the scores a widget shows, in the watch's words (`WidgetSnapshot.scoresAge`, `ScoreFreshness`): nothing
/// while they are today's, "Yesterday" or a weekday once they are older.
struct WidgetScoreAge: View {
    let snapshot: WidgetSnapshot
    let now: Date
    var font: Font = .system(size: 11, weight: .semibold)

    var body: some View {
        if let age = snapshot.scoresAge(now: now) {
            Text(age)
                .font(font)
                .foregroundStyle(StrandPalette.textTertiary)
                .lineLimit(1)
                .accessibilityLabel(Text(String(localized: "Scores from \(age)")))
        }
    }
}
