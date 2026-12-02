#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// "Fitness & progress" (design round 2026-12-02): what the training builds, split off the Training tab so the tab
/// is for acting. Your fitness with the self tests, what works for you and the key values; Training Load's
/// development cards (strength, VO₂max and the performance evidence) follow on the same page
/// (`TrainingLoadView(page: .fitness)`), so each fact is shown in one place.
struct ForgeFitnessProgressCards: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var session: ActiveSessionController
    @StateObject private var hub = TrainingHubModel()
    @AppStorage("training.weekStartsOn") private var weekStartRaw = TrainingWeekStart.monday.rawValue
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceSystemRaw = ""
    @State private var recent: [WorkoutRow] = []
    @State private var recentLoaded = false

    private var weekStart: TrainingWeekStart { TrainingWeekStart(rawValue: weekStartRaw) ?? .monday }
    private var distanceSystem: UnitSystem {
        UnitPrefs.resolveDistance(system: UnitSystem(rawValue: unitSystemRaw) ?? .metric, override: distanceSystemRaw)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Release C (Q74, Q30): your fitness against your own eight weeks ago, with the self tests.
            ForgeFitnessProfileCard(history: hub.resolvedHistory)
            // Release C (Q50 to Q52): what works for you, compact until opened.
            ForgeWhatWorksCard(history: hub.resolvedHistory)
            keyValues
        }
        .task(id: "\(repo.refreshSeq)|\(weekStartRaw)") {
            await hub.load(repo: repo, session: session, weekStartsOn: weekStart)
            recent = (await repo.workoutRows(days: 30, reconcileHrCap: 0)).sorted { $0.startTs > $1.startTs }
            recentLoaded = true
        }
    }

    // MARK: Key values

    /// The pace tile follows what the wearer actually does: runs when there are any, walks otherwise.
    private var paceTile: (label: String, paces: [Double])? {
        let runs = paces(matching: "run")
        if !runs.isEmpty { return (String(localized: "Running pace"), runs) }
        let walks = paces(matching: "walk")
        if !walks.isEmpty { return (String(localized: "Walking pace"), walks) }
        return nil
    }

    private func paces(matching sport: String) -> [Double] {
        recent.filter { $0.sport.lowercased().contains(sport) && ($0.distanceM ?? 0) > 500 }
            .sorted { $0.startTs < $1.startTs }
            .suffix(8)
            .compactMap { row in
                let secs = row.durationS ?? Double(max(row.endTs - row.startTs, 0))
                guard let m = row.distanceM, m > 0, secs > 0 else { return nil }
                return secs / (m / 1000)
            }
    }

    /// Workouts in each of the last four seven-day spans, oldest first, so the count carries its shape.
    private var workoutsPerWeek: [Double] {
        let now = Date().timeIntervalSince1970
        var weeks = [Double](repeating: 0, count: 4)
        for row in recent {
            let age = Int((now - Double(row.startTs)) / (7 * 86_400))
            if (0..<4).contains(age) { weeks[3 - age] += 1 }
        }
        return weeks
    }

    /// The start of each seven-day span under its bar, so the bars read as weeks (design check 2026-12-02).
    private var weekLabels: [String] {
        let now = Date()
        return (0..<4).map { i in
            let start = now.addingTimeInterval(-Double((4 - i) * 7 - 1) * 86_400)
            return start.formatted(.dateTime.day().month(.defaultDigits))
        }
    }

    /// Faster or slower over the sessions the line shows, with 2 % either way as steady; the line rises when faster.
    private func paceBadge(_ paces: [Double]) -> (text: String, tone: ForgeBadge.Tone)? {
        guard let first = paces.first, let last = paces.last, paces.count > 1, first > 0 else { return nil }
        let change = (last - first) / first
        if change < -0.02 { return (String(localized: "Faster"), .good) }
        if change > 0.02 { return (String(localized: "Slower"), .attention) }
        return (String(localized: "Steady"), .neutral)
    }

    /// The month's sessions and the pace. Effort belongs to Training Load, and VO₂max is not a tile here: the VO₂max
    /// card below shows it with its source and date, and a second copy could read a different day.
    private var keyValues: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForgeSectionTitle(title: "Key metrics")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                NavigationLink(value: ForgeRoute.workouts) {
                    ForgeMetricTile(label: String(localized: "Last 30 days"), value: recentLoaded ? "\(recent.count)" : nil,
                                    unit: String(localized: "workouts"),
                                    trend: nil, tint: ForgeColor.trainingData,
                                    bars: recentLoaded ? workoutsPerWeek : nil, axisLabels: weekLabels)
                }
                if let pace = paceTile {
                    NavigationLink(value: TabRoute.cardio) {
                        ForgeMetricTile(label: pace.label,
                                        value: pace.paces.last.map { UnitFormatter.paceFromSecPerKm($0, system: distanceSystem) },
                                        unit: "", trend: pace.paces.count > 1 ? pace.paces.map { -$0 } : nil, tint: ForgeColor.trainingData,
                                        badge: paceBadge(pace.paces))
                    }
                }
            }
            .buttonStyle(LiquidPressStyle())
        }
    }
}
#endif
