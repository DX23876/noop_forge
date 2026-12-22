import Foundation
import StrandCore
import StrandTraining

// The demo person's triathlon, for photo rounds of its week only (`--demo-studio triathlon`, Android `demo_studio`): an
// Olympic distance in eleven weeks with a weak swim, seven hours a week and long swims in open water. Written when that
// page is asked for and the followed plan has no triathlon or duathlon.
//
// Analysis migration required: no.

extension StudioController {
    func seedDemoTriathlon(repo: any StudioRepository) async {
        if !loaded { await load(repo: repo) }
        guard active?.goals.goals.contains(where: { $0.multisport != nil }) != true else { return }
        let goal = StudioGoal(id: "demo-triathlon", kind: .race, dueDay: StudioDay.add(today, 77),
                              multisport: StudioMultisport(format: .triOlympic, weakLeg: .swimming), openWater: true)
        let availability = StudioAvailability(days: [
            .init(weekday: .monday, minutes: 45), .init(weekday: .tuesday, minutes: 60),
            .init(weekday: .wednesday, minutes: 60), .init(weekday: .thursday, minutes: 60),
            .init(weekday: .saturday, minutes: 150), .init(weekday: .sunday, minutes: 75),
        ])
        await solve(StudioRequest(goals: StudioGoalStack([goal]), availability: availability, setup: StudioSetup(),
                                  profile: profile, startDay: today, today: today))
        guard let plan = candidates.first?.plan else { return }
        await activate(plan, repo: repo)
    }
}
