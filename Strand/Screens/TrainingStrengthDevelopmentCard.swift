import SwiftUI
import StrandDesign
import StrandAnalytics

// Analysis migration required: no. A new presentation of the same lift directions
// (`StrengthResponseReading`); nothing is computed here beyond formatting.

/// "Strength development" in the new design (design round 2026-12-02, second pass): one sentence with the
/// count, then the lifts as a plain list, each with its weekly change in the wearer's weight unit. The first
/// pass (a large green figure, a segmented bar with its own legend, a tinted badge per lift and a footnote)
/// said the count three times and read as generated.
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
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            Text("\(response.rising) of \(response.evaluated) lifts are getting stronger")
                .font(StrandFont.headline)
                .foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if !response.lifts.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(Self.ordered(response.lifts).prefix(Self.shownLifts).enumerated()), id: \.offset) { index, lift in
                        if index > 0 { Divider().overlay(StrandPalette.hairline) }
                        liftRow(lift)
                    }
                }
            }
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

    private func liftRow(_ lift: LiftTrend) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space3) {
            Text(names[lift.templateId] ?? String(localized: "Exercise"))
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textPrimary)
                .lineLimit(1)
            Spacer(minLength: NoopMetrics.space2)
            Text(rate(lift))
                .font(StrandFont.subhead.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Self.color(lift.direction))
                .lineLimit(1)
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

    private static func color(_ direction: StrengthResponse) -> Color {
        switch direction {
        case .rising: return StrandPalette.statusPositive
        case .falling: return StrandPalette.statusCritical
        case .unclear, .unknown: return StrandPalette.textTertiary
        }
    }
}
