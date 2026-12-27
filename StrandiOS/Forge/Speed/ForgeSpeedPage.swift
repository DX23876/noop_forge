#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign
import StrandTraining

/// Speed and best times: getting fitter, what you could run, best times, stretches (`SpeedBook`, `RunOutlook`, `RouteBook`).
///
/// Analysis migration required: no. Reads what `RouteRefresh` left behind; it is never started from here.
struct ForgeSpeedPage: View {
    @State private var model = SpeedModel()
    @State private var family = PlannedDay.Family.running
    @State private var asksWeather = false
    @StateObject private var studio = StudioController()
    @ObservedObject private var reading = RouteReading.shared
    @EnvironmentObject private var repo: Repository

    var body: some View {
        ForgePlainPage(title: AppPages.title(.speed), tab: .training, refresh: load) {
            if let progress = reading.progress, progress.isLong {
                Text(verbatim: progress.text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).monospacedDigit()
            }
            if model.failed { ForgeStateLine(.failed(retry: again)).forgeCard(radius: ForgeRadius.card, padding: 16) }
            SpeedFitnessCard(fitness: model.fitness, failed: model.failed) { asksWeather = true }
            SpeedOutlookSection(outlook: model.outlook, anchor: model.anchor, studio: studio)
            WaysChipRow(label: String(localized: "Sport"), items: SpeedModel.families.map { .init(id: $0.rawValue, title: StudioKind.name($0)) },
                        chosen: family.rawValue) { family = PlannedDay.Family(rawValue: $0) ?? .running }
            SpeedBestsSection(bests: model.bests[family])
            StretchesSection(stretches: model.stretches[family]) { Task { await model.loadBoards(repo) } }
        }
        .task { await load() }
        // The first reading of older workouts has ended: the boards are complete now.
        .onChange(of: reading.progress == nil) { _, ended in if ended { Task { await model.loadBoards(repo) } } }
        .sheet(isPresented: $asksWeather) {
            NavigationStack { PastWeatherConsentPage { yes in if yes { again() } } }
        }
    }

    private func load() async { await model.load(repo, studio) }
    private func again() { Task { await load() } }
}

/// "Are you getting fitter?": the answer in one sentence, the pace of each month at the same pulse, and what limits it.
private struct SpeedFitnessCard: View {
    @FollowsSettings private var followed
    let fitness: SpeedBook.Fitness?
    let failed: Bool
    let onAllow: () -> Void

    var body: some View {
        if fitness != nil || !failed {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: RunningText.Fitness.title.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                if let fitness { shown(fitness) } else { ForgeStateLine(.loading(lines: 3)) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    @ViewBuilder private func shown(_ f: SpeedBook.Fitness) -> some View {
        if f.shown == .early, let r = f.reading {
            ForgeStateLine(.tooLittle(f.text.words, have: r.points.count, need: 3))
        } else {
            Text(verbatim: f.text.words).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
        }
        if let r = f.reading {
            if r.points.count > 1 { chart(r) }
            note(RunningText.Fitness.what(bpm: r.bpm))
            if let thin = RunningText.Fitness.thin(r.thin.count) { note(thin) }
            if let weather = RunningText.Fitness.weather(r.withoutWeather) { note(weather) }
        }
        if f.asksWeather { WeatherAllowButton(onAllow: onAllow) }
        if f.reading != nil { note(RunningText.Fitness.caveat) }
    }

    /// Faster is up; the axis reads as pace.
    private func chart(_ r: RunFitness.Reading) -> some View {
        let points = r.points.compactMap { p in StudioDateText.localDate(p.month + "-15").map { TrendPoint(date: $0, value: p.speed) } }
        let low = r.points.map(\.speed).min() ?? 0, high = r.points.map(\.speed).max() ?? 1, pad = max(0.1, (high - low) * 0.25)
        return TrendChart(points: points, gradient: Gradient(colors: [ForgeColor.trainingAccent.opacity(0.35), ForgeColor.trainingAccent]),
                          valueRange: (low - pad)...(high + pad), height: 160, valueFormat: Self.pace,
                          dateFormat: { $0.formatted(.dateTime.month(.wide).year()) }, accessibilityLabel: RunningText.Fitness.title.words, yAxisLabel: Self.pace)
    }

    private static func pace(_ speed: Double) -> String { speed > 0 ? RaceUnits.pace(1_000 / speed) : "" }

    private func note(_ phrase: CatalogPhrase) -> some View {
        Text(verbatim: phrase.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Some weather is missing and nobody was asked for it yet.
struct WeatherAllowButton: View {
    let onAllow: () -> Void
    var body: some View {
        Button("Add the weather", action: onAllow).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
            .frame(minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain)
    }
}

/// "What you could run": a range for each distance, what it rests on, and the four pace zones.
private struct SpeedOutlookSection: View {
    @FollowsSettings private var followed
    let outlook: RunOutlook.Reading?
    let anchor: RunAnchor.Anchor?
    @ObservedObject var studio: StudioController

    var body: some View {
        ForgeSectionTitle(title: "What you could run")
        switch outlook {
        case nil: ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
        case .stopped: ForgeStateLine(.empty(RunningText.Outlook.stopped.words)).forgeCard(radius: ForgeRadius.card, padding: 16)
        case .nothing:
            if let anchor {
                Text(verbatim: RunTimesText.source(anchor)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                RunTimesCard(anchor: anchor)
                PaceZonesCard(vdot: anchor.vdot, units: RaceUnits.distanceSystem)
            } else {
                ForgeStateLine(.empty(RunningText.Outlook.nothing.words)).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        case .rows(let rows, let basis, let longest):
            ForgeGroup {
                ForEach(rows, id: \.distanceM) { row in
                    if row.distanceM != rows.first?.distanceM { ForgeRowDivider(inset: 16) }
                    if let goal = row.goalId, let plan = studio.active {
                        NavigationLink(destination: RacePageView(studio: studio, plan: plan, goalId: goal)) { line(row, longest: longest, opens: true) }.buttonStyle(.plain)
                    } else {
                        line(row, longest: longest, opens: false)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: RunningText.Outlook.basis(basis, day: day(basis), miles: RaceUnits.imperial).words)
                Text(verbatim: RunningText.Outlook.conditions.words)
            }
            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            if let anchor { PaceZonesCard(vdot: anchor.vdot, units: RaceUnits.distanceSystem) }
        }
    }

    private func line(_ row: RunOutlook.Row, longest: Double, opens: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: RouteText.distance(row.distanceM).words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                if row.time == nil, let needs = row.needsM {
                    Text(verbatim: RunningText.Outlook.tooFar(longestM: longest, needsM: needs, miles: RaceUnits.imperial).words)
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                if opens { Text(verbatim: RunningText.Outlook.race.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let time = row.time { Text(verbatim: RunningText.Outlook.time(time).words).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text) }
            if opens { Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true) }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(minHeight: 44).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func day(_ basis: RunBasis) -> String? {
        if case .shown(_, let run) = basis { return StudioDateText.dayOfMonth(run.day) }
        return nil
    }
}
#endif
