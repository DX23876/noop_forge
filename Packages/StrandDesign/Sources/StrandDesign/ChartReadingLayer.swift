#if !os(watchOS)
import SwiftUI
import Charts

/// A card's or a page's own headline that becomes the reading while a finger is on the chart, at the same place and
/// height, so one figure stands there and never two.
public struct ChartReadingSwitch<Rest: View>: View {
    @ObservedObject private var reader: ChartReader
    private let reading: (Int) -> ChartReading?
    private let rest: Rest

    public init(_ reader: ChartReader, reading: @escaping (Int) -> ChartReading?, @ViewBuilder rest: () -> Rest) {
        self.reader = reader
        self.reading = reading
        self.rest = rest()
    }

    public var body: some View {
        let isReading = reader.index.flatMap(reading) != nil
        ZStack(alignment: .leading) {
            rest.opacity(isReading ? 0 : 1)
            if isReading { ChartReadout(reader, rest: nil, reading: reading) }
        }
    }
}

/// The line, the dot and the touch of any Swift Charts chart, for its `chartOverlay`. Pass the chart's places and how a
/// place is drawn; the headline above the chart is `ChartReadout` or `ChartReadingSwitch` on the same reader.
public struct ChartReadingLayer: View {
    /// What the chart's x axis counts in: moments, whole numbers, numbers, whole numbers written as categories
    /// ("0", "1"), or the names of its columns in order.
    public enum Axis { case date, place, number, category, names([String]) }

    private let proxy: ChartProxy
    private let reader: ChartReader
    private let spots: [ChartSpot]
    private let axis: Axis
    private let color: (ChartSpot) -> Color
    /// What a short tap on a place does, for a chart whose days open.
    private let tapped: ((Int) -> Void)?

    public init(_ proxy: ChartProxy, reader: ChartReader, spots: [ChartSpot], axis: Axis = .date,
                tapped: ((Int) -> Void)? = nil, color: @escaping (ChartSpot) -> Color) {
        self.tapped = tapped
        self.proxy = proxy
        self.reader = reader
        self.spots = spots
        self.axis = axis
        self.color = color
    }

    public var body: some View {
        GeometryReader { geo in
            let plot = proxy.plotRectCompat(in: geo)
            ChartReadMark(reader, height: plot.maxY) { index in
                guard spots.indices.contains(index), let x = x(spots[index].at) else { return nil }
                return (x + plot.minX, spots[index].value.flatMap { proxy.position(forY: $0) }.map { min(max($0, 0), plot.height) + plot.minY }, color(spots[index]))
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .chartReadable(reader, count: spots.count) { place($0, plot) }
            .modifier(ChartTap(tapped: tapped.map { open in { point in place(point, plot).map(open) } }))
        }
    }

    private func place(_ point: CGPoint, _ plot: CGRect) -> Int? {
        value(at: min(max(point.x - plot.minX, 0), plot.width - 1)).flatMap { ChartReadingMath.spot(at: $0, in: spots) }
    }

    private func x(_ at: Double) -> CGFloat? {
        switch axis {
        case .date: return proxy.position(forX: Date(timeIntervalSince1970: at))
        case .place: return proxy.position(forX: Int(at.rounded()))
        case .number: return proxy.position(forX: at)
        case .category: return proxy.position(forX: "\(Int(at.rounded()))")
        case .names(let names):
            let i = Int(at.rounded())
            return names.indices.contains(i) ? proxy.position(forX: names[i]) : nil
        }
    }

    private func value(at x: CGFloat) -> Double? {
        switch axis {
        case .date:
            let date: Date? = proxy.value(atX: x)
            return date?.timeIntervalSince1970
        case .place:
            let place: Int? = proxy.value(atX: x)
            return place.map(Double.init)
        case .number: return proxy.value(atX: x)
        case .category:
            let name: String? = proxy.value(atX: x)
            return name.flatMap(Double.init)
        case .names(let names):
            let name: String? = proxy.value(atX: x)
            return name.flatMap { names.firstIndex(of: $0) }.map(Double.init)
        }
    }
}

private struct ChartTap: ViewModifier {
    let tapped: ((CGPoint) -> Void)?

    func body(content: Content) -> some View {
        if let tapped { content.onTapGesture(coordinateSpace: .local) { tapped($0) } } else { content }
    }
}
#endif
