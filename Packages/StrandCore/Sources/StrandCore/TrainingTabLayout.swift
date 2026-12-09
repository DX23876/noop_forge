import Foundation

/// The wearer's arrangement of the Training tab's Workouts page (#96): which sections show and in what order.
/// The start button is not a section, it stays at the top, and the page switch above it is not part of the page.
/// Stored per install as two string lists (never in the backup, like every other layout preference); both
/// platforms read them back through `resolve`, so a layout reads the same on iOS and Android.
public struct TrainingTabLayout: Equatable, Sendable {
    /// The sections, in their default order.
    public enum Section: String, CaseIterable, Sendable {
        /// Today's training advice.
        case advice
        /// "Your plans": every plan, today's session first, a new plan, plan with the coach.
        case plans
        /// "Plan and library": routines and exercises.
        case library
        /// The muscle map.
        case muscles
        /// "Your body": spared body parts, not feeling well.
        case body
        /// "Your week": the days and whether the week is enough.
        case week
    }

    public private(set) var order: [Section]
    public private(set) var hidden: Set<Section>

    public static let standard = TrainingTabLayout(order: Section.allCases, hidden: [])

    /// The sections to draw, in order.
    public var visible: [Section] { order.filter { !hidden.contains($0) } }
    public var isDefault: Bool { self == .standard }

    /// What to store: the order as names, and the hidden names in that order.
    public var storedOrder: [String] { order.map(\.rawValue) }
    public var storedHidden: [String] { order.filter { hidden.contains($0) }.map(\.rawValue) }

    /// Reads a stored layout back. Unknown or doubled names are dropped. A section the stored order lacks (one
    /// added after the wearer edited) goes right after the section that precedes it in the default order, or
    /// first when none does; it shows, since the wearer never chose to hide it.
    public static func resolve(order: [String]?, hidden: [String]?) -> TrainingTabLayout {
        var seen = Set<Section>()
        var result = (order ?? []).compactMap(Section.init(rawValue:)).filter { seen.insert($0).inserted }
        for (index, section) in Section.allCases.enumerated() where !seen.contains(section) {
            let before = Section.allCases[..<index].reversed().first { seen.contains($0) }
            let at = before.flatMap { result.firstIndex(of: $0) }.map { $0 + 1 } ?? 0
            result.insert(section, at: at)
            seen.insert(section)
        }
        return TrainingTabLayout(order: result, hidden: Set((hidden ?? []).compactMap(Section.init(rawValue:))))
    }

    /// Moves sections as a list's drag does: `offsets` are the rows taken, `destination` the row they land before.
    public mutating func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        let moving = offsets.sorted().filter { order.indices.contains($0) }.map { order[$0] }
        let landing = destination - offsets.filter { $0 < destination }.count
        var rest = order.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        rest.insert(contentsOf: moving, at: min(max(landing, 0), rest.count))
        order = rest
    }

    public mutating func setHidden(_ section: Section, _ isHidden: Bool) {
        if isHidden { hidden.insert(section) } else { hidden.remove(section) }
    }
}
