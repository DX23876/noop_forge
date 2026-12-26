import Foundation
import RouteTrial
import StrandTraining

/// What route the session of the day asks for: its length from the plan's own steps, and climb, ground and the one stretch it
/// needs from its kind. The shares and metres are assumptions of this trial.
public enum SessionRoute {
    public enum Kind: String, CaseIterable, Sendable { case recovery, easy, long, steady, intervals, hills }

    /// Speed against easy speed for each effort. A ride's speed changes less, since the air holds back more the faster it goes.
    static func speed(_ effort: StudioEffort, _ sport: LoopSport) -> Double {
        let run: Double = switch effort {
        case .recovery: 0.94
        case .easy: 1
        case .steady: 1.07
        case .tempo: 1.15
        case .threshold: 1.22
        case .hard: 1.32
        case .sprint: 1.6
        }
        return sport == .running ? run : 1 + (run - 1) * 0.6
    }

    /// Nil for a session that needs no route: another sport, a treadmill, strength, a race with a course of its own.
    public static func kind(of s: StudioSession) -> Kind? {
        guard s.family == .running || s.family == .cycling, !s.isRace, !StudioRuns.isOnTreadmill(s), case .endurance(let e) = s.content else { return nil }
        let steps = e.flattened
        if steps.contains(where: { $0.cue == StudioCue.uphill }) { return .hills }
        // Blocks with breaks in between, the short ones: longer blocks are an even effort on an even way.
        let blocks = steps.filter { $0.role == .work && ($0.target?.effort ?? .easy).isHard }
        if blocks.count >= 3, blocks.allSatisfy({ seconds($0) <= 360 }) { return .intervals }
        if !blocks.isEmpty || steps.contains(where: { ($0.target?.effort ?? .easy) >= .steady && $0.role != .strides && seconds($0) >= 300 }) { return .steady }
        if s.reasons.contains(.keyLongSession) { return .long }
        return s.effort == .recovery || s.reasons.contains(.recoveryDay) ? .recovery : .easy
    }

    /// `easyMetersPerSecond`: the wearer's usual speed on an easy run or ride, from their own sessions.
    public static func wish(for s: StudioSession, easyMetersPerSecond easy: Double) -> LoopWish? {
        guard let kind = kind(of: s), case .endurance(let e) = s.content, easy > 0 else { return nil }
        let sport: LoopSport = s.family == .running ? .running : .cycling
        var meters = 0.0, block = 0.0, hill = 0.0
        for step in e.flattened {
            let effort = step.target?.effort ?? .easy
            let far = distance(step, easy * speed(effort, sport))
            if step.cue == StudioCue.uphill {
                // Up at half the easy speed or a little more; the way up is walked back down, so the repeats add no loop.
                hill = max(hill, far * 0.5)
                continue
            }
            if kind == .hills, step.role == .recover { continue }
            meters += far
            if step.role == .work, effort >= .threshold { block = max(block, far) }
        }
        let km = meters / 1_000, running = sport == .running
        switch kind {
        case .recovery: return LoopWish(sport, meters: meters, climb: 3 * km, ground: running ? .soft : .firm)
        case .easy: return LoopWish(sport, meters: meters, climb: 6 * km, ground: running ? .soft : .any)
        case .long: return LoopWish(sport, meters: meters, climb: 10 * km)
        case .steady: return LoopWish(sport, meters: meters, climb: 4 * km, ground: .firm, feature: .flat(max(block, running ? 1_500 : 5_000)))
        case .intervals: return LoopWish(sport, meters: meters, climb: 4 * km, ground: .firm, feature: .flat(max(block, running ? 800 : 2_000)))
        case .hills: return LoopWish(sport, meters: max(meters, running ? 3_000 : 10_000), feature: .hill(max(hill, 100)))
        }
    }

    private static func seconds(_ step: StudioStep) -> Double {
        switch step.length {
        case .seconds(let s): return Double(s)
        case .untilHeartRateBelow(_, let most): return Double(most) * 0.75
        case .meters(let m): return m / 3
        case .open: return 0
        }
    }

    private static func distance(_ step: StudioStep, _ speed: Double) -> Double {
        if case .meters(let m) = step.length { return m }
        return seconds(step) * speed
    }
}
