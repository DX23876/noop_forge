#if !os(watchOS)
import SwiftUI

/// A second curve laid over a chart of the day or the night at the wearer's wish: breathing over the pulse, say. It has
/// a scale of its own at the trailing edge, in its own colour, so the two are never read as one measure.
public struct ChartCompanion {
    public let name: String
    /// Oldest first.
    public let points: [TrendPoint]
    /// Its own scale.
    public let range: ClosedRange<Double>
    public let color: Color
    public let format: (Double) -> String
    /// The farthest two readings may lie apart and still be joined, in seconds.
    public let joins: TimeInterval

    public init(name: String, points: [TrendPoint], color: Color, joins: TimeInterval, format: @escaping (Double) -> String) {
        self.name = name
        self.color = color
        self.format = format
        self.joins = joins
        let sorted = points.sorted { $0.date < $1.date }
        self.points = sorted
        self.range = Self.scale(sorted.map(\.value))
    }

    /// Room above and below the readings, so the curve touches neither edge; a flat one lies in the middle.
    static func scale(_ values: [Double]) -> ClosedRange<Double> {
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        guard high > low else { return (low - 1)...(high + 1) }
        let room = (high - low) * 0.15
        return (low - room)...(high + room)
    }

    /// Where a value stands between the bottom (0) and the top (1) of the plot.
    public func share(_ value: Double) -> Double {
        min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    /// The labels of its scale: the lower and the upper quarter and the middle, as shares of the plot's height.
    static let marks: [Double] = [0.15, 0.5, 0.85]

    public func label(atShare share: Double) -> String { format(range.lowerBound + (range.upperBound - range.lowerBound) * share) }

    /// Its value at a moment: the nearest reading no farther away than two readings may lie apart.
    public func reading(at date: Date) -> TrendPoint? {
        guard let near = nearestTrendPoint(to: date, in: points), abs(near.date.timeIntervalSince(date)) <= joins else { return nil }
        return near
    }

    /// "Breathing 14.2", for the line beside the main reading.
    public func said(at date: Date) -> String? { reading(at: date).map { "\(name) \(format($0.value))" } }

    /// The readings as unbroken stretches.
    public var stretches: [[TrendPoint]] {
        points.reduce(into: []) { out, p in
            if let last = out.last?.last, p.date.timeIntervalSince(last.date) <= joins { out[out.count - 1].append(p) } else { out.append([p]) }
        }
    }

    /// Draws the curve over a plot whose left edge is `from` and whose right edge is `to`.
    public func draw(in context: inout GraphicsContext, plot: CGRect, from: Date, to: Date) {
        let span = to.timeIntervalSince(from)
        guard span > 0 else { return }
        for stretch in stretches {
            let line = stretch.map { p in
                CGPoint(x: plot.minX + plot.width * p.date.timeIntervalSince(from) / span,
                        y: plot.maxY - plot.height * share(p.value))
            }
            if line.count == 1 {
                context.fill(Path(ellipseIn: CGRect(x: line[0].x - 1.5, y: line[0].y - 1.5, width: 3, height: 3)), with: .color(color))
            } else {
                context.stroke(ChartLook.monotone(line), with: .color(color),
                               style: StrokeStyle(lineWidth: max(1.5, ChartLook.line.lineWidth * 0.7), lineCap: .round, lineJoin: .round))
            }
        }
    }
}

/// The scale of a companion, at the trailing edge of the plot in its colour.
public struct ChartCompanionScale: View {
    private let companion: ChartCompanion
    public init(_ companion: ChartCompanion) { self.companion = companion }

    public var body: some View {
        GeometryReader { geo in
            ForEach(ChartCompanion.marks, id: \.self) { share in
                Text(verbatim: companion.label(atShare: share))
                    .font(StrandFont.caption).monospacedDigit()
                    .foregroundStyle(companion.color.legibleText)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 2)
                    .background(StrandPalette.surfaceRaised.opacity(0.75), in: RoundedRectangle(cornerRadius: 3))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .position(x: geo.size.width / 2, y: geo.size.height * (1 - share))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
