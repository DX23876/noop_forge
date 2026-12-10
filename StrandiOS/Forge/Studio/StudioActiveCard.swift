#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining
import StrandAnalytics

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
    /// Today's morning advice, for the living plan's offer.
    var advice: MorningAdviceReading? = nil
    @EnvironmentObject private var appModel: AppModel
    @EnvironmentObject private var repo: Repository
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
            if let behind = studio.weekBehind { weekBehindCard(behind) }
            if let offer = studio.morningOffer(for: plan, advice: advice,
                                               illness: TrainingGuidancePrefs.illnessRaised) {
                StudioOfferCard(offer: offer, before: today.first { offer.changes[offer.day]?.contains($0) != true },
                                exerciseName: studio.exerciseName,
                                onTake: { Task { await studio.take(offer, plan: plan, limits: limits, repo: repo) } },
                                onKeep: { studio.keep(offer) })
                    .transition(.opacity)
            }
            if today.isEmpty {
                Text(nextLine).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            } else {
                ForEach(today) { session in todayRow(session) }
            }
        }
        .forgeCard()
        .onAppear { selected = current ?? 0 }
        .task(id: "\(plan.id)|\(plan.updatedAt)|\(studio.today)") { await studio.loadWeekBehind(plan, repo: repo) }
        .fullScreenCover(item: $guided) { session in
            StudioGuidedSessionView(session: session, profile: studio.profile, heartRate: { appModel.bpm },
                                    recap: { player in await studio.recap(session, plan: plan, player: player, repo: repo) },
                                    onFinish: { finish in
                                        Task { await studio.recordGuided(session, plan: plan, finish: finish, repo: repo) }
                                    })
        }
    }

    /// Last week in two sentences (`WeekReview`), with the smaller week to take when the review offers it.
    private func weekBehindCard(_ behind: StudioController.WeekBehind) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(WeekReviewText.title, systemImage: "calendar")
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(ForgeColor.secondary)
            ForEach(WeekReviewText.lines(behind.review), id: \.self) { line in
                Text(line).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                if behind.offer != nil {
                    Button { Task { await studio.answer(behind, take: true, plan: plan, limits: limits, repo: repo) } } label: {
                        Text(String(localized: "Take the smaller week"))
                            .font(.system(.callout, weight: .semibold)).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ForgeColor.tabTint(.training))
                    .modifier(StudioProminentText())
                }
                Button { Task { await studio.answer(behind, take: false, plan: plan, limits: limits, repo: repo) } } label: {
                    Text(behind.offer == nil ? String(localized: "Got it") : String(localized: "Keep my plan"))
                        .font(.system(.callout)).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.raised))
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
        guard let next = plan.nextSession(after: studio.today) else { return String(localized: "Nothing planned today.") }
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
