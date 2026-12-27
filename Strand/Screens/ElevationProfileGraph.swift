import SwiftUI
import StrandDesign

/// The elevation profile over distance, drawn for this data: the line takes the cardio colour on the level
/// and descents and warms to the Effort colour where the climb steepens (`ElevationGradeStyle`), over a soft
/// fill that fades into the card. Height and distance are labelled on their axes; holding the
/// profile reads out height, distance and grade at that point, above it.
struct ElevationProfileGraph: View {
    let system: UnitSystem
    var isAbsolute = true
    var height: CGFloat = 160
    var allowsScrub = true
    private let geometry: ElevationProfileGeometry

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0
    @StateObject private var reader = ChartReader()
    @State private var plotSize: CGSize = .zero

    init(samples: [(distanceM: Double, heightM: Double, grade: Double)], system: UnitSystem,
         isAbsolute: Bool = true, height: CGFloat = 160, allowsScrub: Bool = true) {
        self.system = system
        self.isAbsolute = isAbsolute
        self.height = height
        self.allowsScrub = allowsScrub
        geometry = ElevationProfileGeometry(samples: samples)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space1) {
            if allowsScrub { ChartReadout(reader, rest: nil, reading: reading) }
            HStack(alignment: .top, spacing: NoopMetrics.space2) {
                ElevationProfileYAxis(low: geometry.low, high: geometry.high, system: system)
                ZStack(alignment: .topLeading) {
                    ElevationProfileShape(points: geometry.points, closed: true)
                        .fill(LinearGradient(colors: [StrandPalette.cardioColor.opacity(0.35),
                                                      StrandPalette.cardioColor.opacity(0)],
                                             startPoint: .top, endPoint: .bottom))
                        .mask(alignment: .leading) {
                            Rectangle().frame(width: plotSize.width * drawn)
                        }
                    ElevationProfileShape(points: geometry.points, closed: false)
                        .trim(from: 0, to: drawn)
                        .stroke(LinearGradient(stops: geometry.gradeStops, startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .shadow(color: StrandPalette.cardioColor.opacity(0.35), radius: 4)
                    if allowsScrub {
                        ChartReadMark(reader, height: plotSize.height) { index in
                            guard geometry.points.indices.contains(index) else { return nil }
                            let point = geometry.points[index]
                            return (point.x * plotSize.width, point.y * plotSize.height,
                                    ElevationGradeStyle.color(forGrade: geometry.samples[index].grade))
                        }
                    }
                }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { plotSize = $0 }
                .modifier(ElevationReadable(on: allowsScrub, reader: reader, count: geometry.samples.count) {
                    geometry.nearestIndex(toShare: $0.x / max(1, plotSize.width))
                })
            }
            .frame(height: height)
            ElevationProfileXAxis(totalDistanceM: geometry.totalDistanceM, system: system)
                .padding(.leading, NoopMetrics.space10)
        }
        .onAppear(perform: drawIn)
        .chartSteps(reader, count: allowsScrub ? geometry.samples.count : 0, summary: "", reading: reading)
        .accessibilityLabel(Text(accessibilitySummary))
    }

    /// The line draws in once; with Reduce Motion it is simply there.
    private func drawIn() {
        guard drawn == 0 else { return }
        if reduceMotion {
            drawn = 1
        } else {
            withAnimation(.easeOut(duration: 0.9)) { drawn = 1 }
        }
    }

    private func reading(_ index: Int) -> ChartReading? {
        guard geometry.samples.indices.contains(index) else { return nil }
        let sample = geometry.samples[index]
        return ChartReading(value: UnitFormatter.elevationFromMeters(sample.heightM, system: system),
                            when: UnitFormatter.distanceFromMeters(sample.distanceM, system: system),
                            note: UnitFormatter.gradePercent(sample.grade))
    }

    private var accessibilitySummary: String {
        let heights = geometry.samples.map(\.heightM)
        let low = UnitFormatter.elevationFromMeters(heights.min() ?? 0, system: system)
        let high = UnitFormatter.elevationFromMeters(heights.max() ?? 0, system: system)
        let distance = UnitFormatter.distanceFromMeters(geometry.totalDistanceM, system: system)
        return isAbsolute
            ? String(localized: "Elevation profile over \(distance), from \(low) to \(high).")
            : String(localized: "Elevation profile over \(distance), relative to the start.")
    }
}

/// A preview of a profile takes no touches.
private struct ElevationReadable: ViewModifier {
    let on: Bool
    let reader: ChartReader
    let count: Int
    let place: (CGPoint) -> Int?

    func body(content: Content) -> some View {
        if on { content.chartReadable(reader, count: count, place: place) } else { content }
    }
}
