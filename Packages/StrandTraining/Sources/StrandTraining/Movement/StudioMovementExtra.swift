import Foundation

// MARK: - Training Studio: a short block after training
//
// Mobility, stretching or core beside the main goal, for people whose goal is something else: a few minutes right after a
// session, on up to three days a week. The solver plans the week with that much less time on each day, so the block fits the
// day instead of coming on top. A plan without the wearer's yes is unchanged.
//
// Analysis migration required: no. Plan content only.

public struct StudioMovementExtra: Codable, Equatable, Hashable, Sendable {
    public var kind: MovementProgramme.Kind
    public var minutes: Int

    public static let minuteChoices = [5, 10, 15]
    /// ACSM asks for stretching on two or three days a week; core and mobility follow the same number (NOOP choice).
    public static let days = 3
    /// A day keeps at least this much for its main session.
    static let mainFloor = 20

    public init(kind: MovementProgramme.Kind, minutes: Int = 10) {
        self.kind = kind; self.minutes = min(max(5, minutes), 15)
    }

    /// Whether the builder offers it: with goals picked and none that is mobility itself.
    public static func offered(_ stack: StudioGoalStack) -> Bool {
        !stack.isEmpty && !stack.goals.contains { $0.kind == .mobility }
    }

    /// The days as the solver may fill them: the block's minutes kept free where the main session still has room.
    func reserved(_ availability: StudioAvailability) -> StudioAvailability {
        var out = availability
        for i in out.days.indices where out.days[i].minutes >= minutes + Self.mainFloor { out.days[i].minutes -= minutes }
        return out
    }

    /// `week` with the block behind up to three of its sessions, strength days first. A race, a session the wearer brought
    /// along, a rest day and a session another one follows without a break get none; the weeks before a race get no core.
    func added(to week: [StudioSession], availability: StudioAvailability, phase: StudioPhase.Kind?,
               spared: (String) -> Bool = { _ in false }) -> [StudioSession] {
        if kind == .core, phase == .race || phase == .taper || week.contains(where: \.isRace) { return week }
        let followed = Set(week.compactMap(\.brickAfter))
        var hosts: [StudioSession] = []
        for s in week {
            guard s.family != .mobility, !s.isRace, !followed.contains(s.id), !hosts.contains(where: { $0.weekday == s.weekday }) else { continue }
            switch s.content {
            case .strength, .endurance: break
            case .mobility, .fixed, .rest: continue
            }
            if week.contains(where: { $0.weekday == s.weekday && ($0.isRace || $0.family == .mobility) }) { continue }
            hosts.append(s)
        }
        hosts.sort { a, b in
            let x = a.family == .strength ? 0 : 1, y = b.family == .strength ? 0 : 1
            return (x, a.weekday.rawValue) < (y, b.weekday.rawValue)
        }
        var out = week, count = 0
        for host in hosts where count < Self.days {
            let used = week.filter { $0.weekday == host.weekday }.reduce(0) { $0 + $1.minutes }
            let room = min(minutes, (availability.day(host.weekday)?.minutes ?? 0) - used)
            guard room >= 5 else { continue }
            let drills = MovementProgrammes.block(kind, minutes: room, after: host.family, spared: spared)
            // After the day's last session, never between two.
            guard !drills.isEmpty, let last = out.lastIndex(where: { $0.weekday == host.weekday }) else { continue }
            let block = StudioSession(id: host.id + StudioSession.extraSuffix, family: .mobility, effort: .recovery,
                                      title: MovementProgrammes.extraTitle(kind), weekday: host.weekday,
                                      startMinute: out[last].startMinute.map { $0 + out[last].minutes },
                                      minutes: MovementProgrammes.minutes(drills), content: .mobility(drills), reasons: [.wantedByWearer])
            out.insert(block, at: last + 1)
            count += 1
        }
        return out
    }

    /// The whole plan with its blocks, each phase and each week written on its own.
    func added(to plan: StudioPlan, spared: (String) -> Bool = { _ in false }) -> StudioPlan {
        var out = plan
        for i in out.phases.indices {
            out.phases[i].template = added(to: out.phases[i].template, availability: plan.availability, phase: out.phases[i].kind,
                                           spared: spared)
        }
        for (week, sessions) in plan.overrides {
            out.overrides[week] = added(to: sessions, availability: plan.availability, phase: plan.phase(ofWeek: week)?.phase.kind,
                                         spared: spared)
        }
        return out
    }
}

public extension StudioSession {
    internal static let extraSuffix = "-extra"
    /// The few minutes right after another session: part of that one where sessions are counted.
    var isMovementExtra: Bool { family == .mobility && id.hasSuffix(Self.extraSuffix) }
}
