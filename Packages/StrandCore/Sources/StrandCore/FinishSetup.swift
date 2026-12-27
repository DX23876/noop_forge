import Foundation

/// What the short setup leaves for later (usability round, 2026-12-26): at most five points, each done on its own page
/// or put aside. Only someone who finished the setup since then has the list; an app that was set up before never sees
/// it. Which point is done is told by each phone, since only it knows whether a backup folder or an alarm is set.
///
/// Analysis migration required: no. Presentation only.
public enum FinishSetup {
    public enum Item: String, CaseIterable, Sendable {
        case backup, importData, alarm, appearance, coachMemory
    }

    public enum Status: String, Sendable { case open, done, declined }

    public struct Row: Equatable, Sendable {
        public let item: Item
        public let status: Status
    }

    public static let startedKey = "setup.finish.started"
    public static let doneKey = "setup.finish.done"
    public static let declinedKey = "setup.finish.declined"

    /// A setup ended. Never for an app that was set up before: its caller is the setup itself.
    public static func start(_ defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: startedKey)
    }

    public static func isStarted(_ defaults: UserDefaults = .standard) -> Bool { defaults.bool(forKey: startedKey) }

    /// What there is to finish. The memory model belongs to the coach, so it is a point only while the coach is on.
    public static func offered(coachOn: Bool) -> Set<Item> {
        Set(Item.allCases.filter { $0 != .coachMemory || coachOn })
    }

    /// The points this phone offers, in their order. `done` is what is set up now; it is remembered, so a point that was
    /// done once does not come back because a setting changed later.
    public static func rows(offered: Set<Item>, done: Set<Item>, _ defaults: UserDefaults = .standard) -> [Row] {
        guard isStarted(defaults) else { return [] }
        let known = stored(doneKey, defaults)
        if !done.isSubset(of: known) { store(known.union(done), doneKey, defaults) }
        let finished = known.union(done), declined = stored(declinedKey, defaults)
        return Item.allCases.filter(offered.contains).map {
            Row(item: $0, status: finished.contains($0) ? .done : declined.contains($0) ? .declined : .open)
        }
    }

    /// "2 of 5 done": a point put aside counts in neither number. Nil once nothing is open, and the line is gone.
    public static func progress(_ rows: [Row]) -> (done: Int, of: Int)? {
        guard rows.contains(where: { $0.status == .open }) else { return nil }
        return (rows.filter { $0.status == .done }.count, rows.filter { $0.status != .declined }.count)
    }

    /// Told by the place where the thing is done. It also counts while the setup is still running.
    public static func markDone(_ item: Item, _ defaults: UserDefaults = .standard) {
        store(stored(doneKey, defaults).union([item]), doneKey, defaults)
    }

    public static func decline(_ item: Item, _ defaults: UserDefaults = .standard) {
        store(stored(declinedKey, defaults).union([item]), declinedKey, defaults)
    }

    public static func undoDecline(_ item: Item, _ defaults: UserDefaults = .standard) {
        store(stored(declinedKey, defaults).subtracting([item]), declinedKey, defaults)
    }

    /// The one point that is only put aside after its consequence was read: without a backup a lost phone loses everything.
    public static func asksBeforeDeclining(_ item: Item) -> Bool { item == .backup }

    private static func stored(_ key: String, _ defaults: UserDefaults) -> Set<Item> {
        Set((defaults.string(forKey: key) ?? "").split(separator: ",").compactMap { Item(rawValue: String($0)) })
    }

    private static func store(_ items: Set<Item>, _ key: String, _ defaults: UserDefaults) {
        defaults.set(items.map(\.rawValue).sorted().joined(separator: ","), forKey: key)
    }
}

/// Where the things that moved in this release are now, said once to people who used the app before (usability round,
/// 2026-12-26). Each note is shown on the first visit to the page its thing left, one at a time, and never again.
public enum MovedNotes {
    public enum Place: String, Sendable { case today, health, settings }

    public enum Note: String, CaseIterable, Sendable {
        case settings, history, data, strap

        public var place: Place {
            switch self {
            case .settings: return .today
            case .history: return .health
            case .data, .strap: return .settings
            }
        }
    }

    public static let audienceKey = "moved.2026-12.usedBefore"
    public static let seenKey = "moved.2026-12.seen"

    /// Asked at every start and at the end of the setup; only the first answer counts. An app that was not set up yet
    /// when this version first started has nothing to unlearn.
    public static func begin(usedBefore: Bool, _ defaults: UserDefaults = .standard) {
        guard defaults.object(forKey: audienceKey) == nil else { return }
        defaults.set(usedBefore, forKey: audienceKey)
    }

    /// The note waiting for this place, without counting it as seen: Today's card says itself when it was read.
    public static func waiting(_ place: Place, _ defaults: UserDefaults = .standard) -> Note? {
        guard defaults.bool(forKey: audienceKey) else { return nil }
        let seen = seen(defaults)
        return Note.allCases.first { $0.place == place && !seen.contains($0.rawValue) }
    }

    private static func seen(_ defaults: UserDefaults) -> Set<String> {
        Set((defaults.string(forKey: seenKey) ?? "").split(separator: ",").map(String.init))
    }

    /// The note for this visit, if any. It counts as seen from here on, whether it is closed or not.
    public static func take(_ place: Place, _ defaults: UserDefaults = .standard) -> Note? {
        guard let note = waiting(place, defaults) else { return nil }
        var seen = seen(defaults)
        seen.insert(note.rawValue)
        defaults.set(seen.sorted().joined(separator: ","), forKey: seenKey)
        return note
    }
}
