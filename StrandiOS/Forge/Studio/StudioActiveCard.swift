#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The followed Studio plan at the top of "Your plans" (ui-brief.md §1): its name and week, the season as a compact
// band with this week lit, and today's sessions with one Start each. Strength starts the routine the plan wrote for
// today (the logger, progression and watch stay as they are); endurance starts the guided session. Tapping the card
// opens the plan.
//
// Analysis migration required: no.

struct StudioActiveCard: View {
    @ObservedObject var studio: StudioController
    let plan: StudioPlan
    let limits: PlanLimits
    /// Today's open strength routines, read by the plans card from the one week the core wrote.
    let todayRoutines: [TrainingRoutine]
    var onStartRoutine: (TrainingRoutine) -> Void = { _ in }
    @EnvironmentObject private var appModel: AppModel
    @State private var selected = 0
    @State private var guided: StudioSession?

    private var current: Int? { studio.currentWeekIndex(of: plan) }
    /// Today's sessions through the one reader the watch pack uses too (`StudioPlan.sessions(on:)`).
    private var today: [StudioSession] { plan.sessions(on: studio.today) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink {
                StudioPlanView(studio: studio, plan: plan, limits: limits)
            } label: { header }
            .buttonStyle(.plain)
            StudioSeasonBand(weeks: StudioSeasonWeek.weeks(of: plan), currentWeek: current,
                             eventWeek: plan.goals.anchorEvent(today: studio.today)?.dueDay.flatMap(plan.weekIndex(of:)),
                             selected: $selected, compact: true)
            if today.isEmpty {
                Text(nextLine).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            } else {
                ForEach(today) { session in todayRow(session) }
            }
        }
        .forgeCard()
        .onAppear { selected = current ?? 0 }
        .fullScreenCover(item: $guided) { session in
            StudioGuidedSessionView(session: session, profile: studio.profile, heartRate: { appModel.bpm })
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(StudioPlanText.title(plan)).font(.system(.headline, design: .rounded)).foregroundStyle(ForgeColor.text)
                if let current {
                    Text(weekLine(current)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                } else {
                    Text(String(localized: "Starts \(StudioDateText.dayOfMonth(plan.startDay))"))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    private func weekLine(_ index: Int) -> String {
        let phase = plan.phase(ofWeek: index).map { StudioPhaseText.name($0.phase.kind) }
        let week = String(localized: "Week \(index + 1) of \(plan.totalWeeks)")
        return phase.map { "\(week) · \($0)" } ?? week
    }

    /// What comes next: the first session after today, from this week or the next, or from the first week while
    /// the plan has not started yet.
    private var nextLine: String {
        let index = current ?? 0
        let next = (index..<min(index + 2, plan.totalWeeks)).flatMap { plan.datedWeek($0) }
            .first { $0.day > studio.today && $0.session.intent != .rest }
        guard let next else { return String(localized: "Nothing planned today.") }
        if current == nil {
            return String(localized: "First: \(StudioSessionText.title(next.session)), \(StudioDateText.weekday(next.day)) \(StudioDateText.dayOfMonth(next.day))")
        }
        return String(localized: "Nothing today. Next: \(StudioSessionText.title(next.session)), \(StudioDateText.weekday(next.day)).")
    }

    private func todayRow(_ session: StudioSession) -> some View {
        HStack(spacing: 12) {
            StudioSessionCard(session: session, exerciseName: studio.exerciseName, compact: true)
            if let start = startAction(session) {
                Button(action: start) {
                    Image(systemName: "play.fill")
                        .font(.system(.body, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(StudioKind.tint(session.family)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(String(localized: "Start \(StudioSessionText.title(session))")))
            }
        }
    }

    private func startAction(_ session: StudioSession) -> (() -> Void)? {
        switch session.content {
        case .endurance: return { guided = session }
        case .strength:
            guard let routine = todayRoutines.first else { return nil }
            return { onStartRoutine(routine) }
        default: return nil
        }
    }
}
#endif
