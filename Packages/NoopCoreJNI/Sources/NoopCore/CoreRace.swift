import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The race page, its setup, the shoes, the sweat test and the weather on Android (`studio.race.*`, see `CoreStudio`):
/// iOS `RacePageView`, `RaceSetupView`, `RaceShoesView`, `RaceSweatView`. Everything runs through the shared
/// `StudioController+Race.swift`; Kotlin draws the words and fetches the weather addresses it is given.
///
/// Ops: `page` {plan, goalId?, busy?}; `line` {plan}; `strategy` {plan, goalId, strategy} and `place` {plan, goalId}
/// answer the stored `plan`; `open` {goalId, plan | builder, step?} answers the setup form with its `id`, `set` {id,
/// field, value}, `go` {id, by}, `course` {id, name, data (base64)}, `save` {id} answers `plan` or the builder's page,
/// `close` {id}; `weatherDue`, `weatherKeep` {job, bodies}, `weatherConsent` {on?}, `training`; `shoes` {open?},
/// `shoesSet` {field, value, open?}; `sweat`, `sweatSet` {form, field, value}, `sweatSave` {form}.
///
/// Analysis migration required: no.
@MainActor
enum CoreRace {
    private struct Open {
        var draft: RaceSetupDraft
        var plan: StudioPlan?
        var builder: String?
    }
    private static var opened: [String: Open] = [:]

    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        guard op.hasPrefix("studio.race.") else { return nil }
        let name = String(op.dropFirst("studio.race.".count))
        // The phone's distance and temperature units live in Kotlin's preferences; the shared words read them here.
        for (key, stored) in [("distanceUnit", UnitPrefs.distanceSystemKey), ("temperatureUnit", UnitPrefs.temperatureKey)] {
            if let raw = args[key] as? String { UserDefaults.standard.set(raw, forKey: stored) }
        }
        if let answer = await page(name, args, studio: studio, host: host) { return answer }
        if let answer = await setup(name, args, studio: studio, host: host) { return answer }
        if let answer = await weather(name, args, studio: studio, host: host) { return answer }
        return await forms(name, args, studio: studio, host: host) ?? CoreStudio.error("unknownOp")
    }

    private static func answer(_ key: String, _ value: (some Encodable)?) -> String {
        CoreStudio.object([key: value.flatMap { CoreStudio.encode($0) } ?? NSNull()])
    }

    private static func page(_ name: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        if name == "demo" {
            // The photo round's race (`demo_studio`, debug builds only).
            await studio.seedDemoRace(repo: host)
            return CoreStudio.object(["goalId": studio.active.flatMap { studio.leadingRace($0)?.id } ?? NSNull()])
        }
        guard ["page", "line", "strategy", "place"].contains(name) else { return nil }
        guard let plan = CoreStudio.plan(args) else { return CoreStudio.error("plan") }
        let goalId = args["goalId"] as? String ?? studio.leadingRace(plan)?.id ?? ""
        switch name {
        case "page":
            return answer("page", await studio.racePage(goalId: goalId, plan: plan, repo: host, weatherBusy: args["busy"] as? Bool ?? false))
        case "line": return answer("line", studio.raceLine(plan))
        case "strategy":
            return answer("plan", await studio.chooseStrategy(args["strategy"] as? String ?? "", goalId: goalId, plan: plan, repo: host))
        default: return answer("plan", await studio.placeRaceNearTraining(goalId: goalId, plan: plan, repo: host))
        }
    }

    private static func setup(_ name: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        if name == "open" {
            let builder = args["builder"] as? String, plan = CoreStudio.plan(args)
            let state = builder.flatMap { CoreStudioBuilder.builders[$0] }
            guard let goals = state?.goals ?? plan?.goals, let studioSetup = state?.setup ?? plan?.setup,
                  let goal = goals.goals.first(where: { $0.id == args["goalId"] as? String }) else { return CoreStudio.error("goal") }
            let step = RaceSetupStep(rawValue: (args["step"] as? NSNumber)?.intValue ?? 0) ?? .course
            guard let draft = await studio.openRace(StudioGoalDetailLogic.opened(goal), setup: studioSetup, followed: state == nil,
                                                    step: step, repo: host) else { return CoreStudio.error("store") }
            let id = UUID().uuidString
            opened[id] = Open(draft: draft, plan: state == nil ? plan : nil, builder: state == nil ? nil : builder)
            return form(id)
        }
        guard ["set", "go", "course", "save", "close"].contains(name) else { return nil }
        guard let id = args["id"] as? String, var open = opened[id] else { return CoreStudio.error("setup") }
        switch name {
        case "set": await studio.answer(&open.draft, args["field"] as? String ?? "", args["value"] as? String ?? "", repo: host)
        case "go": open.draft.go((args["by"] as? NSNumber)?.intValue ?? 1)
        case "course":
            let data = (args["data"] as? String).flatMap { Data(base64Encoded: $0) } ?? Data()
            await studio.addCourse(data, name: args["name"] as? String ?? "", to: &open.draft, repo: host)
        case "save":
            opened[id] = nil
            let goal = open.draft.finished
            if let builder = open.builder, var b = CoreStudioBuilder.builders[builder] {
                b.goals.replace(goal)
                b.setup.statedCriticalPowerW = open.draft.powerW
                CoreStudioBuilder.builders[builder] = b
                await studio.loadRaceTimes(goals: [goal], setup: b.setup, repo: host)
                return CoreStudioBuilder.page(builder, studio: studio, host: host)
            }
            guard let plan = open.plan else { return CoreStudio.error("plan") }
            return answer("plan", await studio.saveRace(goal, powerW: open.draft.powerW, plan: plan, repo: host))
        default:
            opened[id] = nil
            return CoreStudio.object([:])
        }
        opened[id] = open
        return form(id)
    }

    private static func form(_ id: String) -> String {
        guard let open = opened[id] else { return CoreStudio.error("setup") }
        return CoreStudio.object(["id": id, "form": CoreStudio.encode(open.draft.page()) ?? NSNull()])
    }

    private static func weather(_ name: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        switch name {
        case "weatherDue": return answer("jobs", await studio.weatherDue(repo: host))
        case "weatherKeep":
            guard let job = CoreStudio.decode(WeatherJob.self, args["job"]) else { return CoreStudio.error("job") }
            let bodies = (args["bodies"] as? [Any] ?? []).map { ($0 as? String)?.data(using: .utf8) }
            await studio.keepWeather(bodies, for: job, repo: host)
            return CoreStudio.object([:])
        case "weatherConsent":
            if let on = args["on"] as? Bool { await studio.setWeather(on, repo: host) }
            let on = await studio.weatherConsent(repo: host)
            return CoreStudio.object(["on": on == true, "asked": on != nil, "info": RacePage.consentInfo])
        case "training": return answer("line", await studio.trainingWeather(repo: host))
        default: return nil
        }
    }

    private static func forms(_ name: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        let field = args["field"] as? String ?? "", value = args["value"] as? String ?? ""
        switch name {
        case "shoes", "shoesSet":
            var open = args["open"] as? String
            if name == "shoesSet" { open = await studio.answerShoes(field, value, open: open, repo: host) }
            let page = await studio.shoesPage(open: open, repo: host)
            return CoreStudio.object(["form": page.flatMap { CoreStudio.encode($0) } ?? NSNull(), "open": open ?? NSNull()])
        case "sweat", "sweatSet", "sweatSave":
            let weight = await host.studioLatestWeightKg()
            var form = CoreStudio.decode(SweatForm.self, args["sweat"]) ?? SweatForm(weightKg: weight)
            if name == "sweatSave" { return CoreStudio.object(["saved": await studio.saveSweat(form, repo: host)]) }
            if field == "deleteLast", let last = await studio.lastSweatTest(repo: host) { await studio.deleteSweat(last.id, repo: host) }
            else if name == "sweatSet" { form.apply(field, value) }
            let last = await studio.lastSweatTest(repo: host)
            return CoreStudio.object(["form": CoreStudio.encode(form.page(last: last)) ?? NSNull(), "sweat": CoreStudio.encode(form) ?? NSNull()])
        default: return nil
        }
    }
}
