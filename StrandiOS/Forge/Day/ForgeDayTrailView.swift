#if os(iOS)
import StrandAnalytics
import StrandCore
import StrandDesign
import SwiftUI

/// The day along its line: the time on the left, the pulse in the middle, what happened beside it. An empty stretch is a
/// place to log something at that time; what is planned is an outline.
struct ForgeDayTrailView: View {
    let read: ForgeDayTrailModel.Read
    let hidden: Set<String>
    let onEntry: (DayPage.Entry) -> Void
    let onFree: (Date) -> Void
    /// A stretch to come was tapped at this time.
    let onPlan: (Date) -> Void
    /// The circle of a plan.
    let onTick: (DayPage.Entry) -> Void

    @ScaledMetric(relativeTo: .caption) private var timeWidth: CGFloat = 46
    private static let lineWidth: CGFloat = 52

    private struct RowBounds: PreferenceKey {
        static let defaultValue: [String: Anchor<CGRect>] = [:]
        static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { a, _ in a } }
    }

    var body: some View {
        let entries = read.entries.filter { !hidden.contains($0.id) }
        let byId = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let rows = DayTrail.rows(items: DayPage.items(entries), from: read.from, to: read.to, now: read.now)
        // One place says that an empty stretch can be used: the latest behind now and the first ahead. All of them take a tap.
        let hints = Set([rows.last { $0.kind == .free && !$0.ahead }?.id, rows.first { $0.kind == .free && $0.ahead }?.id].compactMap { $0 })
        let starts = rows.compactMap { row in row.itemId.flatMap { byId[$0] }.map { (row.id, $0.start / 60) } }
        let repeated = Set(zip(starts, starts.dropFirst()).filter { $0.0.1 == $0.1.1 }.map(\.1.0))
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                line(row, entry: row.itemId.flatMap { byId[$0] }, hint: hints.contains(row.id), showsTime: !repeated.contains(row.id))
                    .anchorPreference(key: RowBounds.self, value: .bounds) { [row.id: $0] }
            }
        }
        .backgroundPreferenceValue(RowBounds.self) { bounds in
            GeometryReader { space in
                let segments = rows.compactMap { row in
                    bounds[row.id].map { space[$0] }.map { ForgeDayTrailLine.Segment(from: row.from, to: row.to, top: $0.minY, bottom: $0.maxY) }
                }
                ForgeDayTrailLine(points: read.points, segments: segments)
                    .frame(width: Self.lineWidth + 24, height: space.size.height)
                    .offset(x: timeWidth - 12)
            }
        }
    }

    @ViewBuilder private func line(_ row: DayTrail.Row, entry: DayPage.Entry?, hint: Bool, showsTime: Bool) -> some View {
        switch row.kind {
        case .now: nowRow
        case .free: freeRow(row, hint: hint)
        case .item: if let entry { itemRow(row, entry, showsTime: showsTime) }
        }
    }

    private func time(_ ts: Int) -> Text {
        Text(Date(timeIntervalSince1970: TimeInterval(ts)), format: .dateTime.hour().minute().locale(AppLanguage.activeLocale))
    }

    // MARK: What happened

    private func itemRow(_ row: DayTrail.Row, _ entry: DayPage.Entry, showsTime: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                // Two things at one time say it once.
                time(entry.start).opacity(showsTime ? 1 : 0)
                // Something long says when it ended where its card ends.
                if let end = lasting(row, entry) {
                    Spacer(minLength: 8)
                    time(end)
                }
            }
            .font(ForgeFont.caption.monospacedDigit()).foregroundStyle(ForgeColor.secondaryOnPicture)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: timeWidth, alignment: .leading)
            .padding(.vertical, row.quiet ? 10 : 13)
            .legibleOnPhoto()
            Color.clear.frame(width: Self.lineWidth, height: 1)
            Button { onEntry(entry) } label: { ForgeDayEntryCard(entry: entry, quiet: row.quiet, height: lasting(row, entry) == nil ? nil : row.minHeight - 8) }
                .buttonStyle(.plain)
                .overlay(alignment: .topLeading) {
                    // Its own button over the card: the circle ticks off, the rest of the card opens the plan.
                    if entry.done != nil {
                        Button { onTick(entry) } label: { Color.clear.frame(width: 46, height: 46).contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                }
        }
        .padding(.vertical, row.quiet ? 2 : 4)
        .frame(minHeight: row.minHeight, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken(entry)))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onEntry(entry) }
        .accessibilityActions {
            if let done = entry.done { Button(done ? "Mark as open" : "Mark as done") { onTick(entry) } }
        }
    }

    private func spoken(_ entry: DayPage.Entry) -> String {
        [middleText(entry.start), entry.title, entry.value, entry.detail,
         entry.done.map { $0 ? String(localized: "Ticked off") : String(localized: "Planned") }].compactMap { $0 }.joined(separator: ", ")
    }

    /// The end of an entry whose card is as tall as it lasted: long enough to show, and nothing else began meanwhile.
    private func lasting(_ row: DayTrail.Row, _ entry: DayPage.Entry) -> Int? {
        guard let end = entry.end, !entry.ahead, row.to >= end, row.minHeight >= 84 else { return nil }
        return end
    }

    private var nowRow: some View {
        HStack(spacing: 0) {
            time(read.now)
                .font(ForgeFont.text(.caption, .bold).monospacedDigit()).foregroundStyle(ForgeColor.text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: timeWidth, alignment: .leading)
            ForgeDayNowPoint(level: read.points.last { $0.level != nil }?.level ?? 0).frame(width: Self.lineWidth)
            Text("Now").font(ForgeFont.text(.footnote, .bold)).foregroundStyle(ForgeColor.text)
            Spacer(minLength: 0)
        }
        .legibleOnPhoto()
        .frame(minHeight: 36)
        .accessibilityElement(children: .combine)
    }

    // MARK: What is empty

    private func freeRow(_ row: DayTrail.Row, hint: Bool) -> some View {
        let middle = DayTrail.moment(in: row, at: 0.5)
        return HStack(spacing: 0) {
            Color.clear.frame(width: timeWidth + Self.lineWidth, height: 1)
            if hint {
                Label { row.ahead ? Text("Plan something") : Text("Add entry") } icon: { Image(systemName: "plus") }
                    .font(ForgeFont.text(.footnote, .medium)).foregroundStyle(ForgeColor.secondaryOnPicture)
                    .legibleOnPhoto()
            }
            Spacer(minLength: 0)
        }
        .frame(height: row.minHeight)
        .contentShape(Rectangle())
        .overlay {
            GeometryReader { space in
                Color.clear.contentShape(Rectangle()).onTapGesture { place in
                    tap(row, at: DayTrail.moment(in: row, at: place.y / max(1, space.size.height)))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.ahead ? Text("Plan something") : Text("Log something at \(middleText(middle))"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tap(row, at: middle) }
    }

    private func middleText(_ ts: Int) -> String {
        Date(timeIntervalSince1970: TimeInterval(ts)).formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))
    }

    private func tap(_ row: DayTrail.Row, at ts: Int) {
        if row.ahead { onPlan(Date(timeIntervalSince1970: TimeInterval(ts))) } else { onFree(Date(timeIntervalSince1970: TimeInterval(min(ts, read.now)))) }
    }
}

/// One entry beside the line. Planned is an outline, happened a card.
struct ForgeDayEntryCard: View {
    let entry: DayPage.Entry
    /// A small thing: one line without a surface.
    var quiet = false
    /// As tall as it lasted; nil is as tall as its words.
    var height: CGFloat?
    /// Beside a name in large type a value leaves no room for a whole word: it stands under it.
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let card = HStack(alignment: .firstTextBaseline, spacing: 10) {
            symbol.frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: entry.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                if typeSize.isAccessibilitySize { value }
                if let detail = entry.detail, !detail.isEmpty {
                    Text(verbatim: detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondaryOnPicture).lineLimit(2)
                }
            }
            Spacer(minLength: 4)
            if !typeSize.isAccessibilitySize { value.layoutPriority(1) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: height.map { max(0, $0 - 24) }, alignment: .topLeading)
        if quiet {
            card.padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 40).contentShape(Rectangle()).legibleOnPhoto()
        } else if entry.ahead {
            card.padding(12)
                .overlay(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous)
                    .strokeBorder(ForgeColor.tertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                .contentShape(Rectangle())
        } else {
            card.forgeCard(radius: ForgeRadius.inner, padding: 12)
        }
    }

    @ViewBuilder private var value: some View {
        if let value = entry.value {
            Text(verbatim: value).font(ForgeFont.figure(16)).foregroundStyle(ForgeColor.text)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder private var symbol: some View {
        if let sport = entry.sport {
            WorkoutTypeIcon(workoutType: sport, size: 15, weight: .semibold, color: AppleInspiredColors.role(forSport: sport).color)
        } else {
            Image(systemName: entry.done == false ? "circle" : Self.symbol(entry.kind)).font(.system(.subheadline, weight: .semibold)).foregroundStyle(tint)
                .accessibilityHidden(true)
        }
    }

    static func symbol(_ kind: DayPage.Kind) -> String {
        switch kind {
        case .night, .bedtime: return "moon.fill"
        case .nap: return "zzz"
        case .workout, .planned: return "figure.run"
        case .meal: return "fork.knife"
        case .drinks: return "drop.fill"
        case .caffeine: return "cup.and.saucer.fill"
        case .weight: return "scalemass.fill"
        case .ecg: return "waveform.path.ecg"
        case .fast: return "timer"
        case .moment: return "bookmark.fill"
        case .plan: return "checkmark.circle.fill"
        }
    }

    private var tint: Color {
        switch entry.kind {
        case .night, .nap, .bedtime: return ForgeColor.rest
        case .workout, .planned: return ForgeColor.effort
        case .meal, .fast: return ForgeColor.food
        case .drinks: return StrandPalette.metricCyan
        case .caffeine, .weight, .ecg, .moment, .plan: return ForgeColor.accent
        }
    }
}
#endif
