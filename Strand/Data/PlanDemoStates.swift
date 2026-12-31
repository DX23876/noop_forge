import Foundation
import StrandCore
import StrandTraining

/// Every state of the day's session and of a pause for a photo round, on both phones. Only a start route asks for one
/// (`--demo-daysession`, `--demo-planpause`; on Android the extras `demo_daysession` and `demo_planpause` of the demo build).
///
/// Analysis migration required: no.
enum PlanDemoStates {
    static func day(_ name: String?) -> StudioDaySession.Day? {
        switch name {
        case "rest": return .rest([])
        case "session": return StudioDaySession.day(.init(today: "2026-12-31", advice: .steady), profile: AthleteProfile(computedFor: "2026-12-31"))
        case "waiting": return .waiting
        case "planned": return .planned
        case "paused": return .paused(.away)
        case "doctor": return .paused(.doctor)
        case "stop": return .stop
        case "done": return .done
        default: return nil
        }
    }

    static func pause(_ name: String?, today: String) -> PlanPauseBook.State? {
        func day(_ n: Int) -> String { StudioDay.add(today, n) }
        let pause: PlanPause
        switch name {
        case "planned": pause = PlanPause(id: "demo", reason: .travelling, from: day(3), back: day(10))
        case "paused": pause = PlanPause(id: "demo", reason: .ill, from: day(-3), back: day(2))
        case "open": pause = PlanPause(id: "demo", reason: .injured, from: day(-5), parts: [.knee])
        case "doctor": pause = PlanPause(id: "demo", reason: .ill, from: day(-2), seeDoctor: true)
        case "back": pause = PlanPause(id: "demo", reason: .ill, from: day(-9), back: day(-1))
        default: return nil
        }
        return PlanPauseBook.state(pause, plan: nil, today: today)
    }

    /// The word after a launch argument.
    static func argument(_ name: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        return args.firstIndex(of: name).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
    }
}
