#if os(iOS)
import SwiftUI
import StrandDesign

// The parts every Today tile is built from (owner 2026-12-07: "schön, grafisch aufwendig, aber nicht overwhelming").
// One header, one figure style, and graphics that glow the way the rings above them do, so a tile reads as part of
// the same instrument rather than as a form. Each part carries no data rule of its own: the tiles hand in what their
// pages already resolved.

/// How strongly a tile's mark glows: not at all since the calm-chrome round (owner 2026-12-14). Only the score rings
/// keep their light; a glow on every bar and line spread the colour over the frame instead of the data.
enum ForgeGlow {
    static func opacity(_ scheme: ColorScheme) -> Double { 0 }
    static let radius: CGFloat = 5
}

/// A tile's head: its symbol in the tile's colour, its name, and on the right an optional short figure and the
/// chevron that says the whole tile opens its page.
struct ForgeTileHeader: View {
    let symbol: String
    let title: String
    let tint: Color
    var trailing: String? = nil
    var chevron = true

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(tint)
                .frame(minWidth: 20)
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(ForgeColor.text)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let trailing {
                Text(verbatim: trailing)
                    .font(ForgeFont.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(ForgeColor.secondary)
                    .lineLimit(1)
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A figure with its unit: large and light, the unit small beside it, as the rings write theirs.
struct ForgeTileFigure: View {
    let value: String
    var unit: String = ""
    var size: CGFloat = 34

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: value)
                .font(ForgeFont.figure(size))
                .foregroundStyle(ForgeColor.text)
                .lineLimit(1)
                .contentTransition(.numericText())
            if !unit.isEmpty {
                Text(verbatim: unit)
                    .font(.system(.footnote, weight: .medium))
                    .foregroundStyle(ForgeColor.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// A ring drawn as the head rings are: a quiet track, the share in the tile's colour with a soft glow, round ends.
/// Anything placed inside sits at its centre.
struct ForgeGlowRing<Center: View>: View {
    let fraction: Double
    let tint: Color
    var lineWidth: CGFloat = 5
    @ViewBuilder var center: () -> Center
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let share = min(max(fraction, 0), 1)
        ZStack {
            Circle().stroke(tint.opacity(0.16), lineWidth: lineWidth)
            if share > 0 {
                Circle()
                    .trim(from: 0, to: share)
                    .stroke(AngularGradient(colors: [tint.opacity(0.65), tint], center: .center,
                                            startAngle: .degrees(0), endAngle: .degrees(360 * share)),
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: tint.opacity(ForgeGlow.opacity(scheme)), radius: ForgeGlow.radius)
            }
            center()
        }
        .padding(lineWidth / 2)
        .accessibilityHidden(true)
    }
}

extension ForgeGlowRing where Center == EmptyView {
    init(fraction: Double, tint: Color, lineWidth: CGFloat = 5) {
        self.init(fraction: fraction, tint: tint, lineWidth: lineWidth) { EmptyView() }
    }
}

/// A share as a bar: a quiet track, the filled part in the tile's colour brightening to its end, which glows. An
/// optional mark shows where the wearer should stand by now.
struct ForgeGlowBar: View {
    let fraction: Double
    let tint: Color
    var height: CGFloat = 8
    /// Where the pace says the wearer should be, as a share of the whole.
    var mark: Double? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let share = min(max(fraction, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.14)).frame(height: height)
                if share > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.55), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(height, width * share), height: height)
                        .shadow(color: tint.opacity(ForgeGlow.opacity(scheme)), radius: ForgeGlow.radius - 1)
                }
                if let mark {
                    Capsule()
                        .fill(ForgeColor.text.opacity(0.55))
                        .frame(width: 2, height: height + 6)
                        .offset(x: min(max(width * mark - 1, 0), width - 2))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: height + 6)
        .accessibilityHidden(true)
    }
}

/// A short series as a soft area: the line in the tile's colour with its glow, a fill fading to nothing under it,
/// and the newest point marked. For a tile, not a chart: no axes, the figures beside it carry the numbers.
struct ForgeGlowArea: View {
    let values: [Double]
    let tint: Color
    var height: CGFloat = 44
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { proxy in
            let points = Self.points(values, in: proxy.size)
            if points.count > 1 {
                ZStack {
                    Self.area(points, height: proxy.size.height)
                        .fill(LinearGradient(colors: [tint.opacity(0.30), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                    Self.line(points)
                        .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .shadow(color: tint.opacity(ForgeGlow.opacity(scheme)), radius: ForgeGlow.radius)
                    if let last = points.last {
                        Circle().fill(tint).frame(width: 7, height: 7)
                            .overlay(Circle().strokeBorder(ForgeColor.card, lineWidth: 1.5))
                            .shadow(color: tint.opacity(ForgeGlow.opacity(scheme)), radius: 4)
                            .position(last)
                    }
                }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard values.count > 1, let lo = values.min(), let hi = values.max() else { return [] }
        let span = max(hi - lo, abs(hi) * 0.02, 1e-9)
        let inset: CGFloat = 4
        let h = size.height - inset * 2
        return values.enumerated().map { i, v in
            CGPoint(x: inset + (size.width - inset * 2) * CGFloat(i) / CGFloat(values.count - 1),
                    y: inset + h * (1 - CGFloat((v - lo) / span)))
        }
    }

    /// A smooth path through the points (a Catmull-Rom curve as Bézier segments), so a week reads as a movement.
    static func line(_ p: [CGPoint]) -> Path {
        var path = Path()
        guard let first = p.first else { return path }
        path.move(to: first)
        for i in 1..<p.count {
            let p0 = p[max(i - 2, 0)], p1 = p[i - 1], p2 = p[i], p3 = p[min(i + 1, p.count - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }

    static func area(_ p: [CGPoint], height: CGFloat) -> Path {
        var path = line(p)
        guard let first = p.first, let last = p.last else { return path }
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}

/// One day of a week strip: done glows in the colour, planned is ringed in it, today carries a dot under its letter.
struct ForgeWeekDay: Identifiable {
    enum State { case done, planned, open }
    let id: String
    let letter: String
    let state: State
    let isToday: Bool
}

/// A week as seven columns: a short pill per day, so the strip reads as a week at a glance.
struct ForgeWeekStrip: View {
    let days: [ForgeWeekDay]
    let tint: Color
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 8) {
            ForEach(days) { day in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(fill(day.state))
                        .overlay {
                            if day.state == .planned {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(tint, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                            }
                        }
                        .frame(height: 22)
                        .shadow(color: day.state == .done ? tint.opacity(ForgeGlow.opacity(scheme)) : .clear, radius: 4)
                    Text(verbatim: day.letter)
                        .font(ForgeFont.caption.weight(day.isToday ? .bold : .regular))
                        .foregroundStyle(day.isToday ? ForgeColor.text : ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func fill(_ state: ForgeWeekDay.State) -> AnyShapeStyle {
        switch state {
        case .done: return AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.7)], startPoint: .top, endPoint: .bottom))
        case .planned: return AnyShapeStyle(tint.opacity(0.10))
        case .open: return AnyShapeStyle(ForgeColor.fill.opacity(0.6))
        }
    }
}

/// What an empty tile says: its symbol on a soft disc of its colour and one line, so an empty tile reads as waiting
/// rather than as broken.
struct ForgeTileEmpty: View {
    let symbol: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(.subheadline, weight: .semibold))
                // In the measure's colour without a disc (calm-chrome round, 2026-12-14).
                .foregroundStyle(tint)
                .frame(width: 24, height: 36)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(ForgeFont.caption)
                .foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

/// A small coloured word for a state ("On track", "Behind"): its colour washed behind it, so the word carries the
/// verdict without shouting in a strong yellow.
struct ForgeStateChip: View {
    let text: String
    var symbol: String? = nil
    let tint: Color

    var body: some View {
        HStack(spacing: 4) {
            if let symbol { Image(systemName: symbol).font(.system(.caption2, weight: .bold)) }
            Text(verbatim: text).font(.system(.caption, weight: .semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(tint.opacity(ForgeOpacity.wash)))
        .lineLimit(1)
    }
}
#endif
