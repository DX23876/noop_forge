import Charts
import SwiftUI
import StrandDesign

// Analysis migration required: no.

/// Opens a chart over the whole screen: turned to landscape on the iPhone, as a large window on the iPad and the Mac.
/// The chart is the same view, only larger, so it reads the same way and shows the same second curve.
struct LargeChartButton<Chart: View>: View {
    let title: String
    /// What the chart spans when nothing is zoomed.
    let full: ClosedRange<Date>
    /// The shortest stretch worth looking at.
    var closest: TimeInterval = 7 * 86_400
    /// The chart at a height, showing the given stretch; nil shows all of it.
    @ViewBuilder let chart: (CGFloat, ClosedRange<Date>?) -> Chart
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textSecondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Show this chart large"))
        #if os(iOS)
        .fullScreenCover(isPresented: $isOpen) {
            // Closed by X, by a tapped notification or with the page that held the chart: the phone always stands up again.
            page.onAppear { ChartOrientation.open { isOpen = false } }
                .onDisappear { ChartOrientation.close {} }
        }
        #else
        .sheet(isPresented: $isOpen) { page.frame(minWidth: 860, idealWidth: 1_080, minHeight: 520, idealHeight: 640) }
        #endif
    }

    private var page: some View {
        LargeChartPage(title: title, full: full, closest: closest, close: {
            #if os(iOS)
            // The phone stands upright again before the page below comes back, so that page never lays itself out wide.
            ChartOrientation.close { isOpen = false }
            #else
            isOpen = false
            #endif
        }, chart: chart)
    }
}

private struct LargeChartPage<Chart: View>: View {
    let title: String
    let full: ClosedRange<Date>
    let closest: TimeInterval
    let close: () -> Void
    @ViewBuilder let chart: (CGFloat, ClosedRange<Date>?) -> Chart

    @State private var window: ClosedRange<Date>?
    /// The window a pinch or a drag started from.
    @State private var start: ClosedRange<Date>?

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                Text(verbatim: title).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                    .lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                button("minus.magnifyingglass", "Show more time", enabled: window != nil) { zoom(0.5) }
                button("plus.magnifyingglass", "Look closer", enabled: length > closest * 1.01) { zoom(2) }
                button("xmark", "Close", enabled: true, action: close)
                    .keyboardShortcut(.cancelAction)
            }
            GeometryReader { geo in
                chart(max(160, geo.size.height - 40), window)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    .contentShape(Rectangle())
                    .simultaneousGesture(MagnificationGesture()
                        .onChanged { scale in
                            let from = start ?? shown
                            start = from
                            window = LargeChartWindow.zoomed(from, by: Double(scale), in: full, closest: closest)
                        }
                        .onEnded { _ in start = nil })
                    .simultaneousGesture(DragGesture(minimumDistance: 12)
                        .onChanged { drag in
                            // Holding reads; an immediate drag moves the stretch looked at.
                            guard window != nil, !ChartReader.isHeld, geo.size.width > 0 else { return }
                            let from = start ?? shown
                            start = from
                            window = LargeChartWindow.moved(from, by: -Double(drag.translation.width / geo.size.width), in: full)
                        }
                        .onEnded { _ in start = nil })
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StrandPalette.surfaceBase.ignoresSafeArea())
    }

    private var shown: ClosedRange<Date> { window ?? full }
    private var length: TimeInterval { shown.upperBound.timeIntervalSince(shown.lowerBound) }

    private func zoom(_ by: Double) {
        window = LargeChartWindow.zoomed(shown, by: by, in: full, closest: closest)
    }

    private func button(_ symbol: String, _ label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(StrandFont.headline)
                .foregroundStyle(enabled ? StrandPalette.textPrimary : StrandPalette.textTertiary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled)
        .accessibilityLabel(Text(label))
    }
}

extension View {
    /// The time axis of a chart in the large view: the stretch looked at, however few readings lie in it.
    @ViewBuilder func chartLooked(at window: ClosedRange<Date>?) -> some View {
        if let window { chartXScale(domain: window) } else { self }
    }
}

/// Which stretch of a large chart is looked at.
enum LargeChartWindow {
    /// The stretch around the same middle, `by` times closer; nil once everything shows.
    static func zoomed(_ window: ClosedRange<Date>, by: Double, in full: ClosedRange<Date>, closest: TimeInterval) -> ClosedRange<Date>? {
        let all = full.upperBound.timeIntervalSince(full.lowerBound)
        let now = window.upperBound.timeIntervalSince(window.lowerBound)
        guard all > 0, now > 0, by > 0 else { return nil }
        let length = max(min(closest, all), now / by)
        guard length < all * 0.999 else { return nil }
        let middle = window.lowerBound.addingTimeInterval(now / 2)
        return placed(from: middle.addingTimeInterval(-length / 2), length: length, in: full)
    }

    /// The stretch moved by a share of its own length, never past either end.
    static func moved(_ window: ClosedRange<Date>, by share: Double, in full: ClosedRange<Date>) -> ClosedRange<Date> {
        let length = window.upperBound.timeIntervalSince(window.lowerBound)
        return placed(from: window.lowerBound.addingTimeInterval(length * share), length: length, in: full)
    }

    private static func placed(from: Date, length: TimeInterval, in full: ClosedRange<Date>) -> ClosedRange<Date> {
        let start = min(max(from, full.lowerBound), max(full.lowerBound, full.upperBound.addingTimeInterval(-length)))
        return start...start.addingTimeInterval(length)
    }
}

#if os(iOS)
import UIKit

/// The one place that lets the iPhone turn. The app stands upright by its Info.plist; the app delegate answers with this
/// mask, which allows landscape only while a large chart is open. An iPad turns as it always does.
@MainActor
enum ChartOrientation {
    private static var isOpen = false
    /// Takes the open large chart away without its X.
    private static var leave: (() -> Void)?

    static var mask: UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad { return .all }
        return isOpen ? .landscape : .portrait
    }

    static var hasOpenChart: Bool { leave != nil }

    /// Closes the large chart that is open, if one is, before the app goes somewhere else. True when there was one.
    static func leaveOpenChart() -> Bool {
        guard let leave else { return false }
        self.leave = nil
        leave()
        close {}
        return true
    }

    static func open(leave: @escaping () -> Void) {
        self.leave = leave
        guard UIDevice.current.userInterfaceIdiom == .phone else { return }
        isOpen = true
        turn()
    }

    static func close(then done: @escaping () -> Void) {
        leave = nil
        guard isOpen else { return done() }
        isOpen = false
        turn()
        // The turn is under way; the page below is laid out for the upright screen when it appears.
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 250_000_000)
            done()
        }
    }

    private static func turn() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            for window in scene.windows {
                var controller = window.rootViewController
                while let one = controller {
                    one.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = one.presentedViewController
                }
            }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
        }
    }
}
#endif
