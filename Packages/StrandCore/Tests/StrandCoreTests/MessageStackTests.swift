import XCTest
@testable import StrandCore

final class MessageStackTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Int {
        Int(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!.timeIntervalSince1970)
    }

    private func clock(_ day: Int, _ hour: Int, _ minute: Int = 0) -> MessageStack.Clock {
        .init(now: at(day, hour, minute), calendar: calendar, bedtimeMinute: 23 * 60)
    }

    private let pictures = MessagePictures.Context(hour: 8, month: 12, region: "DE", sex: nil,
                                                   available: Set(MessagePictures.all.map(\.name)))

    private func run(_ c: [MessageStack.Candidate], _ state: MessageStack.State, _ clock: MessageStack.Clock,
                     holding: String? = nil, quiet: Bool = false) -> MessageStack.Result {
        MessageStack.resolve(c, state: state, clock: clock, day: "2026-12-27", pictures: pictures, holding: holding, quiet: quiet)
    }

    func testTheFigureSaysWhatIsPersonalAndNothingElse() {
        for k in MessageKinds.figure { XCTAssertTrue(MessageKinds.isKnown(k), k) }
        for k in ["advice.steady", "advice.done", "morningTalk", "workoutMoment", "sleepCatchUp", "backOnFeet", Figure.kind] {
            XCTAssertTrue(MessageKinds.figureSays(k, warning: false), k)
            XCTAssertFalse(MessageKinds.figureSays(k, warning: true), k)
        }
        for k in [MessageKinds.safety, "illness", "battery-low", "hint.strapSync", "hint.whatsNew", "help-tip", "morning-letter", "coach-question",
                  "weightMilestone", "hint.weighIn", "goal-achieved", "cyclePhase", "day-streak", "stepsBelowUsual", "planDeviation", "inactivity"] {
            XCTAssertFalse(MessageKinds.figureSays(k, warning: false), k)
        }
    }

    func testWarningsFirstThenTheNewestThenTheArrivalOrder() {
        // The first opening of the morning: everything comes in one go.
        let morning: [MessageStack.Candidate] = [
            .init(id: "tour", kind: "hint.tour"), .init(id: "letter", kind: "morning-letter", at: at(27, 7)),
            .init(id: "q", kind: "coach-question"), .init(id: "advice", kind: "advice.planned"),
            .init(id: "strap", kind: "hint.strapSync", severity: 1), .init(id: "ill", kind: "illness", severity: 1),
        ]
        var r = run(morning, .init(), clock(27, 8))
        XCTAssertEqual(r.cards.map(\.id), ["ill", "strap", "advice", "q", "letter"], "the least important makes room")
        XCTAssertTrue(r.toInbox.isEmpty, "a step of the tour waits for a place, it is not in the list")
        // A new one at noon goes on top, under the warnings.
        r = run(morning + [.init(id: "best", kind: "personal-best")], r.state, clock(27, 12))
        XCTAssertEqual(r.cards.prefix(3).map(\.id), ["ill", "strap", "best"])
        XCTAssertEqual(r.cards.count, 5)
        XCTAssertEqual(r.toInbox, ["letter"])
        XCTAssertTrue(run(morning + [.init(id: "best", kind: "personal-best")], r.state, clock(27, 12, 1)).toInbox.isEmpty, "named once")
        // The two warnings are gone: the tour has a place again.
        r = run(morning.dropLast(2) + [.init(id: "best", kind: "personal-best")], r.state, clock(27, 13))
        XCTAssertTrue(r.cards.map(\.id).contains("tour"))
    }

    func testReadIsReadAndANewDayBringsItsOwnAdvice() {
        let today = [MessageStack.Candidate(id: "advice:27", kind: "advice.planned")]
        var r = run(today, .init(), clock(27, 8))
        XCTAssertEqual(r.cards.count, 1)
        r.state.markRead(r.cards[0].stands, now: at(27, 8, 5))
        r = run(today, r.state, clock(27, 9))
        XCTAssertTrue(r.cards.isEmpty)
        XCTAssertTrue(r.toInbox.isEmpty, "a read one does not go to the inbox a second time")
        // The same matter in other words stays away that day.
        r = run([.init(id: "advice2:27", kind: "trainingSuggestion")], r.state, clock(27, 10))
        XCTAssertTrue(r.cards.isEmpty)
        r = run([.init(id: "advice:28", kind: "advice.steady")], r.state, clock(28, 8))
        XCTAssertEqual(r.cards.map(\.id), ["advice:28"])
    }

    func testAReadWarningComesBackOnlyWhenItGetsWorse() {
        var r = run([.init(id: "ill", kind: "illness", severity: 1)], .init(), clock(27, 8))
        r.state.markRead(["ill"], now: at(27, 8))
        XCTAssertTrue(run([.init(id: "ill", kind: "illness", severity: 1, read: true)], r.state, clock(27, 9)).cards.isEmpty)
        r = run([.init(id: "ill", kind: "illness", severity: 2, read: true)], r.state, clock(27, 9))
        XCTAssertEqual(r.cards.map(\.id), ["ill"])
        // And stays, although the inbox still calls it read.
        XCTAssertEqual(run([.init(id: "ill", kind: "illness", severity: 2, read: true)], r.state, clock(27, 9, 1)).cards.count, 1)
    }

    func testUndoBringsItBack() {
        var r = run([.init(id: "a", kind: "advice.planned")], .init(), clock(27, 8))
        r.state.markRead(["a"], now: at(27, 8))
        r.state.markUnread(["a"])
        XCTAssertEqual(run([.init(id: "a", kind: "advice.planned")], r.state, clock(27, 8)).cards.count, 1)
    }

    func testEachMessageHasItsTime() {
        let debt = [MessageStack.Candidate(id: "debt", kind: "sleep-debt", at: at(27, 7))]
        XCTAssertTrue(run(debt, .init(), clock(27, 16)).cards.isEmpty)
        var r = run(debt, .init(), clock(27, 18))
        XCTAssertEqual(r.cards.first?.since, at(27, 17), "new is what is due now")
        r = run(debt, r.state, clock(27, 23, 1))
        XCTAssertTrue(r.cards.isEmpty)
        XCTAssertEqual(r.toInbox, ["debt"])
        XCTAssertTrue(run(debt, r.state, clock(27, 23, 2)).toInbox.isEmpty)
        // The advice ends three hours before the bedtime.
        let advice = run([.init(id: "a", kind: "advice.planned")], .init(), clock(27, 8))
        XCTAssertEqual(run([.init(id: "a", kind: "advice.planned")], advice.state, clock(27, 20, 1)).toInbox, ["a"])
        // The alarm rang: for the list only.
        XCTAssertEqual(run([.init(id: "w", kind: "smart-alarm", at: at(27, 7))], .init(), clock(27, 8)).toInbox, ["w"])
    }

    func testTheCardInFrontNeverLeavesWhileItIsLookedAt() {
        let start = run([.init(id: "a", kind: "advice.planned")], .init(), clock(27, 19))
        let late = run([.init(id: "a", kind: "advice.planned"), .init(id: "n", kind: "personal-best")], start.state, clock(27, 21), holding: "a")
        XCTAssertEqual(late.cards.map(\.id), ["a", "n"])
        let reopened = run([.init(id: "a", kind: "advice.planned"), .init(id: "n", kind: "personal-best")], late.state, clock(27, 21))
        XCTAssertEqual(reopened.cards.map(\.id), ["n"])
    }

    func testOneMatterOneCard() {
        var r = run([.init(id: "m", kind: "trainingAdvice"), .init(id: "a", kind: "advice.behindGoal"),
                     .init(id: "low", kind: "battery-low"), .init(id: "sync", kind: "hint.strapSync", severity: 1)], .init(), clock(27, 9))
        XCTAssertEqual(r.cards.map(\.id), ["sync", "a", "low"], "the battery and the sync are two things")
        let advice = r.cards.first { $0.id == "a" }!
        XCTAssertEqual(Set(advice.stands), ["a", "m"])
        r.state.markRead(advice.stands, now: at(27, 9))
        XCTAssertEqual(run([.init(id: "m", kind: "trainingAdvice")], r.state, clock(27, 10)).cards.count, 0)
    }

    func testAWarningIsNeverPushedOut() {
        let warnings = (0..<7).map { MessageStack.Candidate(id: "w\($0)", kind: $0 == 0 ? "illness" : "night-missing", severity: 1) }
        let r = run([.init(id: "x", kind: "hint.tour")] + warnings, .init(), clock(27, 9))
        XCTAssertEqual(r.cards.filter(\.warning).count, 2, "one matter, one card")
        XCTAssertFalse(r.toInbox.contains { $0.hasPrefix("w") })
    }

    // MARK: The review of 2026-12-27

    /// "Rest today and have it checked" speaks at once, whatever became of the advice before it (M1).
    func testTheSafetyAdviceComesThroughAlways() {
        let planned = MessageStack.Candidate(id: "advice:27", kind: "advice.planned")
        let safety = MessageStack.Candidate(id: "advice-safety:27", kind: "advice.safety")
        let strap = MessageStack.Candidate(id: "strap", kind: "hint.strapSync", severity: 2)
        var read = run([planned], .init(), clock(27, 7))
        read.state.markRead(["advice:27"], now: at(27, 7, 5))
        XCTAssertEqual(run([safety, strap], read.state, clock(27, 12)).cards.map(\.id), ["advice-safety:27", "strap"], "before the strap")
        // The advice left by its time.
        let first = run([planned], .init(), clock(27, 7))
        let left = run([planned], first.state, clock(27, 20, 30))
        XCTAssertTrue(left.cards.isEmpty)
        let late = run([safety], left.state, clock(27, 20, 31))
        XCTAssertEqual(late.cards.map(\.id), ["advice-safety:27"])
        XCTAssertEqual(run([safety], late.state, clock(27, 23, 59)).cards.count, 1, "no time of the day ends it")
        // Nothing beside it says train or move.
        XCTAssertEqual(run([safety, planned, .init(id: "s", kind: "stepGoal"), .init(id: "i", kind: "inactivity")], .init(), clock(27, 16)).cards.count, 1)
    }

    /// Wiping one warning reads that one (M2).
    func testAWarningNobodySawIsNotRead() {
        let sync = MessageStack.Candidate(id: "sync", kind: "hint.strapSync", severity: 1)
        let now = MessageStack.Candidate(id: "crit", kind: "battery-critical", severity: 3)
        let low = MessageStack.Candidate(id: "low", kind: "battery-low")
        var r = run([sync, now, low], .init(), clock(27, 9))
        XCTAssertEqual(r.cards.map(\.id), ["crit", "sync"], "one card for the battery, the worst")
        XCTAssertEqual(r.cards[0].stands, ["crit"])
        r.state.markRead(r.cards[0].stands, now: at(27, 9))
        r = run([sync, now, low], r.state, clock(27, 9, 1))
        XCTAssertEqual(r.cards.map(\.id), ["sync"])
        XCTAssertEqual(r.toInbox, ["low"], "said by the worse one: unread in the inbox, not read")
        XCTAssertNil(r.state.entries["low"]?.done)
        for kind in ["strap-locked", "not-worn", "night-missing"] {
            var two = run([.init(id: "a", kind: kind, severity: 1), now], .init(), clock(27, 9))
            XCTAssertEqual(two.cards.count, 2, kind)
            two.state.markRead(two.cards[0].stands, now: at(27, 9))
            XCTAssertEqual(run([.init(id: "a", kind: kind, severity: 1), now], two.state, clock(27, 9, 1)).cards.count, 1, kind)
        }
    }

    /// Everything comes in one go: the advice stays and what comes only once waits (M4).
    func testTheLeastImportantMakesRoom() {
        let all = ["battery-critical", "advice.planned", "coach-question", "morning-letter", "personal-best", "goal-review", "hint.tour",
                   "hint.whatsNew", "hint.firstSync"].map { MessageStack.Candidate(id: $0, kind: $0, severity: $0 == "battery-critical" ? 3 : 0) }
        var r = run(all, .init(), clock(27, 8))
        XCTAssertEqual(r.cards.count, 5)
        XCTAssertTrue(Set(r.cards.map(\.id)).isSuperset(of: ["battery-critical", "advice.planned", "coach-question"]))
        XCTAssertTrue(Set(r.toInbox).isDisjoint(with: ["advice.planned", "hint.tour", "hint.whatsNew", "hint.firstSync"]))
        // Every one that is on no card waits for a place or lies in the inbox.
        for c in all where !r.cards.contains(where: { $0.id == c.id }) {
            XCTAssertTrue(r.toInbox.contains(c.id) || MessageKinds.traits(c.kind).waits, c.kind)
        }
        for card in r.cards { r.state.markRead(card.stands, now: at(27, 8)) }
        r = run(all, r.state, clock(27, 8, 1))
        XCTAssertTrue(Set(r.cards.map(\.id)).isSuperset(of: ["hint.tour", "hint.whatsNew", "hint.firstSync"]))
    }

    /// Nobody touched the card for a moment: what is new stands in front (S3).
    func testANewOneComesForwardOnceTheCardIsLeftAlone() {
        let news = MessageStack.Candidate(id: "news", kind: "hint.whatsNew")
        let ill = MessageStack.Candidate(id: "ill", kind: "illness", severity: 1)
        let best = MessageStack.Candidate(id: "best", kind: "personal-best")
        let start = run([news], .init(), clock(27, 9))
        XCTAssertEqual(run([news, ill], start.state, clock(27, 10), holding: "news").cards.map(\.id), ["news", "ill"], "under a finger it stays")
        XCTAssertEqual(run([news, ill], start.state, clock(27, 10), holding: "news", quiet: true).cards.map(\.id), ["ill", "news"])
        XCTAssertEqual(run([news, best], start.state, clock(27, 10), holding: "news", quiet: true).cards.map(\.id), ["best", "news"])
        // A time that ran out does not take the card away under the reader's eyes.
        let advice = MessageStack.Candidate(id: "a", kind: "advice.planned")
        let evening = run([advice], .init(), clock(27, 19))
        XCTAssertEqual(run([advice], evening.state, clock(27, 21), holding: "a", quiet: true).cards.map(\.id), ["a"])
    }

    /// Other words, another picture (S4).
    func testThePictureFollowsTheAdvice() {
        func group(_ name: String?) -> String? { MessagePictures.all.first { $0.name == name }?.group }
        let first = run([.init(id: "advice:27", kind: "advice.planned")], .init(), clock(27, 8))
        XCTAssertEqual(group(first.cards[0].picture), "ready")
        let then = run([.init(id: "advice:27", kind: "advice.strainedRecovery")], first.state, clock(27, 9))
        XCTAssertEqual(group(then.cards[0].picture), "rest")
        XCTAssertEqual(run([.init(id: "advice:27", kind: "advice.strainedRecovery")], then.state, clock(27, 10)).cards[0].picture, then.cards[0].picture)
    }

    func testACakeNeverStandsBesideAGoalAboutWeightFoodOrDrinking() {
        func names(_ subject: String?) -> Set<String> {
            Set((0..<400).compactMap { MessagePictures.pick(group: "goal", day: "d\($0)", id: "x", context: pictures, subject: subject) })
        }
        XCTAssertTrue(names("workouts").contains("msg_goal_cake"))
        for subject in ["weightLogs", "weightTarget", "bodyFat", "waist", "calories", "protein", "waterMl", "something new", nil] {
            XCTAssertFalse(names(subject).contains("msg_goal_cake"), subject ?? "unknown")
            XCTAssertFalse(names(subject).isEmpty)
        }
    }

    func testASportOnlyStandsBesideItsOwnSession() {
        func names(_ subject: String?) -> Set<String> {
            Set((0..<400).compactMap { MessagePictures.pick(group: "done", day: "d\($0)", id: "x", context: pictures, subject: subject) })
        }
        XCTAssertTrue(names("swimming").contains("msg_done_pool_edge"))
        for other in ["msg_done_bike_wall", "msg_done_run_f", "msg_done_run_m", "msg_done_hiker"] {
            XCTAssertFalse(names("swimming").contains(other), other)
            XCTAssertFalse(names(nil).contains(other), "nobody said which sport it was")
        }
        XCTAssertTrue(names("cycling").contains("msg_done_bike_wall"))
        XCTAssertFalse(names("rowing").isEmpty, "a sport without a picture takes one that shows none")
    }

    func testStateSurvivesItsJSON() {
        let r = run([.init(id: "a", kind: "advice.planned")], .init(), clock(27, 8))
        XCTAssertEqual(MessageStack.State.decode(r.state.encoded()), r.state)
        XCTAssertEqual(MessageStack.State.decode("broken"), .init())
    }

    // MARK: Pictures

    func testThePictureStaysWithItsMessageAndRestsAfterwards() {
        var state = MessageStack.State()
        var shown: [String] = []
        for day in 27...30 {
            let c = [MessageStack.Candidate(id: "advice:\(day)", kind: "advice.planned")]
            let first = MessageStack.resolve(c, state: state, clock: clock(day, 8), day: "2026-12-\(day)", pictures: pictures)
            var evening = pictures
            evening.hour = 18
            let later = MessageStack.resolve(c, state: first.state, clock: clock(day, 18), day: "2026-12-\(day)", pictures: evening)
            XCTAssertNotNil(first.cards[0].picture)
            XCTAssertEqual(first.cards[0].picture, later.cards[0].picture)
            shown.append(first.cards[0].picture!)
            state = later.state
        }
        XCTAssertEqual(Set(shown).count, 4, "none returns within three days while another is left")
    }

    func testVersionSeasonAndWeatherAreNeverGuessed() {
        func names(_ group: String, _ c: MessagePictures.Context) -> Set<String> {
            Set((0..<400).compactMap { MessagePictures.pick(group: group, day: "d\($0)", id: "x", context: c) })
        }
        var c = pictures
        XCTAssertTrue(names("ready", c).contains("msg_ready_door_f") && names("ready", c).contains("msg_ready_door_m"))
        XCTAssertTrue(names("ready", c).contains("msg_ready_breath_winter"))
        XCTAssertFalse(names("ready", c).contains("msg_ready_lake_summer"))
        c.sex = "female"
        XCTAssertTrue(names("ready", c).contains("msg_ready_door_f"))
        XCTAssertFalse(names("ready", c).contains("msg_ready_door_m"))
        c.region = "AU"
        XCTAssertTrue(names("ready", c).contains("msg_ready_lake_summer"))
        c.region = "BR"
        XCTAssertTrue(names("ready", c).isDisjoint(with: ["msg_ready_lake_summer", "msg_ready_breath_winter"]))
        XCTAssertFalse(names("easy", c).contains("msg_easy_window_rain"))
        c.weather = .rain
        XCTAssertTrue(names("easy", c).contains("msg_easy_window_rain"))
        c.available = []
        XCTAssertNil(MessagePictures.pick(group: "ready", day: "d", id: "x", context: c), "a missing file leaves the card without one")
    }

    func testAWarningHasNoPicture() {
        XCTAssertTrue(MessageKinds.table.values.allSatisfy { $0.warning == 0 || $0.picture == nil })
        // Every group a kind names has pictures.
        let groups = Set(MessagePictures.all.map(\.group))
        XCTAssertTrue(MessageKinds.table.values.compactMap(\.picture).allSatisfy(groups.contains))
    }

    // MARK: The times of 2026-12-29

    /// "Sleep debt has grown", put away at five, leaves the reminder an hour before bed alone.
    func testTheBedtimeReminderComesThoughTheDebtWasRead() {
        let debt = MessageStack.Candidate(id: "debt", kind: "sleep-debt", at: at(27, 7))
        for kind in ["sleepCatchUp", "bedtimeTarget"] {
            let bed = MessageStack.Candidate(id: "bed", kind: kind)
            var r = run([debt, bed], .init(), clock(27, 17, 5))
            XCTAssertEqual(r.cards.map(\.id), ["debt"])
            r.state.markRead(r.cards[0].stands, now: at(27, 17, 5))
            XCTAssertTrue(run([debt, bed], r.state, clock(27, 21)).cards.isEmpty)
            r = run([debt, bed], r.state, clock(27, 22, 1))
            XCTAssertEqual(r.cards.map(\.id), ["bed"], kind)
            // Read once the hour has begun, nothing about the bed follows in other words.
            r.state.markRead(r.cards[0].stands, now: at(27, 22, 5))
            XCTAssertTrue(run([debt, bed, .init(id: "other", kind: "bedtimeTarget")], r.state, clock(27, 22, 10)).cards.isEmpty)
        }
        // Not read, both are one card.
        XCTAssertEqual(run([debt, .init(id: "bed", kind: "sleepCatchUp")], .init(), clock(27, 22, 1)).cards.count, 1)
    }

    /// The morning ends five hours after getting up and never before noon.
    func testTheMorningFollowsTheWearer() {
        func shown(wake: Int, came: Int, _ hour: Int, _ minute: Int = 0) -> Bool {
            let c = MessageStack.Clock(now: at(27, hour, minute), calendar: calendar, bedtimeMinute: 23 * 60, wakeMinute: wake)
            return ["morningTalk", "morning-letter", "backOnFeet"].allSatisfy {
                run([.init(id: $0, kind: $0, at: at(27, came))], .init(), c).cards.count == 1
            }
        }
        XCTAssertTrue(shown(wake: 7 * 60, came: 7, 11, 59))
        XCTAssertFalse(shown(wake: 7 * 60, came: 7, 12, 1))
        XCTAssertTrue(shown(wake: 5 * 60, came: 5, 11, 59), "an early riser keeps the whole morning")
        XCTAssertTrue(shown(wake: 11 * 60, came: 11, 15, 59))
        XCTAssertFalse(shown(wake: 11 * 60, came: 11, 16, 1))
        XCTAssertTrue(shown(wake: 16 * 60, came: 16, 20, 59), "after a night shift")
    }
}
