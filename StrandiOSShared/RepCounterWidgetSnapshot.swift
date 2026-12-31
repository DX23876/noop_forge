import AppIntents
import Foundation

/// What the quick counter's widget draws, worded by the app from the core's board, so the extension never opens the
/// database. A row's `token` names what was on screen when it was tapped; the app files the tap under it and swaps it
/// afterwards, so a tap delivered twice counts once.
public struct RepCounterWidgetSnapshot: Codable, Equatable {
    public struct Row: Codable, Equatable, Identifiable {
        public var id: String
        public var name: String
        public var symbol: String
        public var total: Int
        public var target: Int?
        public var amount: Int
        /// "40 of 100", for reading aloud.
        public var line: String
        /// "Add 20: Push-ups".
        public var spoken: String
        /// Has a target or was used lately.
        public var used: Bool
        public var token: String

        public init(id: String, name: String, symbol: String, total: Int, target: Int?, amount: Int, line: String, spoken: String, used: Bool, token: String) {
            self.id = id; self.name = name; self.symbol = symbol; self.total = total; self.target = target; self.amount = amount
            self.line = line; self.spoken = spoken; self.used = used; self.token = token
        }

        public var share: Double { target.map { $0 > 0 ? min(1, Double(total) / Double($0)) : 0 } ?? 0 }
        public var met: Bool { target.map { total >= $0 } ?? false }
    }

    public var rows: [Row]
    /// The day turns here; the counts start again at zero.
    public var validUntil: Date

    public init(rows: [Row], validUntil: Date) { self.rows = rows; self.validUntil = validUntil }

    public static let storageKey = "noop.widget.repcounter"
    public static let widgetKind = "NOOPRepCounterWidget"

    public static func load() -> RepCounterWidgetSnapshot? {
        guard let data = UserDefaults(suiteName: WidgetSnapshot.suiteName)?.data(forKey: storageKey) else { return nil }
        return try? JSONDecoder().decode(RepCounterWidgetSnapshot.self, from: data)
    }

    /// Writes the snapshot; false when nothing changed.
    @discardableResult
    public func save() -> Bool {
        guard let defaults = UserDefaults(suiteName: WidgetSnapshot.suiteName), RepCounterWidgetSnapshot.load() != self,
              let data = try? JSONEncoder().encode(self) else { return false }
        defaults.set(data, forKey: RepCounterWidgetSnapshot.storageKey)
        return true
    }

    /// The rows as they read at `date`: after the day turned nothing is counted yet.
    public func rows(at date: Date) -> [Row] {
        guard date >= validUntil else { return rows }
        return rows.map { row in
            var r = row
            r.total = 0
            r.line = r.target.map { "0 / \($0)" } ?? "0"
            return r
        }
    }
}

/// The app installs the handler at launch, as for the Log widget (`QuickLogActions`).
@MainActor
enum RepCounterActions {
    static var tap: ((_ move: String, _ token: String) async -> Void)?
}

/// One tap on the counter's widget, run in the app's process without opening it.
struct CountRepsIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Quick counter"
    static let isDiscoverable = false

    @Parameter(title: "Exercise") var move: String
    @Parameter(title: "Tile") var token: String

    init() {}
    init(move: String, token: String) { self.move = move; self.token = token }

    @MainActor
    func perform() async throws -> some IntentResult {
        await RepCounterActions.tap?(move, token)
        return .result()
    }
}
