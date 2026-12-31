import Foundation

/// The coach memory in words: how its facts reach the coach, in which groups they stand, where each came from and what
/// forgetting all of them costs. Shared by the iPhone's Memory page and, through the core, Android's.
@MainActor
enum CoachMemoryText {
    /// The card's one-line honesty about how these facts reach the model. Split by actual reach rather than by a bare
    /// count, which never told anyone whether any of them were being used at all. Nil for an empty memory.
    static func reach(_ facts: [CoachMemory.MemoryFact]) -> String? {
        let reach = CoachMemory.reach(of: facts)
        var parts: [String] = []
        if reach.alwaysOn > 0 { parts.append(String(localized: "\(reach.alwaysOn) frame every reply")) }
        if reach.whenRelevant > 0 { parts.append(String(localized: "\(reach.whenRelevant) come up when they're relevant")) }
        if reach.awaitingConfirmation > 0 {
            parts.append(String(localized: "\(reach.awaitingConfirmation) waiting for you to confirm"))
        }
        if reach.expired > 0 { parts.append(String(localized: "\(reach.expired) expired")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// One section per kind of fact. Unconfirmed first (they're waiting on the user), then the ones that frame every
    /// reply, then everything else by category, then expired, so the list leads with what needs the user. The titles
    /// are English keys.
    static func groups(_ memory: CoachMemory) -> [(title: String, facts: [CoachMemory.MemoryFact])] {
        let all = memory.facts
        let pending = all.filter { $0.verification == .pendingConfirmation && memory.isActive($0) }
        let expired = all.filter { !memory.isActive($0) }
        let alwaysOn = all.filter { memory.isActive($0) && $0.importance == .pinned && $0.verification == .confirmed }
        let handled = Set(pending.map(\.id)).union(expired.map(\.id)).union(alwaysOn.map(\.id))
        let rest = all.filter { !handled.contains($0.id) }

        var groups: [(title: String, facts: [CoachMemory.MemoryFact])] = []
        if !pending.isEmpty { groups.append((title: "Waiting for your confirmation", facts: pending)) }
        if !alwaysOn.isEmpty { groups.append((title: "Frames every reply", facts: alwaysOn)) }
        for category in CoachMemory.Category.allCases {
            let inCategory = rest.filter { $0.category == category }
            if !inCategory.isEmpty { groups.append((title: category.label, facts: inCategory)) }
        }
        if !expired.isEmpty { groups.append((title: "Expired", facts: expired)) }
        return groups
    }

    /// Where a fact came from, how often it was seen, what it used to say and until when it holds: the answer to "why
    /// does the coach think this?".
    static func provenance(_ fact: CoachMemory.MemoryFact, isActive: Bool) -> [String] {
        func day(_ date: Date) -> String { date.formatted(date: .abbreviated, time: .omitted) }
        var lines: [String] = [source(fact.source)]
        lines.append(String(localized: "First saved \(day(fact.createdAt))"))
        lines.append(String(localized: "\(fact.evidenceCount) observation(s)"))
        if let previous = fact.revisions.last?.previousText { lines.append(String(localized: "Previously: \(previous)")) }
        if let until = fact.validUntil {
            lines.append(isActive ? String(localized: "Expires \(day(until))") : String(localized: "Expired \(day(until))"))
        }
        if fact.sensitivity == .health { lines.append(String(localized: "Treated as health information.")) }
        return lines
    }

    static func source(_ source: CoachMemory.Source) -> String {
        switch source {
        case .user: return String(localized: "You told the coach this.")
        case .coachTool: return String(localized: "The coach saved this during a conversation.")
        case .conversationSummary: return String(localized: "Distilled from a past conversation.")
        case .legacy: return String(localized: "Saved before the coach recorded where facts came from.")
        }
    }

    /// The last warning before the memory is gone. Leads with the always-on facts when there are any, because those are
    /// the costly half: a preference the coach can pick up again from the next conversation, an injury it cannot.
    static func forgetAllWarning(_ facts: [CoachMemory.MemoryFact]) -> String {
        let alwaysOn = CoachMemory.reach(of: facts).alwaysOn
        guard alwaysOn > 0 else {
            return String(localized: "There is no undo, and no archive. The coach starts again from nothing.")
        }
        return String(localized: "\(alwaysOn) of them frame every reply — injuries and hard constraints you'd have to tell the coach again. There is no undo, and no archive.")
    }
}
