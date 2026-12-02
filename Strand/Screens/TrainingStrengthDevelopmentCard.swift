import SwiftUI
import StrandDesign
import StrandAnalytics

// Analysis migration required: no. A new presentation of the same lift directions
// (`StrengthResponseReading`); nothing is computed here beyond formatting.

/// "Strength development" in the new design (design round 2026-12-02): one large figure for the lifts
/// getting stronger, a segmented bar for all three directions, then the lifts themselves, each with its
/// weekly change in the wearer's weight unit. It replaces a donut beside three counters, which said the
/// same numbers twice and named no lift.
struct ForgeStrengthDevelopmentCard: View {
    let response: StrengthResponseReading?
    /// Exercise template id to its name.
    let names: [String: String]

    /// Enough lifts to see the pattern; every lift's own line is on the Strength screen.
    private static let shownLifts = 5

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            ForgeSectionHeading("Strength development", note: String(localized: "Last six weeks"))
            NoopCard {
                if let response, response.evaluated > 0 {
                    filled(response)
                } else {
                    Text("Log a lift at least four times within six weeks to see which way it is moving.")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func filled(_ response: StrengthResponseReading) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space4) {
            // One statement of the count: the figure carries it, the bar shows its share, and the legend names only
            // the colours the figure does not (design check 2026-12-02).
            VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                if response.direction != .rising {
                    Text(headline(response.direction))
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space1) {
                    Text(verbatim: "\(response.rising)")
                        .font(StrandFont.number(48))
                        .foregroundStyle(StrandPalette.statusPositive)
                        .contentTransition(.numericText())
                    Text(verbatim: "/ \(response.evaluated)")
                        .font(StrandFont.number(24))
                        .foregroundStyle(StrandPalette.textTertiary)
                    Text("getting stronger")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                        .padding(.leading, NoopMetrics.space1)
                }
                .accessibilityElement(children: .combine)
            }
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                DirectionSegments(rising: response.rising, unclear: response.unclear, falling: response.falling)
                    .frame(height: 10)
                if response.unclear > 0 || response.falling > 0 {
                    HStack(spacing: NoopMetrics.space4) {
                        if response.unclear > 0 {
                            legend(response.unclear, title: "Unclear", color: StrandPalette.textTertiary)
                        }
                        if response.falling > 0 {
                            legend(response.falling, title: "Falling", color: StrandPalette.statusCritical)
                        }
                    }
                }
            }
            if !response.lifts.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(Self.ordered(response.lifts).prefix(Self.shownLifts).enumerated()), id: \.offset) { index, lift in
                        if index > 0 { Divider().overlay(StrandPalette.hairline) }
                        liftRow(lift)
                    }
                }
            }
            Text("Each lift's estimated best set over six weeks. A direction counts only when the sessions agree.")
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Rising lifts first, the fastest at the top, then falling, then unclear.
    private static func ordered(_ lifts: [LiftTrend]) -> [LiftTrend] {
        func rank(_ d: StrengthResponse) -> Int { d == .rising ? 0 : (d == .falling ? 1 : 2) }
        return lifts.sorted { a, b in
            rank(a.direction) != rank(b.direction) ? rank(a.direction) < rank(b.direction)
                : abs(a.slopePerWeekKg) > abs(b.slopePerWeekKg)
        }
    }

    private func headline(_ direction: StrengthResponse) -> String {
        switch direction {
        case .rising: return String(localized: "Your lifts are getting stronger")
        case .falling: return String(localized: "Your lifts are getting weaker")
        case .unclear, .unknown: return String(localized: "No clear direction across your lifts yet")
        }
    }

    private func legend(_ count: Int, title: LocalizedStringKey, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(verbatim: "\(count)")
                .font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(StrandPalette.textPrimary)
            Text(title)
                .font(StrandFont.caption)
                .foregroundStyle(StrandPalette.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func liftRow(_ lift: LiftTrend) -> some View {
        let style = Self.style(lift.direction)
        return HStack(spacing: NoopMetrics.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(names[lift.templateId] ?? String(localized: "Exercise"))
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
                    .lineLimit(1)
                Text(rate(lift))
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: NoopMetrics.space2)
            Label(style.title, systemImage: style.symbol)
                .font(StrandFont.caption.weight(.semibold))
                .foregroundStyle(style.color)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(style.color.opacity(0.16), in: Capsule())
        }
        .padding(.vertical, NoopMetrics.space3)
        .accessibilityElement(children: .combine)
    }

    /// The weekly change in the unit the wearer lifts in; repetitions for a bodyweight movement.
    private func rate(_ lift: LiftTrend) -> String {
        guard lift.direction != .unclear else { return String(localized: "No clear trend yet") }
        if lift.isBodyweight {
            let reps = lift.slopePerWeekKg.formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always()))
            return String(localized: "\(reps) repetitions a week")
        }
        // One decimal is what a week of plates can move; two read as false precision.
        let unit = TrainingPreferences.weightUnit
        let value = TrainingPreferences.displayWeight(lift.slopePerWeekKg, unit: unit)
            .formatted(.number.precision(.fractionLength(1)).sign(strategy: .always()))
        let weight = "\(value) \(unit.symbol)"
        return String(localized: "\(weight) a week")
    }

    private static func style(_ direction: StrengthResponse) -> (title: String, symbol: String, color: Color) {
        switch direction {
        case .rising: return (String(localized: "Rising"), "arrow.up.right", StrandPalette.statusPositive)
        case .falling: return (String(localized: "Falling"), "arrow.down.right", StrandPalette.statusCritical)
        case .unclear, .unknown: return (String(localized: "Unclear"), "minus", StrandPalette.textSecondary)
        }
    }
}

/// Three rounded segments, one per direction, each as wide as its share; an empty direction takes no room.
private struct DirectionSegments: View {
    let rising: Int
    let unclear: Int
    let falling: Int
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let parts = [(rising, StrandPalette.statusPositive), (unclear, StrandPalette.textTertiary),
                     (falling, StrandPalette.statusCritical)].filter { $0.0 > 0 }
        let total = max(1, rising + unclear + falling)
        GeometryReader { proxy in
            let gaps = CGFloat(max(0, parts.count - 1)) * 3
            HStack(spacing: 3) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    Capsule()
                        .fill(part.1)
                        .frame(width: max(6, (proxy.size.width - gaps) * CGFloat(part.0) / CGFloat(total)))
                }
            }
            .scaleEffect(x: shown ? 1 : 0.02, y: 1, anchor: .leading)
        }
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(.spring(response: 0.7, dampingFraction: 0.85)) { shown = true } }
        }
        .accessibilityHidden(true)
    }
}
