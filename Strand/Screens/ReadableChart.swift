import SwiftUI
import Charts
import StrandDesign

// Analysis migration required: no.

/// How a chart that is read by touch differs from the plain case.
struct ReadableChartStyle {
    /// What the x axis counts in.
    var axis: ChartReadingLayer.Axis = .date
    /// Moves a reading's moment to where its mark stands, for a mark in the middle of its day.
    var shift = 0.0
    /// The said value in the chart's own unit, where the axis counts in another one.
    var plotted: (Double) -> Double = { $0 }
    /// Where the mark stands, by its place on the axis, for a chart that says something else than it draws.
    var mark: ((Double) -> Double?)?
    /// What the figure above the chart reads instead of the said one, for a scale without everyday numbers.
    var figure: ((Double) -> String)?
    var color: Color = StrandPalette.textPrimary
    /// The stretches without a reading.
    var gaps: [ChartGapMark] = []
    /// Whether the newest reading stands above the chart while nobody touches it. Off where the page says it already.
    var showsRest = true
    /// What a short tap on a place does, by its place on the axis.
    var tapped: ((Double) -> Void)?
    /// What VoiceOver calls the same on the reading it stands at, or on the newest one.
    var tapName: String?
}

extension View {
    /// The one way a small chart of an app page is read: the figure above it, hold and move on it, its sentence and its
    /// readings for VoiceOver. A chart with several lines reads all of them at the touched moment.
    func readableChart(_ title: String, _ series: [SpokenSeries], as figure: ChartSpeech.Figure,
                       reference: ChartSpeech.Reference? = nil, style: ReadableChartStyle = ReadableChartStyle()) -> some View {
        modifier(ReadableChart(title: title, series: series, figure: figure, reference: reference, style: style))
    }

    func readableChart(_ title: String, _ series: SpokenSeries, as figure: ChartSpeech.Figure,
                       reference: ChartSpeech.Reference? = nil, style: ReadableChartStyle = ReadableChartStyle()) -> some View {
        readableChart(title, [series], as: figure, reference: reference, style: style)
    }
}

/// How a chart drawn by hand spreads its readings: equal slots, or points from edge to edge.
struct ReadableSlots {
    let count: Int
    /// The place read while nobody touches; nil where the page says it already.
    var rest: Int?
    var edges = false
    /// The space between two bars, so the line stands in the middle of each.
    var gap: CGFloat = 0
    /// The plot's height where names stand under it.
    var height: CGFloat?
    var color: Color = StrandPalette.textPrimary
    /// Where a value lies, as a share of the height from the top; nil for a mark without a dot.
    var share: (Int) -> Double? = { _ in nil }
    /// What VoiceOver says before its value by value steps; nil where the drawn marks speak for themselves.
    var spoken: String?
}

extension View {
    /// `readableChart` for bars and lines drawn by hand: the figure above them, the line at the touched one.
    func readableSlots(_ slots: ReadableSlots, reading: @escaping (Int) -> ChartReading?) -> some View {
        modifier(ReadableSlotsChart(slots: slots, reading: reading))
    }
}

private struct ReadableSlotsChart: ViewModifier {
    let slots: ReadableSlots
    let reading: (Int) -> ChartReading?
    @StateObject private var reader = ChartReader()

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ChartReadout(reader, rest: slots.rest, reading: reading)
            let drawn = content.overlay {
                GeometryReader { geo in
                    let width = geo.size.width, height = slots.height ?? geo.size.height
                    ChartReadMark(reader, height: height) { index in
                        guard (0..<slots.count).contains(index) else { return nil }
                        let x = slots.edges ? width * CGFloat(index) / CGFloat(max(slots.count - 1, 1))
                            : (width + slots.gap) * (CGFloat(index) + 0.5) / CGFloat(slots.count) - slots.gap / 2
                        return (x, slots.share(index).map { height * CGFloat($0) }, slots.color)
                    }
                    .frame(width: width, height: geo.size.height, alignment: .topLeading)
                    .chartReadable(reader, count: slots.count) { point in
                        slots.edges ? ChartReadingMath.edgePoint(at: point.x, width: width, count: slots.count)
                            : ChartReadingMath.slot(at: point.x + slots.gap / 2, width: width + slots.gap, count: slots.count)
                    }
                }
            }
            if let spoken = slots.spoken {
                drawn.chartSteps(reader, count: slots.count, summary: spoken, reading: reading)
            } else {
                drawn
            }
        }
    }
}

private struct ReadableChart: ViewModifier {
    let title: String
    let series: [SpokenSeries]
    let figure: ChartSpeech.Figure
    let reference: ChartSpeech.Reference?
    let style: ReadableChartStyle
    @StateObject private var reader = ChartReader()

    func body(content: Content) -> some View {
        let places = ReadablePlaces(series: series, figure: style.figure ?? figure.text, style: style)
        let spots = places.spots(style)
        let reading = { (index: Int) -> ChartReading? in spots.indices.contains(index) ? places.reading(spots[index]) : nil }
        let steps = ChartStepSource(reader: reader, count: spots.count, reading: reading)
        VStack(alignment: .leading, spacing: 4) {
            if !spots.isEmpty {
                ChartReadout(reader, rest: style.showsRest ? spots.lastIndex { $0.point != nil } : nil, reading: reading)
            }
            let drawn = content.chartOverlay { proxy in
                ChartReadingLayer(proxy, reader: reader, spots: spots, axis: style.axis,
                                  tapped: style.tapped.map { open in { index in if spots.indices.contains(index) { open(spots[index].at - style.shift) } } }) { _ in style.color }
            }
            if series.count == 1 {
                drawn.spokenChart(title, series[0], as: figure, reference: reference, steps: steps)
                    .accessibilityActions { openAction(spots) }
            } else {
                drawn.spokenChart(title, series, as: figure, steps: steps)
                    .accessibilityActions { openAction(spots) }
            }
        }
    }

    @ViewBuilder private func openAction(_ spots: [ChartSpot]) -> some View {
        if let name = style.tapName, let open = style.tapped {
            Button(name) {
                if let at = reader.place ?? spots.lastIndex(where: { $0.point != nil }), spots.indices.contains(at) {
                    open(spots[at].at - style.shift)
                }
            }
        }
    }
}

/// The moments of all lines of a chart in one row, each with what every line shows there.
private struct ReadablePlaces {
    private let at: [Double]
    private let said: [(name: String, value: Double)]
    private let first: [SpokenSeries.Reading]
    private let notes: [String?]

    init(series: [SpokenSeries], figure: @escaping (Double) -> String, style: ReadableChartStyle) {
        var byMoment: [Double: [(name: String, reading: SpokenSeries.Reading)]] = [:]
        for one in series {
            for reading in one.readings where reading.value.isFinite { byMoment[reading.x, default: []].append((one.name, reading)) }
        }
        let moments = byMoment.keys.sorted()
        at = moments
        said = moments.map { let one = byMoment[$0]![0]; return (one.name, one.reading.value) }
        first = moments.map { byMoment[$0]![0].reading }
        notes = moments.map { moment in
            let lines = byMoment[moment]!
            let rest = lines.dropFirst().map { "\($0.name) \(figure($0.reading.value))" }
            let all = [lines[0].name].filter { !$0.isEmpty } + rest
            return all.isEmpty ? nil : all.joined(separator: " · ")
        }
        self.figure = figure
        if case .date = style.axis { isDated = true } else { isDated = false }
        // The said value of an estimate comes from the two said readings beside it, so its scale is undone here.
        let one = style.plotted(1), zero = style.plotted(0)
        estimate = { value in one == zero ? "" : figure((value - zero) / (one - zero)) }
    }

    private let figure: (Double) -> String
    /// Whether the axis counts in moments, so an empty stretch can be dated.
    private let isDated: Bool
    /// An estimated place lies on the chart's own scale; it is said as the readings around it are.
    private let estimate: (Double) -> String

    func spots(_ style: ReadableChartStyle) -> [ChartSpot] {
        ChartReadingMath.spots(zip(at, said).map { (at: $0 + style.shift, value: style.mark?($0) ?? style.plotted($1.value)) }, gaps: style.gaps)
    }

    func reading(_ spot: ChartSpot) -> ChartReading {
        guard let point = spot.point, first.indices.contains(point) else {
            return ChartReading(value: spot.value.map(estimate) ?? "", when: isDated ? ChartMoment.day(spot.at) : "", note: spot.note)
        }
        return ChartReading(value: figure(said[point].value), when: first[point].when(), note: notes[point])
    }
}
