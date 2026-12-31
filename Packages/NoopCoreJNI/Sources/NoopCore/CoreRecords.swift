import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The record day and the skill ladders on Android (`studio.record.*`, `studio.skills.*`), a door onto the shared
/// `RecordDayPage`, `RecordLivePage` and `SkillLadderCard`. The iPhone calls the same functions directly.
///
/// Ops: `record.today` {final?, demo?} the page; `record.start` {day} answers `routine` with its id or `run` with the
/// attempt; `record.decline` {day} puts the card away. `records.live` {attempt, distanceM, movingS} gives the words beside the
/// running workout, `records.begin` with the same arguments the attempt from now on.
/// `skills.list` {demo?} the ladders and their words; `skills.workouts`, `skills.add` {ladder, workoutId}, `skills.start` {ladder}.
///
/// Analysis migration required: no.
@MainActor
enum CoreRecords {
    private struct Skills: Encodable {
        var title, intro, now, train, add, pick, noWorkout, pace: String
        var ladders: [SkillLadderCard]
    }

    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        CoreStrengthRound.mirrorSettings(args)
        let clock = CoreClock(args), store = host.reader.store
        switch op {
        case "studio.record.today":
            let answer: RecordDayAnswer
            if let demo = RecordDemoStates.record(args["demo"] as? String, today: studio.today) { answer = demo }
            else {
                await studio.load(repo: host)
                answer = await read(args, final: (args["final"] as? NSNumber)?.boolValue ?? false, studio: studio, host: host)
            }
            return CoreRead.json(RecordDayPage.make(answer, today: studio.today, person: CoreMedals.person(args), exerciseName: studio.exerciseName))

        case "studio.record.start":
            guard let day = args["day"] as? String else { return CoreStudio.error("args") }
            let demo = RecordDemoStates.record(args["demo"] as? String, today: studio.today)?.calls
            let calls: [RecordCall]
            if let demo { calls = demo } else { calls = await RecordDayBook.calls(store) }
            guard let call = calls.first(where: { $0.day == day }) else { return CoreStudio.error("call") }
            if let attempt = RecordAttempt(call) { return CoreStudio.object(["start": "run", "attempt": CoreStudio.encode(attempt) as Any]) }
            await studio.load(repo: host)
            let session = studio.recordSession(call, title: RecordDayText.title.words)
            guard let id = try? await StudioPlanSync.keepDaySession(store: store, session, today: studio.today, now: clock.now) else {
                return CoreStudio.error("session")
            }
            return CoreStudio.object(["start": "routine", "routineId": id.uuidString])

        case "studio.record.decline":
            guard let day = args["day"] as? String else { return CoreStudio.error("args") }
            do { try await RecordDayBook.decline(day: day, store: store, now: clock.now) } catch { return CoreStudio.error("write") }
            return CoreStudio.object(["ok": true])

        case "studio.skills.list":
            let all = await skills(args, studio: studio, store: store, clock: clock)
            let person = CoreMedals.person(args)
            typealias T = SkillLadderText
            let exercises = await catalogue(studio, store)
            return CoreRead.json(Skills(title: T.title.words, intro: T.intro.words, now: T.now.words, train: T.train.words, add: T.add.words,
                                        pick: T.pickWorkout.words, noWorkout: T.noWorkout.words, pace: T.pace.words,
                                        ladders: SkillLadderCard.sorted(all).map { SkillLadderCard.make($0, person: person, exercises: exercises) }))

        case "studio.skills.workouts", "studio.skills.add", "studio.skills.start":
            guard let ladder = (args["ladder"] as? String).flatMap(SkillLadder.init(rawValue:)),
                  let p = await skills(args, studio: studio, store: store, clock: clock).first(where: { $0.ladder == ladder }) else { return CoreStudio.error("args") }
            if op == "studio.skills.workouts" { return CoreRead.json(await SkillLadderActions.workouts(p, store: store)) }
            if op == "studio.skills.add" {
                guard let id = args["workoutId"] as? String, await SkillLadderActions.add(p, to: id, store: store, now: clock.now) else { return CoreStudio.error("write") }
                return CoreStudio.object(["ok": true])
            }
            guard let id = await SkillLadderActions.start(p, today: studio.today, store: store, now: clock.now) else { return CoreStudio.error("session") }
            return CoreStudio.object(["start": "routine", "routineId": id.uuidString])
        default: return nil
        }
    }

    /// The words beside a running workout. Asked every few seconds, so it opens neither the store nor the Studio.
    static func live(_ op: String, _ args: [String: Any]) -> String {
        guard var attempt = CoreStudio.decode(RecordAttempt.self, args["attempt"]) else { return CoreStudio.error("args") }
        let far = (args["distanceM"] as? NSNumber)?.doubleValue ?? 0, spent = (args["movingS"] as? NSNumber)?.doubleValue ?? 0
        switch op {
        case "records.begin":
            attempt.begin(distanceM: far, movingS: spent)
            return CoreRead.json(attempt)
        case "records.live":
            return CoreRead.json(RecordLivePage.make(attempt, distanceM: far, movingS: spent, miles: CoreRunning.miles(args)))
        default: return CoreStudio.error("op")
        }
    }

    private static func skills(_ args: [String: Any], studio: StudioController, store: WhoopStore, clock: CoreClock) async -> [SkillLadders.Progress] {
        if let demo = RecordDemoStates.skills(args["demo"] as? String, today: studio.today) { return demo }
        return await SkillLadderBook.progress(store, now: clock.now, timeZone: clock.timeZone)
    }

    private static func catalogue(_ studio: StudioController, _ store: WhoopStore) async -> [TrainingExercise] {
        if !studio.exercises.isEmpty { return studio.exercises }
        // On a new install nobody has opened Training yet: without the library a step has no name.
        await CoreTraining.prepare(store: store)
        return (try? await store.trainingExercises()) ?? []
    }

    private static func read(_ args: [String: Any], final: Bool, studio: StudioController, host: CoreStudio.Host) async -> RecordDayAnswer {
        let clock = CoreClock(args)
        let pain = (args["painReports"] as? String) ?? UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey)
        return await studio.recordDay(guidance: host.guidanceSnapshot, maxHeartRate: host.maxHeartRate, painReports: pain, final: final, now: clock.now,
                                      timeZone: clock.timeZone, repo: host)
    }
}
