import SwiftUI

/// The one look every chart in the new design has (Android `ForgeChart`): a line that grows from light to full over time
/// and never overshoots a reading, one dot on the newest value, hairline grid lines, and bars whose past days stand in a
/// quieter step of the same tone. The active theme's `charts` group (`ThemeCharts`) sets the measures; by default a
/// 2.5 pt line in the data colour.
public enum ChartLook {
    /// Whether the new design draws. The shipped design keeps its own marks.
    public static var isOn: Bool { NoopVisualStyle.skin == .forge }

    private static var look: ThemeCharts { .active }

    /// A chart's main line.
    public static var line: StrokeStyle { StrokeStyle(lineWidth: CGFloat(look.lineWidth), lineCap: .round, lineJoin: .round) }
    /// The same line where the shipped design draws the chart too, in the width it has there.
    public static func line(or width: CGFloat) -> StrokeStyle {
        isOn ? line : StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
    /// A line of the grid; nil leaves the shipped design the system's own.
    /// Under a theme without a grid the line is too thin to leave a trace (a width of 0 would draw the thinnest one).
    public static var grid: StrokeStyle? { isOn ? StrokeStyle(lineWidth: max(0.001, CGFloat(look.gridWidth))) : nil }
    /// The newest reading's dot, across. Under a theme without the dot it is as wide as the line, so the line simply
    /// ends there and a single reading still shows.
    public static var endDot: CGFloat { look.endPoint ? 8 : CGFloat(look.lineWidth) }
    /// The same dot as Swift Charts asks for it, by its area.
    public static var endSymbol: CGFloat { look.endPoint ? dotSymbol : .pi / 4 * endDot * endDot }
    /// A reading picked out by hand or for what it is (the night's lowest pulse), by its area; the same under every theme.
    public static var dotSymbol: CGFloat { 50 }
    /// A past day beside today, in the same tone.
    public static var past: Double { look.pastOpacity }
    /// The wearer's usual range behind a line, and the same fill in its legend.
    public static var range: Double { look.rangeOpacity }
    /// A bar's corners: the theme's, or the chart's own.
    public static func barRadius(or own: CGFloat) -> CGFloat { look.barRadius.map { CGFloat($0) } ?? own }
    /// An estimated stretch beside a measured one, `width` wide (the main line's without it): broken into dashes or
    /// dots, so the difference shows without colour. A bar is outlined with it instead of filled.
    public static func estimated(width: CGFloat? = nil) -> StrokeStyle {
        let w = width ?? CGFloat(look.lineWidth)
        // Round ends add half the width on either side of every dash.
        return look.estimated == .dotted ? StrokeStyle(lineWidth: w, lineCap: .round, dash: [0.01, w * 2])
                                         : StrokeStyle(lineWidth: w, lineCap: .round, dash: [w * 2, w * 2.4])
    }
    /// The fill under a line, at its top.
    public static var floor: Double { 0.18 }

    /// A line's own colour from its oldest reading, lighter, to its newest, full; the main text colour the same way
    /// under a theme with neutral lines.
    public static func overTime(_ tone: Color) -> LinearGradient {
        let tone = lineTone(tone)
        return LinearGradient(colors: [tone.opacity(0.45), tone], startPoint: .leading, endPoint: .trailing)
    }

    /// The main line's one colour at its newest reading: the measure's, or the main text colour under a neutral theme.
    static func lineTone(_ tone: Color) -> Color { look.line == .neutral ? StrandPalette.textPrimary : tone }

    /// `overTime` in the new design, the flat colour in the shipped one.
    public static func ink(_ tone: Color) -> AnyShapeStyle { isOn ? AnyShapeStyle(overTime(tone)) : AnyShapeStyle(tone) }

    /// A monotone cubic (Fritsch and Carlson) through points ordered by x. Between two neighbours the curve never leaves
    /// the range they span, so a rounded line cannot show a peak nobody measured.
    public static func monotone(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 2 else {
            points.dropFirst().forEach { path.addLine(to: $0) }
            return path
        }
        let n = points.count
        let slopes = (0..<(n - 1)).map { k -> CGFloat in
            let dx = points[k + 1].x - points[k].x
            return dx == 0 ? 0 : (points[k + 1].y - points[k].y) / dx
        }
        var tangents = [CGFloat](repeating: 0, count: n)
        tangents[0] = slopes[0]
        tangents[n - 1] = slopes[n - 2]
        for k in 1..<(n - 1) where slopes[k - 1] * slopes[k] > 0 { tangents[k] = (slopes[k - 1] + slopes[k]) / 2 }
        for k in 0..<(n - 1) {
            guard slopes[k] != 0 else { tangents[k] = 0; tangents[k + 1] = 0; continue }
            let a = tangents[k] / slopes[k], b = tangents[k + 1] / slopes[k], h = a * a + b * b
            guard h > 9 else { continue }
            let t = 3 / h.squareRoot()
            tangents[k] = t * a * slopes[k]
            tangents[k + 1] = t * b * slopes[k]
        }
        for k in 0..<(n - 1) {
            let from = points[k], to = points[k + 1], dx = (to.x - from.x) / 3
            path.addCurve(to: to, control1: CGPoint(x: from.x + dx, y: from.y + tangents[k] * dx),
                          control2: CGPoint(x: to.x - dx, y: to.y - tangents[k + 1] * dx))
        }
        return path
    }

    /// One of the five steps of a calendar's single tone, 0 the quietest day and 4 the fullest.
    public static func step(_ step: Int, of tone: Color) -> Color {
        tone.opacity(0.28 + 0.18 * Double(min(max(step, 0), 4)))
    }

    /// The step a day's share of the fullest day falls in.
    public static func step(share: Double) -> Int { min(4, max(0, Int(share * 5))) }

    /// The columns of a week calendar whose month name would run into the next one: a month that shows only its last
    /// days, fewer than three columns before the next name.
    public static func crowdedMonths(_ labelled: [Bool]) -> [Int] {
        let columns = labelled.indices.filter { labelled[$0] }
        return zip(columns, columns.dropFirst()).filter { $1 - $0 < 3 }.map(\.0)
    }

    /// The tone of a gradient that only grows denser, nil where its colours differ and therefore carry the value.
    static func singleTone(_ gradient: Gradient) -> Color? {
        guard let first = gradient.stops.first?.color, let last = gradient.stops.last?.color else { return nil }
        let a = ColorComponentCache.components(of: first), b = ColorComponentCache.components(of: last)
        let same = abs(a.r - b.r) < 0.02 && abs(a.g - b.g) < 0.02 && abs(a.b - b.b) < 0.02
        return same ? last : nil
    }
}

/// The newest reading: one flat dot with a rim in the card's own ground, so it stands off the line.
public struct ChartEndDot: View {
    private let color: Color

    public init(color: Color) { self.color = color }

    public var body: some View {
        Circle().fill(color)
            .frame(width: ChartLook.endDot, height: ChartLook.endDot)
            .padding(ThemeCharts.active.endPoint ? 1.5 : 0)
            .background(StrandPalette.surfaceRaised, in: Circle())
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The newest reading's figure beside its dot, on the side the line does not come from and always inside the chart.
struct ChartEndValue: View {
    let text: String
    let at: CGPoint
    /// Where the line comes from, in the same coordinates.
    let previousY: CGFloat?
    let container: CGSize
    @State private var size: CGSize = .zero

    var body: some View {
        Text(text)
            .font(StrandFont.caption.weight(.semibold)).monospacedDigit()
            .foregroundStyle(StrandPalette.textPrimary)
            .fixedSize()
            .background(GeometryReader { g in
                Color.clear
                    .onAppear { size = g.size }
                    .onChangeCompat(of: g.size) { size = $0 }
            })
            .position(Self.center(size: size, at: at, previousY: previousY, container: container))
            .opacity(size == .zero ? 0 : 1)
            .allowsHitTesting(false)
    }

    static func center(size: CGSize, at: CGPoint, previousY: CGFloat?, container: CGSize) -> CGPoint {
        let reach = ChartLook.endDot + size.height / 2
        let above = at.y - reach, below = at.y + reach
        let fitsAbove = above - size.height / 2 >= 0
        let fitsBelow = below + size.height / 2 <= container.height
        let comesFromAbove = (previousY ?? at.y) < at.y
        let y = comesFromAbove ? (fitsBelow ? below : above) : (fitsAbove ? above : below)
        // The figure's right edge lines up with the dot's, moved inward where it would leave the chart.
        let half = size.width / 2
        let x = min(max(at.x + ChartLook.endDot / 2 - half, half), max(half, container.width - half))
        return CGPoint(x: x, y: y)
    }
}
