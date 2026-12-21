import Foundation

/// One account's last successful catalogue and the choices that govern future checks.
/// The host stores credentials separately. Replacing a credential discards this entire value.
public struct CoachCatalogue: Codable, Equatable {
    public private(set) var models: [String] = []
    public private(set) var additions: [String] = []
    public private(set) var recommended: String?
    public private(set) var checkedAt: Date?
    public private(set) var daily = false
    public private(set) var follow = false

    public init() {}

    public static let interval: TimeInterval = 24 * 60 * 60

    public func isDue(at now: Date = Date()) -> Bool {
        daily && (checkedAt.map { now.timeIntervalSince($0) >= Self.interval } ?? true)
    }

    public mutating func setDaily(_ enabled: Bool) {
        daily = enabled
        if !enabled { follow = false }
    }

    public mutating func setFollow(_ enabled: Bool) {
        follow = enabled && daily && recommended != nil
    }

    public mutating func dismiss() { additions = [] }

    /// A failed or empty pull cannot advance the clock or replace a working list.
    @discardableResult
    public mutating func update(_ ids: [String], recommended pick: String?, at now: Date = Date()) -> Bool {
        var seen = Set<String>()
        let live = ids.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && seen.insert($0).inserted }
        guard !live.isEmpty else { return false }
        let read = Set(models).subtracting(additions)
        additions = models.isEmpty ? [] : live.filter { !read.contains($0) }
        models = live
        recommended = pick.flatMap { seen.contains($0) ? $0 : nil }
        checkedAt = now
        return true
    }

    public mutating func removeModels(where remove: (String) -> Bool) {
        models.removeAll(where: remove)
        additions.removeAll(where: remove)
        if let pick = recommended, remove(pick) { recommended = nil }
        if recommended == nil { follow = false }
    }

    public func picker(fallback: [String], selected: String) -> [String] {
        let ids = models.isEmpty ? fallback : models
        let id = selected.trimmingCharacters(in: .whitespacesAndNewlines)
        return id.isEmpty || ids.contains(id) ? ids : ids + [id]
    }

    public static func load(_ provider: String, from defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: "ai.catalogue." + provider),
              let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }

    public func save(_ provider: String, to defaults: UserDefaults = .standard) {
        let key = "ai.catalogue." + provider
        if self == Self() { defaults.removeObject(forKey: key) }
        else if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: key) }
    }
}
