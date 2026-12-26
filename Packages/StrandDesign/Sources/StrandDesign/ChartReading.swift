#if !os(watchOS)
import SwiftUI

/// What is said about the place a finger rests on: the value with its unit, when it was, and what else there is to know
/// ("estimated", "Strap not worn"). `value` is empty over a stretch without one, and `note` then says why.
public struct ChartReading: Equatable, Sendable {
    public var value: String
    public var when: String
    public var note: String?

    public init(value: String, when: String, note: String? = nil) {
        self.value = value
        self.when = when
        self.note = note
    }

    var spoken: String { [value, when, note].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ") }
}

/// Which place of a chart is being read, and nothing else: only the line, the dot and the figure above the chart watch
/// it, so a finger moving over a year of readings redraws those three and not the chart or its page.
@MainActor
public final class ChartReader: ObservableObject {
    @Published public private(set) var index: Int?
    /// A finger is on some chart right now, or left one a moment ago. A page that turns by swiping asks before it
    /// turns: the end of a reading is not a swipe.
    private static var active = 0
    private static var ended = Date.distantPast
    public static var isHeld: Bool { active > 0 || Date().timeIntervalSince(ended) < 0.35 }
    private var holding = false

    public init() {}

    /// The finger or the pointer is over `index` of `count` places. Only a finger is felt.
    public func read(_ index: Int?, count: Int, felt: Bool) {
        guard let index, count > 0 else { return }
        if felt, !holding {
            holding = true
            Self.active += 1
        }
        guard index != self.index || (felt && !hasFelt) else { return }
        forgetStep()
        if felt { ChartReadingMath.felt(from: hasFelt ? self.index : nil, to: index, count: count)?.play() }
        hasFelt = felt
        set(index)
    }

    /// Let go: every reader falls back to the newest reading.
    public func end() {
        if holding {
            holding = false
            Self.active -= 1
            Self.ended = Date()
        }
        hasFelt = false
        forgetStep()
        set(nil)
    }

    /// One reading on or back, for VoiceOver. Nothing says when somebody is done stepping, so a while after the last step
    /// the figure of the page falls back to the newest reading; the next step goes on from where the last one stood.
    public func step(_ by: Int, count: Int) {
        let new = ChartReadingMath.stepped(from: index ?? stepped, by: by, count: count)
        stepped = new
        set(new)
        fallBack?.cancel()
        fallBack = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.stepRest * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.set(nil)
        }
    }

    /// The place read now, or the one last stepped to.
    public var place: Int? { index ?? stepped }

    static let stepRest = 8.0
    private var stepped: Int?
    private var fallBack: Task<Void, Never>?

    private func forgetStep() {
        fallBack?.cancel()
        fallBack = nil
        stepped = nil
    }

    private var hasFelt = false

    private func set(_ new: Int?) {
        guard index != new else { return }
        // Never animated: a figure that fades behind the finger reads as lag, and an animated change re-runs a chart's
        // draw-in.
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { index = new }
    }

    deinit { if holding { Task { @MainActor in ChartReader.active -= 1 } } }
}

/// The figure of a chart, at one fixed place above it: the newest reading, and the touched one while a finger is on the
/// chart. The value large, when it was beside it, never under the finger.
public struct ChartReadout: View {
    @ObservedObject private var reader: ChartReader
    /// What stands there while nobody touches; nil leaves the place empty.
    private let rest: Int?
    private let reading: (Int) -> ChartReading?

    public init(_ reader: ChartReader, rest: Int?, reading: @escaping (Int) -> ChartReading?) {
        self.reader = reader
        self.rest = rest
        self.reading = reading
    }

    public var body: some View {
        let shown = (reader.index ?? rest).flatMap(reading)
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { texts(shown) }
            VStack(alignment: .leading, spacing: 0) { texts(shown) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The chart itself says its readings one by one (`chartReadable`).
        .accessibilityHidden(true)
    }

    @ViewBuilder private func texts(_ shown: ChartReading?) -> some View {
        // A stretch without a value says why in the value's own place, so nothing jumps.
        let empty = shown?.value.isEmpty ?? true
        Text(verbatim: empty ? shown?.note ?? " " : shown?.value ?? " ")
            .font(StrandFont.rounded(22, weight: .semibold)).monospacedDigit()
            .foregroundStyle(empty ? StrandPalette.textSecondary : StrandPalette.textPrimary)
            .lineLimit(1).minimumScaleFactor(0.6)
        Text(verbatim: [shown?.when, empty ? nil : shown?.note].compactMap { $0 }.joined(separator: " · "))
            .font(StrandFont.subhead).monospacedDigit()
            .foregroundStyle(StrandPalette.textSecondary)
            .lineLimit(1).minimumScaleFactor(0.8)
    }
}

/// The line at the touched place and the dot on its value. `at` maps a place to the chart's own coordinates; a place
/// without a value has no dot.
public struct ChartReadMark: View {
    @ObservedObject private var reader: ChartReader
    private let height: CGFloat
    private let at: (Int) -> (x: CGFloat, y: CGFloat?, color: Color)?

    public init(_ reader: ChartReader, height: CGFloat, at: @escaping (Int) -> (x: CGFloat, y: CGFloat?, color: Color)?) {
        self.reader = reader
        self.height = height
        self.at = at
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            if let mark = reader.index.flatMap(at) {
                Rectangle().fill(StrandPalette.textSecondary)
                    .frame(width: 1, height: height)
                    .position(x: mark.x, y: height / 2)
                if let y = mark.y { HighlightDot(color: mark.color).position(x: mark.x, y: y) }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Touch

public extension View {
    /// Makes a chart readable by touch: hold, then move, on the iPhone and iPad; the pointer on the Mac. The hold is what
    /// tells reading from everything else a finger does here: an immediate move up or down scrolls the page, an immediate
    /// move sideways turns the day, the tab or the time before. `place` maps a point in the chart to one of `count` places.
    func chartReadable(_ reader: ChartReader, count: Int, place: @escaping (CGPoint) -> Int?) -> some View {
        modifier(ChartReadable(reader: reader, count: count, place: place))
    }

    /// The chart as one element for VoiceOver whose readings are stepped through by swiping up and down. Beside
    /// `audioGraph`, which plays them.
    func chartSteps(_ reader: ChartReader, count: Int, summary: String, reading: @escaping (Int) -> ChartReading?) -> some View {
        modifier(ChartSteps(reader: reader, count: count, summary: summary, reading: reading))
    }
}

private struct ChartReadable: ViewModifier {
    let reader: ChartReader
    let count: Int
    let place: (CGPoint) -> Int?

    func body(content: Content) -> some View {
        #if os(iOS)
        // On iOS 18 a system recognizer, which stops the page's scrolling the moment the hold takes and lets a tap
        // through to a card the chart lies on. Before it, the SwiftUI pair the app has read its charts with so far.
        if #available(iOS 18.0, *) {
            content.contentShape(Rectangle())
                .gesture(ChartHold(moved: { move($0) }, ended: { reader.end() }))
                .onDisappear { reader.end() }
        } else {
            content.contentShape(Rectangle())
                .gesture(LongPressGesture(minimumDuration: ChartReadable.hold, maximumDistance: 8)
                    .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
                    .onChanged { value in
                        if case .second(true, let drag?) = value { move(drag.location) }
                    }
                    .onEnded { _ in reader.end() })
                .onDisappear { reader.end() }
        }
        #else
        content.contentShape(Rectangle())
            .onContinuousHover(coordinateSpace: .local) { phase in
                switch phase {
                case .active(let point): reader.read(place(point), count: count, felt: false)
                case .ended: reader.end()
                }
            }
        #endif
    }

    static let hold = 0.2

    private func move(_ point: CGPoint) { reader.read(place(point), count: count, felt: true) }
}

private struct ChartSteps: ViewModifier {
    @ObservedObject var reader: ChartReader
    let count: Int
    let summary: String
    let reading: (Int) -> ChartReading?

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityValue(Text(verbatim: reader.index.flatMap(reading)?.spoken ?? summary))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: reader.step(1, count: count)
                case .decrement: reader.step(-1, count: count)
                @unknown default: break
                }
            }
    }
}

#if os(iOS)
@available(iOS 18.0, *)
private struct ChartHold: UIGestureRecognizerRepresentable {
    let moved: (CGPoint) -> Void
    let ended: () -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = ChartReadable.hold
        press.allowableMovement = 8
        return press
    }

    func handleUIGestureRecognizerAction(_ press: UILongPressGestureRecognizer, context: Context) {
        switch press.state {
        case .began, .changed: moved(context.converter.localLocation)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}
#endif
#endif
