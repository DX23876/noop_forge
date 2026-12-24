import SwiftUI

/// The sums behind `StyledScoreRing`, the same on both phones (Android `ForgeStyledRing`).
public enum StyledRingGeometry {
    /// How many blocks a segment ring has: fewer on a small ring, so each stays readable.
    public static func segments(diameter: CGFloat) -> Int { diameter < 70 ? 28 : 36 }

    /// How many blocks are lit at `fraction`: none at zero, at least one above it.
    public static func lit(fraction: Double, of count: Int) -> Int {
        let share = min(max(fraction, 0), 1)
        return share > 0 ? max(1, Int((share * Double(count)).rounded())) : 0
    }

    /// The share of a block's step that is drawn; the rest is the gap.
    static let blockShare: CGFloat = 0.6

    /// The wave's height on a filling disc: calm in the middle, none when empty or full.
    static func waveHeight(diameter: CGFloat, fraction: CGFloat) -> CGFloat {
        diameter * 0.025 * min(1, min(fraction, 1 - fraction) * 8)
    }
}

/// A still score ring in one of the kinds a theme can bring besides the living, classic and coloured one
/// (`ScoreRingStyle.isStyled`). It draws in the caller's tint, takes the theme's ring thickness and ends
/// (`ThemeRingStyle.active`) and runs no clock: the arc springs in once and again when the value changes.
public struct StyledScoreRing: View {
    let kind: ScoreRingStyle
    let metric: OrganicScoreMetric
    /// 0...1, nil without a score: an empty track and `text`.
    let fraction: Double?
    /// The number as shown, or what stands for a missing one.
    let text: String
    let tint: Color
    let diameter: CGFloat

    public init(kind: ScoreRingStyle, metric: OrganicScoreMetric, fraction: Double?, text: String, tint: Color,
                diameter: CGFloat) {
        self.kind = kind
        self.metric = metric
        self.fraction = fraction
        self.text = text
        self.tint = tint
        self.diameter = diameter
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.drawsStill) private var drawsStill
    @State private var appeared = false

    @Environment(\.picturedRings) private var picturedRings
    private var style: ThemeRingStyle { picturedRings ?? .active }
    private var target: CGFloat { CGFloat(min(max(fraction ?? 0, 0), 1)) }
    private var filled: CGFloat { appeared || drawsStill ? target : 0 }

    public var body: some View {
        ZStack {
            switch kind {
            case .segments: segments
            case .dial: dial
            case .gauge: gauge
            case .level: level
            case .figure: EmptyView()
            default: neon
            }
            figure
        }
        .frame(width: diameter, height: diameter)
        .animation(reduceMotion ? nil : .spring(response: 0.9, dampingFraction: 0.86), value: filled)
        .onAppear { appeared = true }
    }

    // MARK: Number

    @ViewBuilder private var figure: some View {
        if kind == .figure {
            VStack(spacing: diameter * 0.05) {
                Image(systemName: Self.symbol(metric))
                    .font(.system(size: diameter * 0.2, weight: .semibold))
                    .foregroundStyle(tint)
                number(0.46)
            }
        } else {
            number(kind == .dial ? 0.4 : 0.36)
                .padding(.horizontal, diameter * 0.15)
        }
    }

    private func number(_ share: CGFloat) -> some View {
        Text(verbatim: text)
            .font(StrandFont.rounded(diameter * share, weight: .bold))
            .monospacedDigit()
            .foregroundStyle((kind == .neon || kind == .figure) && colorScheme == .dark && fraction != nil ? tint : StrandPalette.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    /// The symbol each score carries where no ring is drawn.
    static func symbol(_ metric: OrganicScoreMetric) -> String {
        switch metric {
        case .charge: return "bolt.heart.fill"
        case .effort: return "bolt.fill"
        case .rest: return "moon.fill"
        }
    }

    // MARK: Kinds

    /// The arc from 12 o'clock clockwise.
    private var arc: some Shape { Circle().trim(from: 0, to: max(0.0001, filled)).rotation(.degrees(-90)) }

    @ViewBuilder private var neon: some View {
        let line = style.stroke(diameter * 0.07)
        Circle().stroke(style.track(tint.opacity(0.14)), lineWidth: line.lineWidth)
        if target > 0 {
            arc.stroke(tint.opacity(colorScheme == .dark ? 0.55 : 0.4), style: line).blur(radius: diameter * 0.05)
            arc.stroke(tint, style: line)
        }
    }

    @ViewBuilder private var segments: some View {
        let count = StyledRingGeometry.segments(diameter: diameter)
        let step = .pi * diameter / CGFloat(count)
        let block = step * StyledRingGeometry.blockShare
        let line = StrokeStyle(lineWidth: style.lineWidth(diameter * 0.11), lineCap: .butt,
                               dash: [block, step - block], dashPhase: -(step - block) / 2)
        Circle().rotation(.degrees(-90)).stroke(tint.opacity(0.16), style: line)
        if target > 0 {
            // The arc ends on a whole block; its spring still sweeps over them.
            let lit = CGFloat(StyledRingGeometry.lit(fraction: Double(target), of: count)) / CGFloat(count)
            Circle().trim(from: 0, to: max(0.0001, appeared || drawsStill ? lit : 0)).rotation(.degrees(-90))
                .stroke(tint, style: line)
        }
    }

    @ViewBuilder private var dial: some View {
        let dot = style.lineWidth(diameter * 0.11)
        Circle().stroke(StrandPalette.textPrimary.opacity(0.22), lineWidth: max(1, diameter * 0.018))
        if target > 0 {
            arc.stroke(tint, style: StrokeStyle(lineWidth: style.lineWidth(diameter * 0.035), lineCap: .round))
            Circle().fill(tint).frame(width: dot, height: dot)
                .offset(y: -diameter / 2)
                .rotationEffect(.degrees(360 * Double(filled)))
        }
    }

    @ViewBuilder private var gauge: some View {
        let line = style.stroke(diameter * 0.11)
        Circle().trim(from: 0, to: 0.75).rotation(.degrees(135)).stroke(style.track(tint.opacity(0.18)), style: line)
        if target > 0 {
            Circle().trim(from: 0, to: max(0.0001, 0.75 * filled)).rotation(.degrees(135)).stroke(tint, style: line)
        }
    }

    @ViewBuilder private var level: some View {
        Circle().fill(tint.opacity(0.14))
        if target > 0 {
            RingLevelShape(fraction: filled).fill(tint.opacity(colorScheme == .dark ? 0.5 : 0.42)).clipShape(Circle())
        }
        Circle().strokeBorder(tint, lineWidth: diameter * 0.028)
    }
}

/// A square filled from below to `fraction`, its upper edge one gentle wave.
private struct RingLevelShape: Shape {
    var fraction: CGFloat
    var animatableData: CGFloat {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let share = min(max(fraction, 0), 1)
        let top = rect.maxY - rect.height * share
        let wave = StyledRingGeometry.waveHeight(diameter: rect.width, fraction: share)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        for step in 0...24 {
            let x = CGFloat(step) / 24
            path.addLine(to: CGPoint(x: rect.minX + rect.width * x, y: top + wave * sin(x * 2 * .pi)))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
