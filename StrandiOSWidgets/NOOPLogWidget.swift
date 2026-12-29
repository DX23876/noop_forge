import AppIntents
import StrandDesign
import SwiftUI
import WidgetKit

// The Log widget: up to four entries the wearer chooses, each logged with one tap without opening NOOP. It draws
// `QuickLogWidgetSnapshot`; the tap runs in the app (`LogEntryIntent`), which stores it and redraws the tile with its
// tick and time.

// MARK: - Configuration

struct LogWidgetEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Entry"
    static let defaultQuery = LogWidgetEntityQuery()
    var id: String
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct LogWidgetEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [LogWidgetEntity] { all().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [LogWidgetEntity] { all() }
    private func all() -> [LogWidgetEntity] {
        (QuickLogWidgetSnapshot.load()?.tiles ?? []).map { .init(id: $0.id, name: $0.name) }
    }
}

struct SelectLogEntriesIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose entries"
    static let description = IntentDescription("Pick up to four entries this widget logs with one tap. Medicines have a number here, in the order of your journal.")
    @Parameter(title: "First entry") var first: LogWidgetEntity?
    @Parameter(title: "Second entry") var second: LogWidgetEntity?
    @Parameter(title: "Third entry") var third: LogWidgetEntity?
    @Parameter(title: "Fourth entry") var fourth: LogWidgetEntity?
    init() {}

    /// The chosen entries once each. Nothing chosen starts with coffee, water and mood; a medication appears on the
    /// home screen only when the wearer picks it.
    var ids: [String] {
        var seen = Set<String>()
        let chosen = [first, second, third, fourth].compactMap { $0?.id }.filter { seen.insert($0).inserted }
        return chosen.isEmpty ? ["caffeine", "water", "mood"] : chosen
    }
}

// MARK: - Timeline

struct LogWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: QuickLogWidgetSnapshot?
    let ids: [String]
    /// In the morning the mood's row asks how the night was; answered or after noon, it is the mood again.
    var tiles: [QuickLogWidgetSnapshot.Tile] {
        ids.compactMap { id in
            guard let tile = snapshot?.tile(id, at: date) else { return nil }
            return tile.faces.isEmpty ? tile : snapshot?.question(at: date) ?? tile
        }
    }
    var asksAboutTheNight: Bool { snapshot?.question(at: date) != nil }
}

struct LogWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> LogWidgetEntry { LogWidgetEntry(date: Date(), snapshot: .sample, ids: ["caffeine", "water", "mood"]) }

    func snapshot(for configuration: SelectLogEntriesIntent, in context: Context) async -> LogWidgetEntry {
        LogWidgetEntry(date: Date(), snapshot: QuickLogWidgetSnapshot.load() ?? (context.isPreview ? .sample : nil), ids: configuration.ids)
    }

    func timeline(for configuration: SelectLogEntriesIntent, in context: Context) async -> Timeline<LogWidgetEntry> {
        let now = Date()
        let snapshot = QuickLogWidgetSnapshot.load()
        var entries = [LogWidgetEntry(date: now, snapshot: snapshot, ids: configuration.ids)]
        // The ticks go when the day turns, with the app closed too.
        if let turn = snapshot?.validUntil, turn > now {
            entries.append(LogWidgetEntry(date: turn, snapshot: snapshot, ids: configuration.ids))
        }
        if let noon = snapshot?.morningUntil, noon > now {
            entries.append(LogWidgetEntry(date: noon, snapshot: snapshot, ids: configuration.ids))
        }
        return Timeline(entries: entries.sorted { $0.date < $1.date }, policy: .never)
    }
}

private extension QuickLogWidgetSnapshot {
    /// The widget gallery's picture: names only, nothing logged. The water amount is the app's own, in the wearer's unit.
    static var sample: QuickLogWidgetSnapshot {
        func tile(_ id: String, _ name: String, _ detail: String?, _ symbol: String, faces: [Face] = []) -> Tile {
            Tile(id: id, name: name, detail: detail, symbol: symbol, amount: nil, unit: nil, faces: faces, loggedAt: nil,
                 logged: false, tally: nil, scale: nil, token: "")
        }
        return QuickLogWidgetSnapshot(tiles: [
            tile("caffeine", String(localized: "Coffee"), "80 mg", "cup.and.saucer.fill"),
            tile("water", String(localized: "Water"), load()?.tiles.first { $0.id == "water" }?.detail ?? "250 ml", "drop.fill"),
            tile("mood", String(localized: "Mood"), nil, "face.smiling",
                 faces: ["😞", "🙁", "😐", "🙂", "😄"].enumerated().map { Face(value: $0 + 1, emoji: $1, word: "") }),
        ], validUntil: .distantFuture)
    }
}

// MARK: - View

struct NOOPLogWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: QuickLogWidgetSnapshot.widgetKind, intent: SelectLogEntriesIntent.self,
                               provider: LogWidgetProvider()) { entry in
            LogWidgetView(entry: entry)
                .appGroupNotice().containerBackground(StrandPalette.surfaceBase, for: .widget).widgetThemeScheme()
        }
        .configurationDisplayName("Log")
        .description("Coffee, water, mood, a medication: log up to four entries with one tap.")
        .supportedFamilies([.systemMedium])
    }
}

struct LogWidgetView: View {
    let entry: LogWidgetEntry

    var body: some View {
        let tiles = entry.tiles
        let plain = tiles.filter(\.faces.isEmpty)
        let mood = tiles.first { !$0.faces.isEmpty }
        if tiles.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label("Log", systemImage: "plus.circle.fill").font(.caption.weight(.semibold))
                Text("Open Forge once to fill this widget.").font(.caption).foregroundStyle(StrandPalette.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(spacing: 8) {
                // Four without a mood stand two by two; beside a mood row there is room for one row of up to three.
                ForEach(rows(plain, one: mood != nil), id: \.first?.id) { row in
                    HStack(spacing: 8) { ForEach(row) { LogTileButton(tile: $0) } }
                }
                if let mood { LogMoodRow(tile: mood, question: entry.asksAboutTheNight ? mood.name : nil) }
            }
        }
    }

    private func rows(_ tiles: [QuickLogWidgetSnapshot.Tile], one: Bool) -> [[QuickLogWidgetSnapshot.Tile]] {
        guard !tiles.isEmpty else { return [] }
        if one || tiles.count < 4 { return [tiles] }
        return [Array(tiles.prefix(2)), Array(tiles.dropFirst(2))]
    }
}

/// One entry. Its second line is what a tap enters, then the tick and the time it was logged.
private struct LogTileButton: View {
    let tile: QuickLogWidgetSnapshot.Tile

    var body: some View {
        Button(intent: LogEntryIntent(entryId: tile.id, token: tile.token)) {
            VStack(alignment: .leading, spacing: 3) {
                Image(systemName: tile.symbol).font(.body.weight(.semibold))
                    .foregroundStyle(tile.id == "water" ? StrandPalette.metricCyan : StrandPalette.accent)
                Spacer(minLength: 0)
                Text(verbatim: tile.name).font(.caption.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                status.font(.caption2).foregroundStyle(StrandPalette.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: WidgetTheme.cardRadius, style: .continuous).fill(StrandPalette.surfaceRaised))
            .invalidatableContent()
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var status: some View {
        if tile.logged {
            HStack(spacing: 3) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(StrandPalette.statusPositive)
                    .accessibilityLabel(Text("Logged"))
                if let at = tile.loggedAt { Text(at, style: .time) }
                if let tally = tile.tally { Text(verbatim: tally) } else if tile.loggedAt == nil { Text("Logged") }
            }
        } else if let detail = tile.detail {
            Text(verbatim: detail)
        } else {
            Text("Tap to log")
        }
    }
}

/// The mood is five taps to choose from: one face, one entry for today; another face replaces it.
private struct LogMoodRow: View {
    let tile: QuickLogWidgetSnapshot.Tile
    /// Written above the faces when they do not stand for the mood.
    var question: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let question {
                Text(verbatim: question).font(.caption2.weight(.semibold)).foregroundStyle(StrandPalette.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 8).padding(.top, 6)
            }
            faces
        }
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: WidgetTheme.cardRadius, style: .continuous).fill(StrandPalette.surfaceRaised))
    }

    private var faces: some View {
        HStack(spacing: 4) {
            ForEach(tile.faces, id: \.value) { face in
                Button(intent: LogEntryIntent(entryId: tile.id, token: tile.token, scale: face.value)) {
                    Text(verbatim: face.emoji).font(.title2)
                        .frame(maxWidth: .infinity, minHeight: question == nil ? 40 : 34)
                        .background(Capsule().fill(tile.scale == face.value ? StrandPalette.accent.opacity(0.28) : Color.clear))
                        .opacity(tile.scale == nil || tile.scale == face.value ? 1 : 0.5)
                        .invalidatableContent()
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: [tile.name, face.word].joined(separator: ": ")))
                .accessibilityAddTraits(tile.scale == face.value ? .isSelected : [])
            }
        }
    }
}
