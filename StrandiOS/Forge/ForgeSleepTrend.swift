#if os(iOS)
import SwiftUI
import Charts
import WhoopStore
import StrandDesign

/// The measure the Sleep history draws. Hours stay bars against the need; every other measure is a line on a
/// labelled scale with the wearer's usual as a dotted rule, so a drift over weeks reads at a glance.
enum SleepTrendMetric: String, CaseIterable, Identifiable {
    case hours, efficiency, consistency, restorative, restingHr, hrv, breathing
    var id: String { rawValue }

    var label: String {
        switch self {
        case .hours: String(localized: "Hours")
        case .efficiency: String(localized: "Efficiency")
        case .consistency: String(localized: "Consistency")
        case .restorative: String(localized: "Restorative")
        case .restingHr: String(localized: "Resting HR")
        case .hrv: String(localized: "HRV")
        case .breathing: String(localized: "Breathing")
        }
    }

    var unit: String {
        switch self {
        case .hours, .restorative: "h"
        case .efficiency, .consistency: "%"
        case .restingHr: "bpm"
        case .hrv: "ms"
        case .breathing: String(localized: "breaths/min")
        }
    }

    /// Whether a higher value is the better night; the caption says which way is good.
    var higherIsBetter: Bool { self != .restingHr && self != .breathing }

    func value(_ d: DailyMetric, consistency: [String: Double]) -> Double? {
        switch self {
        case .hours: d.totalSleepMin.map { $0 / 60 }
        case .efficiency: d.efficiency.map { $0 <= 1.5 ? $0 * 100 : $0 }
        case .consistency: consistency[d.day]
        case .restorative:
            d.deepMin.flatMap { deep in d.remMin.map { (deep + $0) / 60 } }.flatMap { $0 > 0 ? $0 : nil }
        case .restingHr: d.restingHr.map(Double.init)
        case .hrv: d.avgHrv
        case .breathing: d.respRateBpm
        }
    }

    func format(_ v: Double) -> String {
        switch self {
        case .hours, .restorative: ForgeTodayView.hoursMinutes(v * 60)
        case .breathing: UnitFormatter.localizedMark(String(format: "%.1f", v))
        default: "\(Int(v.rounded()))"
        }
    }
}

/// The row of measures above the history chart.
struct SleepTrendMetricPicker: View {
    @Binding var selection: SleepTrendMetric

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(SleepTrendMetric.allCases) { metric in
                    let on = metric == selection
                    Button { withAnimation(.snappy) { selection = metric } } label: {
                        Text(metric.label)
                            .font(.system(.subheadline, weight: on ? .semibold : .medium))
                            .foregroundStyle(on ? ForgeColor.onAccent : ForgeColor.text)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(Capsule().fill(on ? ForgeColor.rest : ForgeColor.fill))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// One measure night by night as a line on a labelled scale, the usual as a dotted rule, the latest night
/// marked and named above the chart.
struct SleepTrendLineChart: View {
    let metric: SleepTrendMetric
    let points: [(Date, Double)]
    let showsPoints: Bool

    private var usual: Double? {
        let sorted = points.map(\.1).sorted()
        guard !sorted.isEmpty else { return nil }
        return sorted[sorted.count / 2]
    }

    private var domain: ClosedRange<Double> {
        let values = points.map(\.1) + (usual.map { [$0] } ?? [])
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let pad = max((hi - lo) * 0.25, metric == .breathing ? 0.5 : 1)
        return (lo - pad)...(hi + pad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let last = points.last {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(metric.format(last.1))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(ForgeColor.text)
                    Text(metric.unit).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    Spacer()
                    if let usual {
                        Text("usually \(metric.format(usual)) \(metric.unit)")
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                }
            }
            Chart {
                if let usual {
                    RuleMark(y: .value("Usual", usual))
                        .foregroundStyle(ForgeColor.restInk.opacity(0.8))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [2, 4]))
                }
                ForEach(Array(points.enumerated()), id: \.offset) { _, p in
                    AreaMark(x: .value("Night", p.0, unit: .day),
                             yStart: .value("Base", domain.lowerBound), yEnd: .value(metric.label, p.1))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(colors: [ForgeColor.rest.opacity(0.28), ForgeColor.rest.opacity(0)],
                                                        startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Night", p.0, unit: .day), y: .value(metric.label, p.1))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(ForgeColor.rest)
                        .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    if showsPoints {
                        PointMark(x: .value("Night", p.0, unit: .day), y: .value(metric.label, p.1))
                            .foregroundStyle(ForgeColor.rest).symbolSize(28)
                    }
                }
                if let last = points.last {
                    PointMark(x: .value("Night", last.0, unit: .day), y: .value(metric.label, last.1))
                        .foregroundStyle(ForgeColor.text).symbolSize(60)
                }
            }
            .chartYScale(domain: domain)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(ForgeColor.separator.opacity(0.5))
                    AxisValueLabel {
                        if let v = value.as(Double.self) { Text(metric.format(v)).font(.caption2) }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            }
            .frame(height: 170)
            HStack(spacing: 6) {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { _ in Circle().fill(ForgeColor.restInk).frame(width: 2.5, height: 2.5) }
                }
                Text(metric.higherIsBetter ? "Your usual · higher is better" : "Your usual · lower is better")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(metric.label) night by night"))
    }
}
#endif
