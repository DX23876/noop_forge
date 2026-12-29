import Combine
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign

// Analysis migration required: no. The one frame of every page about one value.
//
// The order is the same everywhere: the value with one plain sentence against the wearer's own usual (`MetricHeadline`),
// the span (`MetricSpanSwitch`), the chart that can be read and turned back (`MetricTimeBar`, `metricTurns`), what moved
// it, the numbers, and folded at the end what it means and how it is made (`MetricMeaning`).

/// The value of a page, big, and the sentence under it. While a finger is on the page's chart the same place holds the
/// reading, so no figure stands twice.
struct MetricHeadline: View {
    let value: String
    /// When it is from.
    let when: String
    /// Where it lies against the wearer's own usual range, or what is missing for that.
    let sentence: String?
    let reader: ChartReader
    let reading: (Int) -> ChartReading?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ChartReadingSwitch(reader, reading: reading) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { texts }
                    VStack(alignment: .leading, spacing: 0) { texts }
                }
            }
            if let sentence {
                Text(verbatim: sentence).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [value, when, sentence].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")))
    }

    @ViewBuilder private var texts: some View {
        Text(verbatim: value).font(StrandFont.rounded(48, weight: .semibold)).monospacedDigit()
            .foregroundStyle(StrandPalette.textPrimary).lineLimit(1).minimumScaleFactor(0.5)
        Text(verbatim: when).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
    }
}

/// The page's title, once, with an explaining picture's button beside it where the value has one.
struct MetricTitle<Info: View>: View {
    let title: String
    @ViewBuilder let info: () -> Info

    init(_ title: String, @ViewBuilder info: @escaping () -> Info = { EmptyView() }) {
        self.title = title
        self.info = info
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(verbatim: title).font(StrandFont.title1).foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            info()
        }
    }
}

/// Day, week, four weeks and year, at one place and under one name on every page. The longer spans lie behind the year.
struct MetricSpanSwitch: View {
    @Binding var span: MetricSpan
    /// Whether the value has a curve through the day.
    var hasDay = false
    var isEnabled: (MetricSpan) -> Bool = { _ in true }

    var body: some View {
        HStack(spacing: 4) {
            SegmentedPillControl(MetricSpan.main(hasDay: hasDay), selection: $span,
                                 adaptsToAvailableWidth: true, isEnabled: isEnabled) { ChartWords.span($0) }
            Menu {
                Picker("More spans", selection: $span) {
                    ForEach(MetricSpan.more, id: \.self) { one in
                        Text(verbatim: ChartWords.span(one)).tag(one).disabled(!isEnabled(one))
                    }
                }
            } label: {
                let lit = span.lit == nil
                HStack(spacing: 4) {
                    if lit { Text(verbatim: ChartWords.span(span)).font(StrandFont.captionNumber) }
                    Image(systemName: "chevron.down").font(StrandFont.caption.weight(.semibold))
                }
                .foregroundStyle(!lit ? StrandPalette.textSecondary
                                      : ThemeSelection.isTinted ? ThemeSelection.ink : StrandPalette.textPrimary)
                .padding(.horizontal, lit ? 12 : 8).frame(minHeight: 34)
                // A span from the menu is the chosen one, so the menu wears the mark the switch gives its own choice.
                .background {
                    if lit { Capsule(style: .continuous).fill(ThemeSelection.isTinted ? ThemeSelection.fill : StrandPalette.surfaceInset) }
                }
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton).fixedSize()
            .accessibilityLabel(Text("More spans"))
        }
    }
}

/// The shown stretch in words between two arrows: back to the time before and on again, and the chart large beside it.
struct MetricTimeBar<Large: View>: View {
    let window: ClosedRange<Date>?
    @Binding var back: Int
    let hasEarlier: Bool
    var calendar = Calendar.current
    @ViewBuilder let large: () -> Large

    var body: some View {
        HStack(spacing: 0) {
            if let window {
                arrow("chevron.left", "The time before", enabled: hasEarlier) { back += 1 }
                Text(verbatim: Self.words(window, calendar: calendar)).font(StrandFont.subhead).monospacedDigit()
                    .foregroundStyle(StrandPalette.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
                arrow("chevron.right", "The time after", enabled: back > 0) { back -= 1 }
            }
            Spacer(minLength: 0)
            large()
        }
        .padding(.horizontal, -12)
    }

    private func arrow(_ symbol: String, _ label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button { StrandHaptic.selection.play(); action() } label: {
            Image(systemName: symbol).font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(enabled ? StrandPalette.textPrimary : StrandPalette.textTertiary.opacity(0.5))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled).accessibilityLabel(Text(label))
    }

    /// "1 to 28 Dec" or "Dec 1 to Dec 28", in the reader's own order, with the year once it is not this one.
    static func words(_ window: ClosedRange<Date>, calendar: Calendar = .current) -> String {
        guard !calendar.isDate(window.lowerBound, inSameDayAs: window.upperBound) else { return ChartMoment.day(window.lowerBound, calendar: calendar) }
        let thisYear = calendar.isDate(window.lowerBound, equalTo: Date(), toGranularity: .year)
            && calendar.isDate(window.upperBound, equalTo: Date(), toGranularity: .year)
        var day = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale)
        day.timeZone = calendar.timeZone
        var number = Date.FormatStyle.dateTime.day().locale(AppLanguage.activeLocale)
        number.timeZone = calendar.timeZone
        let sameMonth = calendar.isDate(window.lowerBound, equalTo: window.upperBound, toGranularity: .month)
        let to = window.upperBound.formatted(thisYear ? day : day.year())
        // Only where the day stands first can the month be said once: "1 to 28 Dec", but "Dec 1 to Dec 28".
        let from = sameMonth && thisYear && to.hasPrefix(window.upperBound.formatted(number)) ? window.lowerBound.formatted(number)
            : window.lowerBound.formatted(thisYear ? day : day.year())
        return String(localized: "\(from) to \(to)")
    }
}

extension View {
    /// Turns a chart back and on by a quick sideways swipe over it. Holding reads instead, and a page that changes its tab
    /// or day by swiping leaves the chart's own ground to it.
    func metricTurns(_ back: Binding<Int>, hasEarlier: Bool) -> some View {
        #if os(iOS)
        simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { drag in
            guard !ChartReader.isHeld,
                  let next = MetricSpan.back(back.wrappedValue, dx: drag.translation.width, dy: drag.translation.height,
                                             hasEarlier: hasEarlier) else { return }
            StrandHaptic.selection.play()
            back.wrappedValue = next
        })
        .forgeKeepsSideSwipe()
        #else
        self
        #endif
    }
}

/// The end of every page about one value: what it means and how it is made, folded.
struct MetricMeaning<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(StrandMotion.interactive) { isOpen.toggle() } } label: {
                HStack {
                    Text("What it means and how it is made").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(StrandFont.subhead.weight(.semibold))
                        .foregroundStyle(StrandPalette.textSecondary).rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(Text(isOpen ? "Expanded" : "Folded"))
            if isOpen { content().padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }
}

/// The two sentences of `MetricMeaningText`.
struct MetricMeaningWords: View {
    let words: MetricMeaningText.Text

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: words.means)
            Text(verbatim: words.made)
        }
        .font(StrandFont.body).foregroundStyle(StrandPalette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// What stands where a value or a chart is not there yet: what is missing and what one can do about it.
struct MetricMissing: View {
    let missing: MissingValue

    var body: some View {
        let words = ChartWords.missing(missing)
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: words.text).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
            if let hint = words.hint {
                Text(verbatim: hint).font(StrandFont.body).foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// `MetricMissing` for a value of today, with the reason the store knows. Until it is read, and for a metric the core has
/// no answer for, `fallback` stands there.
struct MetricStateMissing: View {
    @EnvironmentObject private var repo: Repository
    let metric: MetricStates.Metric?
    var stress: DaytimeStress.Result?
    var fallback: MissingValue = .wearing
    @Environment(\.dashboardAppModel) private var appModel
    @State private var state: ValueState?
    /// Whether the strap is connected, nil until it is heard. Only a change reads the reason again.
    @State private var connected: Bool?

    private struct Asked: Equatable { let metric: MetricStates.Metric?; let connected: Bool? }

    private var connection: AnyPublisher<Bool, Never> {
        appModel.map { $0.live.$connected.removeDuplicates().eraseToAnyPublisher() } ?? Empty().eraseToAnyPublisher()
    }

    var body: some View {
        MetricMissing(missing: state.map { .state($0, metric) } ?? fallback)
            .onReceive(connection) { if connected != $0 { connected = $0 } }
            .task(id: Asked(metric: metric, connected: connected)) {
                guard let metric else { return }
                let read = await repo.missingState(metric, stress: stress, connected: connected ?? appModel?.live.connected)
                if !Task.isCancelled { state = read }
            }
    }
}

/// Where a value lies against the wearer's own usual range, in one sentence. The days it is judged by, and that a running
/// day is not judged, are the core's (`UsualRange`).
enum MetricUsual {
    /// `day` is the day `latest` is from, the newest reading's where it is nil; `key` is the value's catalogue name.
    static func sentence(latest: Double?, on day: String? = nil, readings: [(day: String, value: Double)], key: String,
                         band: ClosedRange<Double>? = nil, today: String = Repository.logicalDayKey(Date()),
                         format: (Double) -> String) -> String? {
        guard let latest, let place = UsualRange.place(latest: latest, on: day, readings: readings, key: key, today: today, band: band)
        else { return nil }
        switch place {
        case .judged(let verdict, let range): return ChartWords.usual(verdict, low: format(range.lowerBound), high: format(range.upperBound))
        case .running(let range?): return ChartWords.usualSoFar(low: format(range.lowerBound), high: format(range.upperBound))
        case .running(nil): return ChartWords.soFar
        case .missing(let missing): return ChartWords.usualMissing(missing)
        }
    }
}
