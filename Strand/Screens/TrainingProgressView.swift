import SwiftUI
import Charts
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

// Analysis migration required: no. A presentation of `ProgressTracks`; nothing is computed here beyond formatting.

/// The wearer's lifts and sports as progress tracks, loaded once for the section, the list and the detail page.
@MainActor
final class TrainingProgressModel: ObservableObject {
    @Published private(set) var tracks: [ProgressTrack] = []
    @Published private(set) var names: [String: String] = [:]
    @Published private(set) var loaded = false

    func load(repo: Repository) async {
        let days = ResolvedStrengthHistory.allHistoryDays
        async let strengthRead = repo.resolvedStrengthHistory(days: days)
        async let fusionRead = repo.trainingSessions(days: days)
        let strength = await strengthRead
        let rows = await fusionRead.sessions.filter { $0.kind != .strength }.map(\.row)
        let today = Repository.localDayKey(Date())
        let offset = TimeZone.current.secondsFromGMT()
        let built = await Task.detached(priority: .userInitiated) {
            ProgressTracks.build(workouts: strength.workouts, templates: strength.templates,
                                 sessions: CardioPreparation.sessions(rows: rows, loadByStart: [:], offset: offset).0,
                                 through: today, tzOffsetSeconds: offset)
        }.value
        guard !Task.isCancelled else { return }
        tracks = built
        names = strength.templates.mapValues(\.title)
        loaded = true
    }

    func name(_ track: ProgressTrack) -> String { ProgressTrackText.name(track, titles: names) }
}

/// How a track looks; its words are the shared `ProgressTrackText`.
extension ProgressTrackText {
    var verdictColor: Color {
        switch track.direction {
        case .better: return StrandPalette.statusPositive.legibleText
        case .worse: return StrandPalette.statusCritical.legibleText
        case .unclear, .tooFew, .none: return StrandPalette.textSecondary
        }
    }

    var color: Color {
        track.isLift ? StrandPalette.strengthLane(or: StrandPalette.strengthColor) : StrandPalette.cardioLane(or: StrandPalette.cardioColor)
    }

    var symbol: String {
        switch track.subject {
        case .lift: return "dumbbell.fill"
        case .sport(_, let modality): return CardioView.symbol(for: modality)
        }
    }
}

/// "Your progress": the few tracks the wearer chose, each with its verdict and a small curve.
struct TrainingProgressSection: View {
    @EnvironmentObject private var repo: Repository
    @StateObject private var model = TrainingProgressModel()
    @AppStorage(ProgressTrackText.chosenKey) private var chosenRaw = ""

    private var shown: [ProgressTrack] {
        ProgressTracks.shown(model.tracks, stored: chosenRaw.split(separator: "\n").map(String.init))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            if model.loaded {
                ForgeSectionHeading("Your progress")
                NoopCard {
                    if shown.isEmpty {
                        Text("Log a lift or record a workout to see your progress here.")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(shown) { track in
                                ProgressTrackLink(track: track, name: model.name(track))
                                Divider().overlay(StrandPalette.hairline)
                            }
                            NavigationLink {
                                TrainingProgressListView(model: model)
                            } label: {
                                HStack {
                                    Text("Show all and choose").font(StrandFont.subhead)
                                        .foregroundStyle(StrandPalette.textPrimary)
                                    Spacer(minLength: NoopMetrics.space2)
                                    Image(systemName: "chevron.right").font(StrandFont.caption.weight(.semibold))
                                        .foregroundStyle(StrandPalette.textTertiary).accessibilityHidden(true)
                                }
                                .padding(.top, NoopMetrics.space3)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .task(id: repo.refreshSeq) { await model.load(repo: repo) }
    }
}

private struct ProgressTrackLink: View {
    let track: ProgressTrack
    let name: String
    /// Off in the full list, whose headings already say strength or cardio and whose rows carry a star.
    var showsSymbol = true
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var symbolWidth: CGFloat = 28
    var weightUnitSetting = TrainingWeightUnitSetting()
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceSystemRaw = ""

    var body: some View {
        let text = ProgressTrackText(track: track,
                                     weightUnit: weightUnitSetting.unit,
                                     distanceSystem: UnitPrefs.resolveDistance(
                                        system: UnitSystem(rawValue: unitSystemRaw) ?? .metric, override: distanceSystemRaw))
        NavigationLink {
            TrainingProgressDetailView(name: name, text: text)
        } label: {
            HStack(spacing: NoopMetrics.space3) {
                if showsSymbol {
                    Image(systemName: text.symbol).font(StrandFont.headline).foregroundStyle(text.color)
                        .frame(width: symbolWidth).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true)
                    if !text.verdict.isEmpty {
                        Text(text.verdict).font(StrandFont.caption.weight(.semibold)).foregroundStyle(text.verdictColor)
                    }
                    Text(text.detail).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: NoopMetrics.space2)
                if text.curve.count > 1 && (text.track.direction == .better || text.track.direction == .worse) && !typeSize.isAccessibilitySize {
                    Sparkline(values: text.curve, gradient: Gradient(colors: [text.color, text.color]),
                              showsArea: false, showsHover: false)
                        .frame(width: 64, height: 28)
                        .accessibilityHidden(true)
                }
                Image(systemName: "chevron.right").font(StrandFont.caption.weight(.semibold))
                    .foregroundStyle(StrandPalette.textTertiary).accessibilityHidden(true)
            }
            .padding(.vertical, NoopMetrics.space2)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }
}

/// Every track, with a star for the ones shown on the page before.
struct TrainingProgressListView: View {
    @ObservedObject var model: TrainingProgressModel
    @AppStorage(ProgressTrackText.chosenKey) private var chosenRaw = ""

    private var shownIds: [String] {
        ProgressTracks.shown(model.tracks, stored: chosenRaw.split(separator: "\n").map(String.init)).map(\.id)
    }

    var body: some View {
        ScreenScaffold(title: "Your progress", subtitle: nil) {
            Text("Tap the star to choose what is shown first. Up to four fit.")
                .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            group("Strength", model.tracks.filter(\.isLift))
            group("Cardio", model.tracks.filter { !$0.isLift })
        }
    }

    @ViewBuilder private func group(_ title: LocalizedStringKey, _ tracks: [ProgressTrack]) -> some View {
        if !tracks.isEmpty {
            let shown = shownIds
            ForgeSectionHeading(title)
            NoopCard {
                VStack(spacing: 0) {
                    ForEach(tracks) { track in
                        if track.id != tracks.first?.id { Divider().overlay(StrandPalette.hairline) }
                        HStack(spacing: 0) {
                            star(track, shown: shown)
                            ProgressTrackLink(track: track, name: model.name(track), showsSymbol: false)
                        }
                    }
                }
            }
        }
    }

    private func star(_ track: ProgressTrack, shown: [String]) -> some View {
        let on = shown.contains(track.id)
        // The last one stays and a fifth does not fit; a star that would do nothing is drawn as such.
        let usable = on ? shown.count > 1 : shown.count < ProgressTracks.shownLimit
        return Button {
            chosenRaw = ProgressTracks.toggled(track.id, shown: shown).joined(separator: "\n")
        } label: {
            Image(systemName: on ? "star.fill" : "star")
                .font(StrandFont.headline)
                .foregroundStyle(on ? StrandPalette.metricAmber : StrandPalette.textTertiary)
                .opacity(usable || on ? 1 : 0.4)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!usable)
        .accessibilityLabel(Text(on ? "Shown first" : "Show first"))
        .accessibilityValue(Text(verbatim: model.name(track)))
    }
}

/// One track in full: the verdict, the curve over a chosen span, and its best and latest value.
struct TrainingProgressDetailView: View {
    let name: String
    let text: ProgressTrackText
    @State private var span = Span.year

    private enum Span: Hashable { case quarter, year, all }

    private var track: ProgressTrack { text.track }

    private var points: [ProgressPoint] {
        let days: Int
        switch span {
        case .quarter: days = 90
        case .year: days = 365
        case .all: return track.points
        }
        let from = WeeklyDigestEngine.addDays(Repository.localDayKey(Date()), -(days - 1))
        return track.points.filter { $0.day >= from }
    }

    var body: some View {
        ScreenScaffold(title: LocalizedStringKey(stringLiteral: name), subtitle: nil) {
            NoopCard {
                VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                    VStack(alignment: .leading, spacing: 2) {
                        if !text.verdict.isEmpty {
                            Text(text.verdict).font(StrandFont.title2).foregroundStyle(text.verdictColor)
                        }
                        Text(text.detail).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Picker("Span", selection: $span) {
                        Text("3 months").tag(Span.quarter)
                        Text("1 year").tag(Span.year)
                        Text("All").tag(Span.all)
                    }
                    .pickerStyle(.segmented)
                    Text(text.measureTitle).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                    chart
                }
            }
            if let latest = track.points.last, let best = track.best {
                NoopCard {
                    VStack(spacing: NoopMetrics.space3) {
                        fact(track.direction == .none ? "Longest" : "Best", best)
                        Divider().overlay(StrandPalette.hairline)
                        fact("Last", latest)
                    }
                }
            }
            Text(text.explanation).font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder private var chart: some View {
        let points = self.points
        if points.count < 2 {
            Text("Too few sessions").font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            Chart(points, id: \.startTs) { point in
                let date = Date(timeIntervalSince1970: TimeInterval(point.startTs))
                LineMark(x: .value("Day", date), y: .value("Value", text.display(point.value)))
                    .foregroundStyle(ChartLook.ink(text.color))
                    .lineStyle(ChartLook.line(or: 2)).interpolationMethod(ChartLook.isOn ? .monotone : .linear)
                // Sessions lie weeks apart, so each keeps a small dot; the newest is the large one.
                PointMark(x: .value("Day", date), y: .value("Value", text.display(point.value)))
                    .foregroundStyle(text.color)
                    .symbolSize(ChartLook.isOn && point.startTs == points.last?.startTs ? ChartLook.endSymbol : 16)
            }
            .chartYScale(domain: .automatic(includesZero: false, reversed: track.measure.lowerIsBetter))
            .frame(height: 200)
            .readableChart(text.measureTitle, .dated(points.map {
                (date: Date(timeIntervalSince1970: TimeInterval($0.startTs)), value: text.display($0.value))
            }), as: track.measure == .oneRepMaxKg ? .number(decimals: 1, unit: text.weightUnit.symbol)
                 : .number(unit: track.measure == .minutes ? "min" : ""), style: ReadableChartStyle(color: text.color))
        }
    }

    private func fact(_ title: LocalizedStringKey, _ point: ProgressPoint) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                Text(Date(timeIntervalSince1970: TimeInterval(point.startTs)).formatted(date: .abbreviated, time: .omitted))
                    .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
            Spacer(minLength: NoopMetrics.space2)
            Text(text.format(point.value)).font(StrandFont.number(20)).foregroundStyle(StrandPalette.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }
}
