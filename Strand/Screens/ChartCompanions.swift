import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign

// Analysis migration required: no.

/// One more curve over the pulse of the day or of the night, at the wearer's wish.
enum ChartCompanionKind: String, CaseIterable, Identifiable {
    case pulse, hrv, breathing, movement, stress
    var id: String { rawValue }

    var label: String {
        switch self {
        case .pulse: return String(localized: "Pulse")
        case .hrv: return String(localized: "HRV")
        case .breathing: return String(localized: "Breathing")
        case .movement: return String(localized: "Movement")
        case .stress: return String(localized: "Stress")
        }
    }

    var color: Color {
        switch self {
        case .pulse: return StrandPalette.metricRose
        case .hrv: return StrandPalette.metricPurple
        case .breathing: return StrandPalette.metricCyan
        case .movement: return StrandPalette.metricAmber
        case .stress: return StrandPalette.effortColor
        }
    }

    /// The streams that can fill it, the first with readings wins.
    private var streams: [Repository.TimelineMetric] {
        switch self {
        case .pulse: return [.hr]
        case .hrv: return [.hrv]
        case .breathing: return [.respiration]
        case .movement: return [.motion, .ouraMovement]
        case .stress: return []
        }
    }

    private var gapKind: ChartGapKind {
        switch self {
        case .pulse: return .pulse
        case .hrv: return .hrv
        case .breathing: return .breathing
        case .movement: return .movement
        case .stress: return .stress
        }
    }

    func format(_ v: Double) -> String {
        switch self {
        case .pulse, .hrv: return "\(Int(v.rounded()))"
        case .breathing, .stress: return UnitFormatter.localizedMark(String(format: "%.1f", v))
        case .movement: return UnitFormatter.localizedMark(String(format: "%.2f", v))
        }
    }

    /// Its curve between two moments; nil without at least two readings.
    @MainActor
    func load(_ repo: Repository, from: Date, to: Date) async -> ChartCompanion? {
        var points: [TrendPoint] = []
        if self == .stress {
            guard Calendar.current.isDateInToday(to.addingTimeInterval(-1)) || Calendar.current.isDateInToday(from) else { return nil }
            points = (await StressDayCurve.today(repo: repo)?.result.timeline ?? []).compactMap { hour in
                hour.level.map { TrendPoint(date: Date(timeIntervalSince1970: TimeInterval(hour.startTs)), value: $0) }
            }.filter { $0.date >= from && $0.date <= to }
        } else {
            for stream in streams where points.count < 2 {
                points = await repo.timelineSeries(metric: stream, from: Int(from.timeIntervalSince1970),
                                                   to: Int(to.timeIntervalSince1970), targetPoints: 160).points
            }
        }
        guard points.count >= 2 else { return nil }
        // Joined as far as the shared rule goes across a silence, and no farther.
        let joins = ChartGapRule.joins(times: points.map { Int($0.date.timeIntervalSince1970) }, kind: gapKind)
        return ChartCompanion(name: label, points: points, color: color, joins: TimeInterval(joins), format: format)
    }
}

/// The companions a chart can show and the one it does. Loaded once per window; the choice stays with the page.
@MainActor
final class ChartCompanions: ObservableObject {
    @Published private(set) var offered: [ChartCompanionKind: ChartCompanion] = [:]
    @Published var chosen: ChartCompanionKind? {
        didSet { UserDefaults.standard.set(chosen?.rawValue, forKey: key) }
    }
    private let key: String

    /// `page` names the page the choice is remembered for.
    init(page: String) {
        key = "chart.companion.\(page)"
        chosen = UserDefaults.standard.string(forKey: key).flatMap(ChartCompanionKind.init(rawValue:))
    }

    var shown: ChartCompanion? { chosen.flatMap { offered[$0] } }

    func load(_ kinds: [ChartCompanionKind], repo: Repository, from: Date, to: Date) async {
        var found: [ChartCompanionKind: ChartCompanion] = [:]
        for kind in kinds {
            if let curve = await kind.load(repo, from: from, to: to) { found[kind] = curve }
            guard !Task.isCancelled else { return }
        }
        offered = found
    }
}

/// The buttons under a curve: one per second curve that has data, at most one lit. Nothing at all without any.
struct ChartCompanionButtons: View {
    @ObservedObject var companions: ChartCompanions

    var body: some View {
        let kinds = ChartCompanionKind.allCases.filter { companions.offered[$0] != nil }
        if !kinds.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(kinds) { kind in
                        let on = companions.chosen == kind
                        Button { companions.chosen = on ? nil : kind } label: {
                            HStack(spacing: 6) {
                                Circle().fill(kind.color).frame(width: 7, height: 7)
                                Text(verbatim: kind.label).font(StrandFont.subhead.weight(on ? .semibold : .regular))
                                    .foregroundStyle(on ? StrandPalette.textPrimary : StrandPalette.textSecondary)
                            }
                            .padding(.horizontal, 12).frame(minHeight: 32)
                            .background(Capsule().fill(on ? kind.color.opacity(0.18) : StrandPalette.surfaceInset))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint(Text(on ? "Takes this curve away" : "Lays this curve over the chart"))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .padding(.vertical, -6)
        }
    }
}
