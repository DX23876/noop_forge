#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The living plan's offer on Today (ui-brief.md §6): one sentence with the reason, the change as a before and after
// of the session, and two buttons. Nothing changes until "Take it" (S5: offers with one tap, never silent). No
// streaks, no red, no "you missed": the sentence says what the offer does and why, from the morning advice or the
// week.
//
// Analysis migration required: no.

struct StudioOfferCard: View {
    let offer: StudioOffer
    /// Today's session as planned, for the before half of the preview.
    let before: StudioSession?
    var exerciseName: (String) -> String = { $0 }
    var onTake: () -> Void = {}
    var onKeep: () -> Void = {}

    private var after: StudioSession? { offer.changes[offer.day]?.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: StudioOfferText.symbol(offer.kind))
                    .foregroundStyle(ForgeColor.tabTint(.training))
                Text(StudioOfferText.title(offer))
                    .font(ForgeFont.cardTitle)
                    .foregroundStyle(ForgeColor.text)
            }
            Text(StudioOfferText.because(offer))
                .font(ForgeFont.body)
                .foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let before, let after, before != after {
                // Before over after: two session cards side by side leave each too narrow for its minutes.
                VStack(alignment: .center, spacing: 4) {
                    StudioSessionCard(session: before, exerciseName: exerciseName, compact: true)
                        .opacity(0.6)
                    Image(systemName: "arrow.down")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.tertiary)
                        .accessibilityHidden(true)
                    StudioSessionCard(session: after, exerciseName: exerciseName, compact: true)
                }
                .accessibilityElement(children: .combine)
            }
            HStack(spacing: 10) {
                Button(action: onTake) {
                    Text(String(localized: "Take it"))
                        .font(.system(.callout, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(ForgeColor.tabTint(.training))
                .modifier(StudioProminentText())
                Button(action: onKeep) {
                    Text(String(localized: "Keep my plan"))
                        .font(.system(.callout))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
        .forgeCard()
        .sensoryFeedback(.success, trigger: offer.id)
    }
}

enum StudioOfferText {
    static func symbol(_ kind: StudioOffer.Kind) -> String {
        switch kind {
        case .lighterToday, .compress: return "leaf.fill"
        case .swap, .replanMissed: return "arrow.left.arrow.right"
        case .lighterWeek: return "calendar.badge.minus"
        case .travel: return "suitcase.fill"
        case .comeback: return "arrow.uturn.up"
        case .fieldTest: return "stopwatch.fill"
        case .nextWeek: return "calendar"
        }
    }

    static func title(_ offer: StudioOffer) -> String {
        switch offer.kind {
        case .lighterToday: return String(localized: "A lighter session today?")
        case .swap: return String(localized: "Swap today with a later day?")
        case .replanMissed: return String(localized: "Move the key session?")
        case .compress: return String(localized: "A shorter version?")
        case .lighterWeek:
            return offer.because.contains(PlanAdaptation.Because.planB.rawValue) ? String(localized: "The smallest week that works?")
                                                   : String(localized: "A lighter week?")
        case .travel: return String(localized: "Train with what you have there?")
        case .comeback: return String(localized: "Ease back in?")
        case .fieldTest: return String(localized: "Time for a short test?")
        case .nextWeek: return String(localized: "Next week is ready")
        }
    }

    /// The reason in a sentence, from the offer's codes (`PlanAdaptation.Because`), most telling first.
    static func because(_ offer: StudioOffer) -> String {
        let codes = Set(offer.because.compactMap(PlanAdaptation.Because.init(rawValue:)))
        if codes.contains(.illness) {
            return String(localized: "Your body is fighting something. Rest today, then a gentle week to get going again.")
        }
        if codes.contains(.comeback) {
            return String(localized: "After a break the first week starts gentler, so the body can catch up.")
        }
        if codes.contains(.adviceRest) {
            return String(localized: "Your morning advice says hold back today. The hard part moves to a day you are fresher.")
        }
        if codes.contains(.adviceEasy) || codes.contains(.laneLimited) {
            return String(localized: "Your morning advice says take it easy. Same kind of session, gentler and shorter.")
        }
        if codes.contains(.keyKept) || codes.contains(.missedSession) {
            return String(localized: "This week's key session is still open. It fits on a later day; an easy one makes room.")
        }
        if codes.contains(.planB) || codes.contains(.fitToWeek) {
            return String(localized: "A full week looks hard to fit. These sessions keep your goals moving with the least time.")
        }
        if codes.contains(.lighterWeekSignal) {
            return String(localized: "Your recent weeks were demanding. A lighter week now helps the training sink in.")
        }
        if codes.contains(.fieldTestDue) {
            return String(localized: "A short test keeps your paces and weights matched to where you are now.")
        }
        if codes.contains(.travel) || codes.contains(.equipmentSwapped) {
            return String(localized: "The exercises are swapped for what you have with you; the training effect stays.")
        }
        if codes.contains(.movedForCalendar) {
            return String(localized: "Your calendar is busy then. The session moves to a free time.")
        }
        return String(localized: "The plan can fit this week better. Have a look before anything changes.")
    }
}
#endif
