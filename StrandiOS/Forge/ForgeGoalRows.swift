#if os(iOS)
import SwiftUI
import StrandDesign

/// A goal on Today in the new design (owner 2026-12-07): a small ring like the three above, filled as far as the goal
/// has come and glowing in the goal's colour, its symbol inside; beside it the name, the state as a quiet word, where it
/// stands and what is left. The goal's own shape (pace track, week dots, columns) stays on its page, where there is
/// room to read it; Today shows how far, at a glance.
struct ForgeGoalRingRow: View {
    let icon: String
    let tint: Color
    let title: String
    let style: GoalStatusStyle
    /// The headline figure; empty for a goal measured by kind, which only has a next step to say.
    let value: String
    let caption: String
    /// How far the goal has come, nil where it has no share to show (a goal measured by kind).
    let fraction: Double?

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            ForgeGlowRing(fraction: fraction ?? 0, tint: tint, lineWidth: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 8) {
                    Text(verbatim: title)
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(ForgeColor.text)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    ForgeStateChip(text: style.wordText, symbol: style.symbol, tint: style.foreground)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if !value.isEmpty {
                        Text(verbatim: value)
                            .font(ForgeFont.rounded(17, .semibold).monospacedDigit())
                            .foregroundStyle(ForgeColor.text)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    Text(verbatim: caption)
                        .font(ForgeFont.caption)
                        .foregroundStyle(ForgeColor.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Today's daily goals in the new design: how many are done as a glowing bar, the goals as chips under it.
struct ForgeDailyGoalsHead: View {
    let done: Int
    let total: Int
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Today").font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                Text(String(localized: "\(done) of \(total) done"))
                    .font(ForgeFont.caption.monospacedDigit()).foregroundStyle(ForgeColor.secondary)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            ForgeGlowBar(fraction: total > 0 ? Double(done) / Double(total) : 0, tint: tint, height: 6)
        }
        .contentShape(Rectangle())
    }
}
#endif
