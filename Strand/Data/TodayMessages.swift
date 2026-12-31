import Foundation
import StrandAnalytics
import StrandCore

/// Today's one message card ("Voice", owner 2026-12-26), for both phones: everything that speaks to the wearer stands in
/// it and nowhere else on Today. This puts together what the phone found (hints, the advice of the day, the state of the
/// day, Momentum), what waits unread in the inbox (letters, warnings, goals) and what is new in the app; the order, the
/// times and the pictures are `MessageStack`'s, the words around a message are written here.
///
/// Read, by a swipe or by opening it, is read: it leaves the card and stands in the inbox until the wearer deletes it
/// there. The advice stands in the inbox from the start, once a day and without a number on the bell.
///
/// Analysis migration required: no. Presentation of messages other parts already make.
enum TodayMessages {
    /// The one button a card may carry.
    enum Action: String, Codable, Sendable {
        /// The illness hint does not fit: put away for today and remembered.
        case doesntFit
        /// The list of what to try when the strap does not connect (`StrapHelpPage`).
        case connectionHelp
        /// What the phone's Bluetooth needs.
        case radio
        /// The page about a strap whose firmware holds its history back.
        case lockedHelp
        /// The night's detected wake time is right.
        case confirmWake
        /// A question: opens the place where it is answered.
        case answer
        /// Takes the coach's suggestion for today.
        case accept

        var title: String {
            switch self {
            case .doesntFit: return IllnessHintText.doesntFit
            case .connectionHelp, .radio, .lockedHelp: return String(localized: "What you can do")
            case .confirmWake: return String(localized: "Wake time is right")
            case .answer: return String(localized: "Answer")
            case .accept: return String(localized: "Accept")
            }
        }
    }

    /// One thing the phone found that has something to say.
    struct Item: Codable, Equatable, Sendable {
        var id: String
        /// A kind of `MessageKinds`.
        var kind: String
        var title: String
        var body: String = ""
        var severity: Double = 0
        var action: Action?
        /// The button's own words, where the action alone does not say them.
        var actionTitle: String?
        /// Where a tap leads when the kind alone does not say it.
        var page: String?
        /// The topic of `TimelineFeed` it can be heard less often under.
        var topic: String?
        /// What stands at the foot in place of the time ("Step 2 of 4").
        var foot: String?
        /// The logical day it is about, for what is read once for a day: it is not said on a later one.
        var day: String?
        /// The sport of the session it is about (`PlannedDay.Family`), for its picture.
        var subject: String?
    }

    /// The days the parts of Today were read for. In the morning they still hold yesterday, and under today's name that
    /// would be said, posted and counted as said.
    struct ReadFor: Codable, Equatable, Sendable {
        var page: String?
        var advice: String?
        var momentum: String?
        /// The advice was waited for long enough: it can stay away for good.
        var waited: Bool?

        /// The first look of a day waits for its page and, for a moment, for its advice.
        func waits(day: String) -> Bool { (page ?? "") < day || (waited != true && (advice ?? "") < day) }
    }

    /// The day something is said for that was read for `read`, never a later one than today. The training guidance goes
    /// by the calendar, so after midnight it is a day ahead.
    static func day(read: String?, now: Date = Date()) -> String { min(read ?? "", LogicalDay.key(now)) }

    /// One card, ready to draw.
    struct Card: Codable, Equatable, Identifiable, Sendable {
        var id: String
        var kind: String
        var title: String
        var body: String
        /// "charge", "effort", "rest", "coach", "strap" or "none".
        var speaker: String
        var warning: Bool
        var picture: String?
        var page: String?
        var action: Action?
        var actionTitle: String?
        /// Since when, as the foot of the card says it: "8:10", or the day before the time.
        var time: String
        /// "2 more", nil for the last one.
        var more: String?
        /// What a screen reader reads first: "Message 1 of 3".
        var position: String
        /// Opens as a letter.
        var letter: Bool
        /// A tap leads somewhere: to its page, or for a message of the inbox to where the inbox sends it.
        var opens: Bool
        /// Its id in the inbox, when it stands there and a tap opens it as the inbox does. Nil for one with a page of its
        /// own on the card: the inbox could only show the same sentence again.
        var inbox: String?
        /// Every word is shown, however long: a warning, and what a tap does not open anywhere.
        var full: Bool
        /// Every message it stands for (`MessageStack.Card.stands`).
        var stands: [String]
        var topic: String?
        /// The figure says it where one was chosen (`MessageKinds.figureSays`).
        var spoken: Bool
    }

    struct Result: Equatable, Sendable {
        var cards: [Card]
        var inbox: AppMessageInbox
        var state: MessageStack.State
    }

    /// The words the card needs beside a message, in one place so both phones say the same.
    struct Words: Codable, Equatable, Sendable {
        var warning = String(localized: "Warning")
        var done = String(localized: "Done")
        var next = String(localized: "Next")
        var open = String(localized: "Open")
        var undo = String(localized: "Undo")
        var lessOften = String(localized: "Less often")
        var turnOff = String(localized: "Turn this kind off")
        var moved = String(localized: "In your inbox")
    }

    // MARK: What the phone found

    /// The advice of the day (`TrainingGuidanceText`): one message a day, whatever words it comes in. `words` are the
    /// coach's own for this advice.
    ///
    /// `nightMeasured`: the page holds last night's own Recovery. An advice that says no night was measured is then from
    /// before the night came in; it waits for the next reading instead of standing beside "last night measured".
    static func advice(state: String, reason: String, headline: String, reasonText: String, coach: String?, day: String,
                       saysItAll: Bool, nightMeasured: Bool = false, notes: [String] = []) -> Item? {
        // "Rest today and have it checked" is a message of its own and decided first: it speaks before the night is in, after
        // a session of the day and whatever became of the advice before.
        let safety = reason == AdviceReason.safety.rawValue
        // While the night is not in, the night itself is the message (`state.nightPending`).
        guard safety || state != AdviceState.waitingForNight.rawValue else { return nil }
        if nightMeasured, reason == AdviceReason.noNight.rawValue { return nil }
        let done = !safety && state == AdviceState.done.rawValue
        let kind = done ? "advice.done" : "advice." + reason
        let why = coach.map(plain) ?? (saysItAll ? "" : reasonText)
        let title = done ? String(localized: "Done for today") : headline
        return Item(id: MessageStack.daily(done ? "advice-done" : safety ? "advice-safety" : "advice", day: day), kind: kind, title: title,
                    // The coach's note of the morning stands nowhere else on Today, so it stays when the day is done.
                    body: done ? coach.map(plain) ?? TodayStateLineText.parts(TrainingGuidanceText.doneLine).body : ([why] + notes).filter { !$0.isEmpty }.joined(separator: " "),
                    page: coach == nil ? "advice" : "adviceCoach", day: day)
    }

    /// `basis` is what the advice stands on (`TrainingGuidanceText.basisLine`).
    static func advice(_ a: MorningAdviceReading, coach: String?, basis: String?, day: String, nightMeasured: Bool = false) -> Item? {
        advice(state: a.state.rawValue, reason: a.reason.rawValue,
               headline: TrainingGuidanceText.headline(a), reasonText: TrainingGuidanceText.reason(a), coach: coach, day: day,
               saysItAll: TrainingGuidanceText.saysItAll(a), nightMeasured: nightMeasured,
               notes: (a.ateTooLittle ? [TrainingGuidanceText.ateTooLittle] : []) + [basis].compactMap { $0 })
    }

    /// A row of the Momentum feed. Nil for one that another message says better. `answerKey`: the row's own, which for a
    /// workout names the session's start and sport.
    static func momentum(kind: String, tone: String, headline: String, detail: String, actionLine: String?,
                         asks: Bool, topic: String?, answerKey: String? = nil, day: String) -> Item? {
        // The strap's own warnings and the state of the day say these.
        guard kind != "statusOverride" else { return nil }
        let reached = kind == "stepGoal" && tone == "positive"
        let sport = kind == MomentumKind.workoutMoment.rawValue
            ? answerKey?.split(separator: ":", maxSplits: 1).dropFirst().first.map(String.init) : nil
        return Item(id: MessageStack.daily("momentum-" + kind + (reached ? "-reached" : ""), day: day),
                    kind: reached ? "stepGoalReached" : kind, title: headline,
                    body: [detail, actionLine ?? ""].filter { !$0.isEmpty }.joined(separator: " "),
                    severity: tone == "critical" ? 2 : tone == "caution" ? 1 : 0,
                    action: asks ? .answer : nil, topic: topic, day: day,
                    subject: sport.map { SessionMeasures.family(sport: $0).rawValue })
    }

    /// Whether a Momentum row speaks on the card. With the Momentum tile on the board the tile is their place (owner
    /// 2026-12-07) and the card keeps what is a warning or the advice of the day; the tile leaves those out
    /// (`onTile`), so no row stands twice.
    static func onCard(momentum kind: String, tileOnBoard: Bool) -> Bool {
        guard tileOnBoard else { return true }
        let traits = MessageKinds.traits(kind)
        return traits.warning > 0 || traits.matter == "advice" || kind == "calibrating"
    }

    static func onTile(momentum kind: String) -> Bool { !onCard(momentum: kind, tileOnBoard: true) }

    /// What the state of the day says (`TodayStateLineText.read`).
    static func state(_ m: TodayStateLineText.Message, day: String) -> Item {
        Item(id: MessageStack.daily(m.kind, day: day), kind: m.kind, title: m.title, body: m.body,
             action: m.kind == "state.nightPending" ? .confirmWake : nil, day: day)
    }

    /// The illness hint. More signals than before are "worse", so one put away speaks again.
    static func illness(title: String, signals: [String], note: String, day: String) -> Item {
        Item(id: MessageStack.daily("illness-hint", day: day), kind: "illness", title: title,
             body: signals.isEmpty ? note : list(signals), severity: Double(1 + signals.count), action: .doesntFit)
    }

    /// The strap's warning (`StrapSyncHealth`).
    static func strapWarning(_ w: StrapSyncWarning, day: String, host: StrapRadioText.Host = .current) -> Item {
        let radio = w.radio.flatMap { StrapRadioText.words($0, host: host) }
        let action: Action? = w.radio != nil ? (radio?.button == nil ? nil : .radio) : w.cause == .locked ? .lockedHelp : .connectionHelp
        return Item(id: MessageStack.daily("strap-sync", day: day), kind: w.cause == .locked ? "hint.strapLocked" : "hint.strapSync",
                    title: StrapSyncWarningText.title(w, host: host), body: StrapSyncWarningText.detail(w, host: host), severity: w.urgent ? 2 : 1, action: action,
                    actionTitle: radio?.button)
    }

    /// A text that says one thing in several sentences: its first one leads.
    static func said(_ text: String, id: String, kind: String, page: String? = nil) -> Item {
        let (title, body) = TodayStateLineText.parts(text)
        return Item(id: id, kind: kind, title: title, body: body, page: page)
    }

    /// Where something that stood on Today is now, for people who used the app before.
    static func moved(_ defaults: UserDefaults = .standard) -> Item? {
        MovedNotes.waiting(.today, defaults).map { said(FinishSetupList.text($0), id: "moved:" + $0.rawValue, kind: "hint.moved") }
    }

    /// The step the tour is at, with "Step 2 of 4" at its foot. A place it leads to is a page both shells know as
    /// "help:<HelpTarget>".
    static func tour(_ topic: HelpTopic, coachAvailable: Bool) -> Item {
        let target = topic.target.flatMap { $0 == .today ? nil : $0 }
        return Item(id: "tour:" + topic.rawValue, kind: "hint.tour", title: topic.title, body: topic.body,
                    page: target.map { "help:" + $0.rawValue }, foot: HelpTour.progress(of: topic, coachAvailable: coachAvailable))
    }

    /// What Forge is doing in the first week (`FirstWeekLine`), a new line each day; the look back at its end is one
    /// message for all of its days.
    static func firstWeek(_ text: String, recap: Bool, day: String) -> Item {
        var item = said(text, id: recap ? "firstWeekRecap" : MessageStack.daily("firstWeek", day: day), kind: "hint.firstWeek")
        item.day = day
        return item
    }

    /// The strap's first history download, or a longer backlog later on; its percent moves while it stands there.
    /// `more` is up to when the history has arrived. `later` is the day of a download after the first week, which is a
    /// message of its own: having read the first one must not silence it.
    static func firstSync(_ text: String, more: String? = nil, later day: String? = nil) -> Item {
        let head = TodayStateLineText.parts(text)
        return Item(id: day.map { MessageStack.daily("catchUp", day: $0) } ?? "firstSync", kind: "hint.firstSync", title: head.title,
                    body: [more, head.body].compactMap { $0 }.joined(separator: "\n"))
    }

    static func weighIn(day: String) -> Item {
        Item(id: "weighIn:" + day.prefix(7), kind: "hint.weighIn", title: String(localized: "No weigh-in for a week"),
             body: String(localized: "Your weight goal needs one now and then."))
    }

    /// The coach's suggestion for today waits for an answer.
    static func proposal(id: String, sport: String) -> Item {
        Item(id: "proposal:" + id, kind: "hint.proposal", title: String(localized: "A suggestion waits for your answer"),
             body: sport, action: .accept)
    }

    /// The trip's plan, on a day of it.
    static func jetLag(line: String, today: String, day: String) -> Item {
        Item(id: MessageStack.daily("jetLag", day: day), kind: "hint.jetLag", title: String(localized: "Time zone change"),
             body: line + " " + today, day: day)
    }

    static func finishSetup(progress: String) -> Item {
        Item(id: "finishSetup", kind: "hint.finishSetup", title: FinishSetupList.title, body: progress)
    }

    /// Records from before the strap was paired; the answer is given on the Devices page.
    static func olderRecords(id: String, title: String, detail: String) -> Item {
        Item(id: "olderRecords:" + id, kind: "hint.olderRecords", title: title, body: detail)
    }

    /// A note about a new version, unread in the inbox's own list.
    static func whatsNew(id: String, title: String, body: String) -> Item {
        Item(id: "whatsNew:" + id, kind: "hint.whatsNew", title: title, body: body)
    }

    // MARK: The stack

    /// The cards to show now, with the inbox and the state as they are to be kept. `facts` are asked first: a warning whose
    /// cause is gone leaves the card and stays in the inbox as something that was. `quiet`: nobody touched the card for a
    /// moment, so a new message may come to the front, and only a warning with `reading` (`MessageStack.resolve`). Before the
    /// parts of today are read (`readFor`) there is no card, and nothing is posted or counted as said.
    static func settle(_ found: [Item], inbox old: AppMessageInbox, state: MessageStack.State, now: Date = Date(),
                       bedtimeMinute: Int? = nil, wakeMinute: Int? = nil, pictures: MessagePictures.Context, holding: String? = nil, quiet: Bool = false,
                       reading: Bool = false, readFor: ReadFor? = nil, facts: AppMessageFacts = .init(),
                       calendar: Calendar = .current) -> Result {
        let ts = Int(now.timeIntervalSince1970)
        let day = LogicalDay.key(now)
        if readFor?.waits(day: day) == true { return Result(cards: [], inbox: old, state: state) }
        let items = found.filter { ($0.day ?? day) >= day }
        var inbox = old
        inbox.ask(facts, now: ts)
        var byID: [String: (item: Item, message: AppMessage?)] = [:]
        var candidates: [MessageStack.Candidate] = []
        let listed = inbox.messages.filter { $0.expiresAt > ts }
        for item in items where byID[item.id] == nil {
            // Read or deleted in the inbox is read here; the illness hint and its notification are one message.
            let there = listed.filter { m in
                m.id == item.id || (item.kind == "illness" && m.kind == .illness && LogicalDay.key(at: m.createdAt) == day)
            }
            byID[item.id] = (item, nil)
            candidates.append(.init(id: item.id, kind: item.kind, severity: item.severity,
                                    read: there.contains { $0.isRead || $0.dismissedAt != nil }, subject: item.subject))
        }
        for m in inbox.visible(now: ts) where m.kind != .dailyAdvice && m.kind != .todayNote && m.over != true && byID[m.id] == nil {
            byID[m.id] = (Item(id: m.id, kind: m.kind.rawValue, title: m.shownTitle, body: m.shownBody,
                               action: m.kind == .coachQuestion ? .answer : nil), m)
            candidates.append(.init(id: m.id, kind: m.kind.rawValue, at: m.createdAt,
                                    severity: MessageKinds.traits(m.kind.rawValue).severity, read: m.isRead,
                                    fresh: !m.isRead && m.quiet != true, subject: subject(m)))
        }
        // The day's advice does not stand unread beside "rest and have it checked".
        if items.contains(where: { $0.kind == MessageKinds.safety }) {
            inbox.messages.removeAll { $0.id == MessageStack.daily("advice", day: day) && !$0.isRead }
        }
        // What nobody says any more was: unread, but not new. The night that was waited for is in, so its question goes.
        for m in inbox.messages where m.kind == .dailyAdvice || m.kind == .todayNote {
            let said = byID[m.id] != nil
            if !said, m.id.hasPrefix(nightPending) { inbox.messages.removeAll { $0.id == m.id } }
            else { inbox.setOver(m.id, !said) }
        }
        let clock = MessageStack.Clock(now: ts, calendar: calendar, bedtimeMinute: bedtimeMinute ?? 23 * 60,
                                       wakeMinute: wakeMinute ?? 7 * 60)
        let resolved = MessageStack.resolve(candidates, state: state, clock: clock, day: day, pictures: pictures,
                                            holding: holding, quiet: quiet, reading: reading)

        for id in resolved.toInbox {
            guard let entry = byID[id] else { continue }
            if entry.message != nil { inbox.setQuiet(id) } else { post(entry.item, into: &inbox, picture: resolved.state.entries[id]?.picture, now: ts) }
        }
        let count = resolved.cards.count
        let cards = resolved.cards.enumerated().compactMap { i, c -> Card? in
            guard let (item, message) = byID[c.id] else { return nil }
            let page = item.page ?? c.page
            // It stands in the inbox from the moment it speaks, without a number: whatever ends by itself was not lost. A
            // matter that has a message of its own there gets no note beside it.
            if message == nil {
                if c.stands.contains(where: { byID[$0]?.message != nil }) {
                    inbox.messages.removeAll { $0.id == item.id && $0.kind == .todayNote }
                } else {
                    post(item, into: &inbox, picture: c.picture, now: ts)
                }
            }
            // The inbox itself has no page for it, so the card's own is where it leads, here and there.
            let leads = page != nil && message.map { !$0.kind.isLetter && NotificationRoute.page(message: $0.kind, lettersOn: true) == .updates } ?? false
            if message != nil { inbox.setLook(c.id, picture: c.picture, page: leads ? page : nil) }
            let rest = count - i - 1
            return Card(id: c.id, kind: c.kind, title: item.title, body: item.body, speaker: c.speaker.rawValue, warning: c.warning,
                        picture: c.picture, page: page, action: item.action, actionTitle: item.action.map { item.actionTitle ?? $0.title },
                        time: item.foot ?? time(c.since, now: now, calendar: calendar), more: rest > 0 ? String(localized: "\(rest) more") : nil,
                        position: String(localized: "Message \(i + 1) of \(count)"), letter: message?.kind.isLetter ?? false,
                        opens: page != nil || message != nil,
                        inbox: leads ? nil : message?.id, full: c.warning || (page == nil && message == nil), stands: c.stands,
                        topic: item.topic, spoken: MessageKinds.figureSays(c.kind, warning: c.warning))
        }
        return Result(cards: cards, inbox: inbox, state: resolved.state)
    }

    /// The card was swiped away, ticked off or opened.
    static func read(_ card: Card, inbox: inout AppMessageInbox, state: inout MessageStack.State, now: Date = Date()) {
        let ts = Int(now.timeIntervalSince1970)
        state.markRead(card.stands, now: ts)
        var there = false
        for id in card.stands where inbox.messages.contains(where: { $0.id == id }) {
            inbox.readOnToday(id, now: ts)
            there = true
        }
        // One matter stands in the inbox once: when a message of its own is there, no note beside it.
        guard !there, keeps(card.kind) else { return }
        post(Item(id: card.id, kind: card.kind, title: card.title, body: card.body, page: card.page), into: &inbox,
             picture: card.picture, now: ts)
        inbox.readOnToday(card.id, now: ts)
    }

    /// "Undo" after a swipe.
    static func unread(_ card: Card, inbox: inout AppMessageInbox, state: inout MessageStack.State) {
        state.markUnread(card.stands)
        for id in card.stands { inbox.markUnread(id) }
    }

    /// Whether the message of the inbox carries "Wake time is right": the night is still waited for, read or not.
    static func asksWake(_ m: AppMessage, now: Date = Date()) -> Bool {
        m.id == nightPending + LogicalDay.key(now) && m.over != true
    }

    /// The question about the night was answered, wherever that was.
    static func wakeConfirmed(inbox: inout AppMessageInbox) { inbox.messages.removeAll { $0.id.hasPrefix(nightPending) } }

    private static let nightPending = "state.nightPending:"

    /// What the goal of a message measures, from the end of its id (`GoalEventPlan`).
    private static func subject(_ m: AppMessage) -> String? {
        guard m.kind == .goalAchieved || m.kind == .goalMilestone else { return nil }
        return m.id.split(separator: ":").last.map(String.init)
    }

    /// What has a place of its own that shows it as long as it holds: nothing to keep in the inbox.
    private static func keeps(_ kind: String) -> Bool {
        !["hint.tour", "hint.firstSync", "hint.whatsNew", "hint.proposal"].contains(kind)
    }

    private static func post(_ item: Item, into inbox: inout AppMessageInbox, picture: String?, now: Int) {
        guard keeps(item.kind) else { return }
        let kind: AppMessageKind = item.kind.hasPrefix("advice.") ? .dailyAdvice : .todayNote
        if let there = inbox.messages.first(where: { $0.id == item.id }), there.title == item.title, there.body == item.body {
            if there.picture == nil, picture != nil { inbox.setLook(item.id, picture: picture, page: nil) }
            return
        }
        inbox.upsert(kind: kind, id: item.id, title: item.title, body: item.body, now: now)
        inbox.setLook(item.id, picture: picture, page: item.page ?? MessageKinds.traits(item.kind).page)
    }

    // MARK: Words

    static func time(_ since: Int, now: Date, calendar: Calendar = .current) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(since))
        let clock = AppClock.hourMinute(date)
        guard !calendar.isDate(date, inSameDayAs: now) else { return clock }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Yesterday") + " " + clock
        }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale))
    }

    /// "Skin temperature above your usual, resting heart rate 6 beats above your usual."
    private static func list(_ lines: [String]) -> String { lines.joined(separator: ". ") + "." }

    /// The coach's words without their marks and on one line: the card has no room for a list.
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "**", with: "").split(whereSeparator: \.isNewline).map { line in
            line.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: #"^(?:[-*+•]|\d+[.)])\s+"#, with: "", options: .regularExpression)
        }.filter { !$0.isEmpty }.joined(separator: " ")
    }
}

private extension LogicalDay {
    static func key(at ts: Int) -> String { key(Date(timeIntervalSince1970: TimeInterval(ts))) }
}
