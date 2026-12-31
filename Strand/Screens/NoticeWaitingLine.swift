import SwiftUI
import StrandCore
import StrandDesign

/// Says, where a reminder is set, that the phone has no room for one that is due within a day (`NoticeDesk`). Draws
/// nothing while every reminder is planned.
struct NoticeWaitingLine: View {
    let kinds: [NoticePlan.Kind]
    @AppStorage(NotificationQueue.untakenKey) private var untaken = ""

    init(_ kinds: NoticePlan.Kind...) { self.kinds = kinds }

    var body: some View {
        if isShown {
            Text("Your phone has no room for another reminder in the next 24 hours, so one of these may not come. Turn off reminders you do not need.")
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.statusWarningForeground)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var isShown: Bool {
        let named = untaken.split(separator: ",").map(String.init)
        return kinds.contains { named.contains($0.rawValue) }
    }
}
