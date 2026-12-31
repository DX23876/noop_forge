import AppIntents
import StrandDesign
import SwiftUI
import WidgetKit

// The quick counter's widget: the day's repetitions and one tap that adds the next ones, without opening the app. Small
// shows one movement, medium up to three, the lock screen a ring with the count.

struct RepMoveEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Exercise"
    static let defaultQuery = RepMoveEntityQuery()
    var id: String
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct RepMoveEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [RepMoveEntity] { all().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [RepMoveEntity] { all() }
    private func all() -> [RepMoveEntity] { (RepCounterWidgetSnapshot.load()?.rows ?? []).map { .init(id: $0.id, name: $0.name) } }
}

struct SelectRepMoveIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Quick counter"
    static let description = IntentDescription("Pick the exercise this widget counts first. Without a choice it follows the app.")
    @Parameter(title: "Exercise") var move: RepMoveEntity?
    init() {}
}

struct RepCounterEntry: TimelineEntry {
    let date: Date
    let snapshot: RepCounterWidgetSnapshot?
    let first: String?

    /// The chosen movement first, then those in use.
    var rows: [RepCounterWidgetSnapshot.Row] {
        guard let all = snapshot?.rows(at: date), let lead = all.first(where: { $0.id == first }) ?? all.first else { return [] }
        return [lead] + all.filter { $0.id != lead.id && $0.used }
    }
}

struct RepCounterProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RepCounterEntry { RepCounterEntry(date: Date(), snapshot: .sample, first: nil) }

    func snapshot(for configuration: SelectRepMoveIntent, in context: Context) async -> RepCounterEntry {
        RepCounterEntry(date: Date(), snapshot: RepCounterWidgetSnapshot.load() ?? (context.isPreview ? .sample : nil), first: configuration.move?.id)
    }

    func timeline(for configuration: SelectRepMoveIntent, in context: Context) async -> Timeline<RepCounterEntry> {
        let now = Date(), snapshot = RepCounterWidgetSnapshot.load(), first = configuration.move?.id
        var entries = [RepCounterEntry(date: now, snapshot: snapshot, first: first)]
        // The count starts again when the day turns, with the app closed too.
        if let turn = snapshot?.validUntil, turn > now { entries.append(RepCounterEntry(date: turn, snapshot: snapshot, first: first)) }
        return Timeline(entries: entries, policy: .never)
    }
}

private extension RepCounterWidgetSnapshot {
    static var sample: RepCounterWidgetSnapshot {
        func row(_ id: String, _ name: String, _ symbol: String, _ total: Int, _ target: Int?, _ amount: Int) -> Row {
            Row(id: id, name: name, symbol: symbol, total: total, target: target, amount: amount, line: "\(total)", spoken: name, used: true, token: "")
        }
        return RepCounterWidgetSnapshot(rows: [
            row("pushUps", String(localized: "Push-ups"), "figure.core.training", 60, 100, 20),
            row("squats", String(localized: "Squats"), "figure.cross.training", 40, nil, 20),
            row("pullUps", String(localized: "Pull-ups"), "figure.climbing", 10, 20, 5),
        ], validUntil: .distantFuture)
    }
}

struct NOOPRepCounterWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: RepCounterWidgetSnapshot.widgetKind, intent: SelectRepMoveIntent.self, provider: RepCounterProvider()) { entry in
            RepCounterWidgetView(entry: entry)
                .appGroupNotice().containerBackground(StrandPalette.surfaceBase, for: .widget).widgetThemeScheme()
                .widgetURL(URL(string: "noop://counter"))
        }
        .configurationDisplayName("Quick counter")
        .description("20 push-ups in between, with one tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

private struct RepCounterWidgetView: View {
    let entry: RepCounterEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let rows = entry.rows
        if let first = rows.first {
            switch family {
            case .accessoryCircular: circle(first)
            case .systemSmall: small(first)
            default:
                VStack(spacing: 8) { ForEach(rows.prefix(3)) { line($0, alone: rows.count == 1) } }
            }
        } else {
            Text("Open Forge once to fill this widget.").font(.caption).foregroundStyle(StrandPalette.textSecondary)
        }
    }

    private func circle(_ r: RepCounterWidgetSnapshot.Row) -> some View {
        Button(intent: CountRepsIntent(move: r.id, token: r.token)) {
            Gauge(value: r.share) { Image(systemName: r.symbol) } currentValueLabel: { Text(verbatim: "\(r.total)") }
                .gaugeStyle(.accessoryCircular).invalidatableContent()
        }
        .buttonStyle(.plain).accessibilityLabel(Text(verbatim: r.spoken)).accessibilityValue(Text(verbatim: r.line))
    }

    private func small(_ r: RepCounterWidgetSnapshot.Row) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: r.name).font(.subheadline.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: "\(r.total)").font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(StrandPalette.textPrimary)
                    .contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6).invalidatableContent()
                if let target = r.target { Text(verbatim: "/ " + String(target)).font(.footnote.weight(.medium)).foregroundStyle(StrandPalette.textSecondary) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: r.line))
            if r.target != nil { bar(r).padding(.top, 2) }
            Spacer(minLength: 6)
            button(r, wide: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func line(_ r: RepCounterWidgetSnapshot.Row, alone: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: r.name).font(.footnote.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text(verbatim: r.target.map { "\(r.total) / \($0)" } ?? "\(r.total)").font(alone ? .title.weight(.semibold) : .footnote).monospacedDigit()
                        .foregroundStyle(alone ? StrandPalette.textPrimary : StrandPalette.textSecondary).invalidatableContent()
                }
                if r.target != nil { bar(r) }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: [r.name, r.line].joined(separator: ": ")))
            button(r, wide: false)
        }
        .frame(maxHeight: .infinity)
    }

    private func bar(_ r: RepCounterWidgetSnapshot.Row) -> some View {
        ProgressView(value: r.share).tint(r.met ? StrandPalette.statusPositive : StrandPalette.accent).accessibilityHidden(true)
    }

    private func button(_ r: RepCounterWidgetSnapshot.Row, wide: Bool) -> some View {
        Button(intent: CountRepsIntent(move: r.id, token: r.token)) {
            Text(verbatim: "+" + String(r.amount)).font(.headline).foregroundStyle(StrandPalette.accent)
                .frame(maxWidth: wide ? .infinity : 64).frame(minHeight: wide ? 40 : 36)
                .background(RoundedRectangle(cornerRadius: WidgetTheme.cardRadius, style: .continuous).fill(StrandPalette.surfaceRaised))
        }
        .buttonStyle(.plain).accessibilityLabel(Text(verbatim: r.spoken))
    }
}
