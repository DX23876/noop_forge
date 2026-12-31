#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandTraining
import WhoopStore

/// The redesign's Strength page (prototype board "StrengthHub"): the next planned routine ready to start,
/// weekly volume, the latest sessions and the way into routines, muscles and the full strength analysis.
/// Every number comes from the same `StrengthModel` the shipped Strength screen reads; that screen stays
/// one row away, so nothing it shows is lost.
struct ForgeStrengthView: View {
    @WatchedRepository(.data(.strength), .data(.workouts), .data(.soreness), .data(.body), .data(.profile), .data(.daily)) private var repo: Repository
    @EnvironmentObject private var session: ActiveSessionController
    @StateObject private var model = StrengthModel()
    @StateObject private var hub = TrainingHubModel()
    @StateObject private var round = StrengthRoundModel()
    @AppStorage("training.weekStartsOn") private var weekStartRaw = TrainingWeekStart.monday.rawValue
    @State private var scrolledPast = false
    @State private var opensTestWeek = false

    private var weekStart: TrainingWeekStart { TrainingWeekStart(rawValue: weekStartRaw) ?? .monday }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForgeDetailHeader(overline: nil, title: String(localized: "Strength"),
                                  scrolledPast: $scrolledPast)
                nextUp
                StrengthOffersCard(model: round)
                StrengthTestWeekCard { opensTestWeek = true }
                if let week = round.cards?.week, !week.rows.isEmpty { StrengthWeekCard(week: week) }
                if model.loaded {
                    volume
                    recent
                } else {
                    ForgePageLoading(cards: 2)
                }
                library
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .training))
        .forgeDetailBar(title: String(localized: "Strength"), showsTitle: scrolledPast)
        .navigationDestination(isPresented: $opensTestWeek) { StrengthTestWeekPage() }
        .task(id: repo.reloadKey(.strength, .workouts, .soreness, .body, .profile, .daily)) {
            await hub.load(repo: repo, session: session, weekStartsOn: weekStart)
            await round.load(repo: repo)
            await model.load(repo: repo)
        }
    }

    // MARK: Next up

    /// The first day of the coming week that has a routine planned, today included.
    private var nextPlanned: (day: Date, routine: TrainingRoutine)? {
        guard hub.loaded else { return nil }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        for offset in 0..<7 {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            if let routine = hub.openRoutines(on: day).first { return (day, routine) }
        }
        return nil
    }

    @ViewBuilder private var nextUp: some View {
        if let next = nextPlanned {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Next up").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Spacer()
                    Text(Self.dayText(next.day)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                Text(next.routine.title).font(ForgeFont.text(.title2, .bold)).foregroundStyle(ForgeColor.text)
                Text("\(next.routine.exercises.count) exercises")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                Button { session.requestStrength(routines: [next.routine]) } label: {
                    Label("Start", systemImage: "play.fill")
                        .font(ForgeFont.text(.body, .semibold))
                        .foregroundStyle(ForgeColor.onTrainingAccent)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Capsule().fill(ForgeColor.trainingFill))
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
                .accessibilityLabel(Text("Start \(next.routine.title)"))
            }
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        } else if hub.loaded {
            NavigationLink(value: MoreDestination.training) {
                ForgeRow(systemImage: "calendar.badge.plus", tint: ForgeColor.trainingAccent, title: String(localized: "Plan a strength day"),
                         subtitle: String(localized: "Pick routines for the days you train"))
                    .forgeCard(radius: ForgeRadius.card, padding: 0)
            }
            .buttonStyle(.plain)
        }
    }

    static func dayText(_ day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return String(localized: "Today") }
        if Calendar.current.isDateInTomorrow(day) { return String(localized: "Tomorrow") }
        return day.formatted(.dateTime.weekday(.wide).locale(AppLanguage.activeLocale))
    }

    // MARK: Volume

    /// Tonnes lifted per training week, oldest first, for the last eight COMPLETED weeks (zero for a week
    /// without a session, so a gap reads as a gap). The running week is left out: a Monday would otherwise
    /// end the chart on an empty bar and read as a drop.
    private var weeklyTonnes: [Double] {
        StrengthWeeklyVolume.tonnes(model.summaries.map { .init(startTs: $0.startTs, volumeKg: $0.volumeLoadKg) },
                                    now: Date(), firstWeekday: weekStart == .monday ? 2 : 1)
    }

    private var volumeEnds: [Date] {
        StrengthWeeklyVolume.ends(now: Date(), firstWeekday: weekStart == .monday ? 2 : 1)
    }

    @ViewBuilder private var volume: some View {
        let tonnes = weeklyTonnes
        if tonnes.contains(where: { $0 > 0 }) {
            let top = max(tonnes.max() ?? 1, 0.1)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Volume").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Spacer()
                    Text("tonnes lifted per week").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(tonnes.enumerated()), id: \.offset) { i, t in
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(ForgeColor.trainingAccent.opacity(i == tonnes.count - 1 ? 1 : 0.4))
                            .frame(height: max(4, 90 * t / top))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 90, alignment: .bottom)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Volume per week"))
                .accessibilityValue(Text(tonnes.map { String(format: "%.1f", $0) }.joined(separator: ", ")))
                HStack(alignment: .firstTextBaseline) {
                    ForEach(volumeEnds, id: \.self) { week in
                        if week != volumeEnds.first { Spacer(minLength: 8) }
                        Text("Week of \(week.formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale)))")
                    }
                    if let last = tonnes.last {
                        Text("\(last.formatted(.number.precision(.fractionLength(1)))) t").fontWeight(.semibold)
                            .foregroundStyle(ForgeColor.text)
                    }
                }
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .accessibilityHidden(true)
                if let change = Self.fourWeekChange(tonnes) {
                    Text(change).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    /// The last four weeks against the four before them, in words. Nil without both halves.
    static func fourWeekChange(_ tonnes: [Double]) -> String? {
        guard let pct = StrengthWeeklyVolume.fourWeekChange(tonnes) else { return nil }
        if abs(pct) < 3 { return String(localized: "You moved about as much weight over the last four weeks as over the four before.") }
        return pct > 0 ? String(localized: "You moved \(pct) % more weight over the last four weeks than over the four before.")
                       : String(localized: "You moved \(-pct) % less weight over the last four weeks than over the four before.")
    }

    // MARK: Recent

    @ViewBuilder private var recent: some View {
        let rows = Array(model.summaries.sorted { $0.startTs > $1.startTs }.prefix(3))
        if !rows.isEmpty {
            ForgeSectionTitle(title: "Recent")
            ForgeGroup {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, s in
                    if index > 0 { ForgeRowDivider() }
                    // The session itself, not the old strength overview (navigation round 2026-12-17).
                    NavigationLink(value: ForgeRoute.strengthSession(workoutId: s.workoutId)) {
                        ForgeRow(systemImage: "dumbbell.fill", tint: ForgeColor.trainingData, title: s.title,
                                 subtitle: Self.sessionDetail(s), value: "\(s.workingSetCount)", unit: String(localized: "sets"))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    static func sessionDetail(_ s: StrengthSessionSummary) -> String {
        let start = Date(timeIntervalSince1970: TimeInterval(s.startTs))
        var parts = [start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale))]
        if let d = s.durationS, d > 0 { parts.append(String(localized: "\(Int(d / 60)) min")) }
        return parts.joined(separator: " · ")
    }

    // MARK: Plans and routines

    private var library: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeSectionTitle(title: "Routines")
            ForgeGroup {
                NavigationLink(value: MoreDestination.training) {
                    ForgeRow(systemImage: "calendar", tint: ForgeColor.trainingAccent, title: String(localized: "Plans and routines"),
                             subtitle: hub.loaded ? String(localized: "\(hub.plan.routines.count) routines") : nil)
                }
                ForgeRowDivider()
                NavigationLink(value: ForgeRoute.muscles) {
                    ForgeRow(systemImage: "figure.strengthtraining.traditional", tint: ForgeColor.trainingAccent,
                             title: String(localized: "Muscles"), subtitle: String(localized: "Balance, fatigue and strength on a body map"))
                }
                if PageReady.strengthTest {
                    ForgeRowDivider()
                    NavigationLink(value: ForgeRoute.strengthTest) {
                        ForgeRow(systemImage: "scalemass", tint: ForgeColor.trainingAccent, title: AppPages.title(.strengthTest),
                                 subtitle: String(localized: "A week of light sets that finds your start weights"))
                    }
                }
                ForgeRowDivider()
                NavigationLink(value: ForgeRoute.enduranceStrength) {
                    ForgeRow(systemImage: "figure.run", tint: ForgeColor.trainingAccent, title: String(localized: "Strength for endurance"),
                             subtitle: String(localized: "For runners and cyclists, up to the race"))
                }
                ForgeRowDivider()
                NavigationLink(value: ForgeRoute.strengthChanges) {
                    ForgeRow(systemImage: "arrow.uturn.backward", tint: ForgeColor.trainingAccent, title: String(localized: "Changes to your plan"),
                             subtitle: String(localized: "See what changed and undo it"))
                }
                ForgeRowDivider()
                NavigationLink(value: TabRoute.strength) {
                    ForgeRow(systemImage: "chart.bar.xaxis", tint: ForgeColor.trainingAccent, title: String(localized: "All strength details"),
                             subtitle: String(localized: "Sessions, records and load"))
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// The redesign's Muscles page (boards "MuscleBalance" and "MuscleFatigue"): the shipped body-map
/// analysis on a Forge page. The analysis, its modes and its wording are `MuscleAnalyticsSurface`'s own.
struct ForgeMusclesView: View {
    @WatchedRepository(.data(.strength), .data(.workouts), .data(.soreness), .data(.body), .data(.profile), .data(.daily)) private var repo: Repository
    @StateObject private var model = StrengthModel()
    @State private var scrolledPast = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForgeDetailHeader(overline: nil, title: String(localized: "Muscles"),
                                  scrolledPast: $scrolledPast)
                if model.loaded {
                    MuscleAnalyticsSurface(history: model.resolvedHistory, compact: false)
                        .forgeCard(radius: ForgeRadius.card, padding: 16)
                } else {
                    // Over the empty history the map would say that no muscle has been trained.
                    ForgePageLoading(cards: 1)
                }
                // The licence asks for the notice; it stays, quiet, not in the page's accent (design review 2026-11-28).
                Link("Body geometry: MuscleMap · MIT License",
                     destination: URL(string: "https://github.com/melihcolpan/MuscleMap")!)
                    .font(ForgeFont.caption)
                    .tint(ForgeColor.tertiary)
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .training))
        .forgeDetailBar(title: String(localized: "Muscles"), showsTitle: scrolledPast)
        .task(id: repo.reloadKey(.strength, .workouts, .soreness, .body, .profile, .daily)) { await model.load(repo: repo) }
    }
}
#endif
