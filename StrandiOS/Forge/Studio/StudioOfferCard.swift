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
        case .otherKind: return "figure.mixed.cardio"
        case .spare: return "bandage.fill"
        case .length: return "clock.arrow.circlepath"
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
        case .otherKind:
            return offer.values["to"] == nil ? String(localized: "Take it by feel this week?")
                                             : String(localized: "Swap the easy sessions this week?")
        case .spare: return String(localized: "Spare it for two weeks?")
        case .length:
            return offer.because.contains(PlanFeedback.Because.wearerSaidTooShort.rawValue)
                ? String(localized: "A little longer?") : String(localized: "A little shorter?")
        }
    }

    /// The reason in a sentence, from the offer's codes (`PlanAdaptation.Because`), most telling first.
    static func because(_ offer: StudioOffer) -> String {
        if let said = answerBecause(offer) { return said }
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
        if codes.contains(.journalAlcohol) {
            return String(localized: "Your journal says alcohol last night. Same kind of session today, gentler and shorter?")
        }
        if codes.contains(.journalStress) {
            return String(localized: "Your journal says a stressful day. A gentler session can do more good today.")
        }
        if codes.contains(.cycleSymptoms) {
            return String(localized: "You noted cramps, back pain or tiredness. A lighter session today, if you like.")
        }
        if codes.contains(.sleepDebt) {
            return String(localized: "You have slept less than you need for a few nights. A lighter session helps you catch up.")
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
        if codes.contains(.lowEnergy) {
            return String(localized: "You have eaten little while training a lot. A lighter week, if you like. Training a lot while eating little for a while can hurt health and performance. If it lasts, talk to a doctor or sports dietitian.")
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

    /// The sentence of an offer from the wearer's own answers (round-2 plan B.2), nil for the other offers.
    static func answerBecause(_ offer: StudioOffer) -> String? {
        let codes = Set(offer.because.compactMap(PlanFeedback.Because.init(rawValue:)))
        if codes.contains(.wearerFeltRough) {
            let from = offer.values["from"].flatMap(PlannedDay.Family.init(rawValue:)).map(StudioKind.name) ?? ""
            if let to = offer.values["to"].flatMap(PlannedDay.Family.init(rawValue:)).map(StudioKind.name) {
                if offer.values["liked"] != nil {
                    return String(localized: "\(from) has felt rough three times. \(to) felt good. The easy sessions this week as \(to), same minutes.")
                }
                return String(localized: "\(from) has felt rough three times. The easy sessions this week as \(to), same minutes.")
            }
            return String(localized: "\(from) has felt rough three times. No pace to hold this week, just a pace you enjoy.")
        }
        if codes.contains(.wearerSaidHurts) {
            let parts = (offer.values["parts"] ?? "").split(separator: ",")
                .compactMap { BodyCare.Part(rawValue: String($0)) }.map(TrainingFlagshipText.part)
                .formatted(.list(type: .and))
            let until = offer.values["until"].map(StudioDateText.dayOfMonth) ?? ""
            if codes.contains(.stepsHeld) {
                return String(localized: "Because you said your \(parts) hurt: no exercises that load it and rides instead of runs until \(until).")
            }
            return String(localized: "Because you said your \(parts) hurt: no exercises that load it until \(until).")
        }
        if codes.contains(.wearerSaidTooLong) || codes.contains(.wearerSaidTooShort) {
            let title = offer.changes.values.flatMap { $0 }.first { $0.id == offer.values["session"] }
                .map(StudioSessionText.title) ?? offer.values["title"] ?? ""
            let percent = offer.values["percent"] ?? "10"
            if codes.contains(.wearerSaidTooLong) {
                return String(localized: "Because you said \(title) was too long twice: \(percent) % shorter for the rest of this block.")
            }
            return String(localized: "Because you said \(title) was too short twice: a little longer for the rest of this block, within what your body is used to.")
        }
        return nil
    }
}
#endif
