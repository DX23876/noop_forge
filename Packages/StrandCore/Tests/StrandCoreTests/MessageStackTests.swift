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
                     holding: String? = nil) -> MessageStack.Result {
        MessageStack.resolve(c, state: state, clock: clock, day: "2026-12-27", pictures: pictures, holding: holding)
    }

    func testWarningsFirstThenTheNewestThenTheArrivalOrder() {
        // The first opening of the morning: everything comes in one go.
        let morning: [MessageStack.Candidate] = [
            .init(id: "tour", kind: "hint.tour"), .init(id: "letter", kind: "morning-letter", at: at(27, 7)),
            .init(id: "q", kind: "coach-question"), .init(id: "advice", kind: "advice.planned"),
            .init(id: "strap", kind: "hint.strapSync", severity: 1), .init(id: "ill", kind: "illness", severity: 1),
        ]
        var r = run(morning, .init(), clock(27, 8))
        XCTAssertEqual(r.cards.map(\.id), ["ill", "strap", "advice", "q", "tour"], "the letter is the sixth and the oldest")
        XCTAssertEqual(r.toInbox, ["letter"])
        // A new one at noon goes on top, under the warnings.
        r = run(morning + [.init(id: "best", kind: "personal-best")], r.state, clock(27, 12))
        XCTAssertEqual(r.cards.prefix(3).map(\.id), ["ill", "strap", "best"])
        XCTAssertEqual(r.cards.count, 5)
        XCTAssertFalse(r.toInbox.contains("letter"), "named once")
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
        XCTAssertEqual(r.cards.map(\.id), ["sync", "a"])
        XCTAssertEqual(Set(r.cards[1].stands), ["a", "m"])
        r.state.markRead(r.cards[1].stands, now: at(27, 9))
        XCTAssertEqual(run([.init(id: "m", kind: "trainingAdvice")], r.state, clock(27, 10)).cards.count, 0)
    }

    func testAWarningIsNeverPushedOut() {
        let warnings = (0..<7).map { MessageStack.Candidate(id: "w\($0)", kind: $0 == 0 ? "illness" : "night-missing", severity: 1) }
        let r = run([.init(id: "x", kind: "hint.tour")] + warnings, .init(), clock(27, 9))
        XCTAssertEqual(r.cards.filter(\.warning).count, 2, "one matter, one card")
        XCTAssertTrue(r.toInbox.isEmpty)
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
}
