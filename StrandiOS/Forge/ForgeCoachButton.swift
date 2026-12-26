#if os(iOS)
import SwiftUI

/// The coach in a main page's header (owner, 2026-11-21), under its buttons. It replaces the coach tab: an
/// iPhone's tab bar holds five, and Nutrition took the fifth place. Shown only while the coach is on (the tab
/// shell sets `forgeOpenCoach` then). A tap tells the coach the page and its day and opens the same chat, with
/// the page's suggestions as chips; a dot marks a message the coach wrote on its own.
struct ForgeCoachButton: View {
    let page: CoachEntryPage.Kind
    /// The day the page shows, `yyyy-MM-dd`.
    var day: String?
    @Environment(\.forgeOpenCoach) private var openCoach

    var body: some View {
        if let openCoach {
            Button(action: {
                HelpTour.mark(.coach)
                openCoach(CoachEntryPage(kind: page, day: day, suggestions: Self.suggestions(for: page)))
            }) {
                // The coach's own face with its name beside it (usability round, 2026-12-26): a portrait alone among
                // the header's symbols did not say what it opens.
                HStack(spacing: 6) {
                    CoachAvatarView(size: 22)
                        .overlay(alignment: .topTrailing) { ForgeCoachUnseenDot().offset(x: 3, y: -3) }
                    Text("Coach").font(ForgeFont.roundedText(.footnote, .semibold)).foregroundStyle(ForgeColor.text).lineLimit(1)
                }
                .padding(.leading, 4)
                .padding(.trailing, 10)
                .frame(minHeight: 30)
                .forgeGlassCapsule()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Coach"))
            .accessibilityHint(Text("Opens the coach for this page"))
        }
    }

    /// Two questions per page, about what it shows.
    static func suggestions(for page: CoachEntryPage.Kind) -> [String] {
        switch page {
        case .today:
            return [String(localized: "How is my day looking?"), String(localized: "Should I train hard today?")]
        case .training:
            return [String(localized: "How was my training load this week?"), String(localized: "What should I train next?")]
        case .nutrition:
            return [String(localized: "What am I still missing today?"), String(localized: "How was my nutrition this week?")]
        case .sleep:
            return [String(localized: "Why was my night like this?"), String(localized: "When should I go to bed tonight?")]
        case .health:
            return [String(localized: "Is anything unusual?"), String(localized: "How are my values developing?")]
        }
    }
}
#endif
