#if os(iOS)
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import Combine
import StrandDesign
import StrandAnalytics
import StrandCore
import WhoopStore

/// Keeps Today's one message card (`TodayMessages`): takes what the page and the app found, stores what was read, and
/// lets nothing new slide in under a finger.
@MainActor
final class ForgeMessageCentre: ObservableObject {
    @Published private(set) var cards: [TodayMessages.Card] = []
    /// The card just put away, while "Undo" stands there.
    @Published private(set) var undoing: TodayMessages.Card?
    /// A finger is on the page, the card is being moved, or a screen reader reads it: it stays as it is, and letting go
    /// asks again.
    private var holds: Set<Hold> = []
    enum Hold { case finger, swipe, reader }
    private var held: Bool { !holds.isEmpty }
    /// Nobody walks in under a finger.
    var isTouched: Bool { !holds.isSubset(of: [.reader]) }
    /// What the figure says by itself, on a day without a message (`TodayFigure`). It never enters the inbox or the order.
    private var own: TodayMessages.Card?
    let words = TodayMessages.Words()

    private var state = MessageStack.State.decode(UserDefaults.standard.string(forKey: MessageStack.stateKey))
    private var items: [TodayMessages.Item] = []
    private var readFor = TodayMessages.ReadFor()
    /// What the strap and the body say, asked again each time the cards are laid.
    private var facts: () -> AppMessageFacts = { .init() }
    private var bedtimeMinute: Int?
    private var wakeMinute: Int?
    private var touched = Date.distantPast
    private var waiting: Task<Void, Never>?
    private var undoTimer: Task<Void, Never>?

    /// How long the card has to be left alone before a new one may come, and while a screen reader reads it a warning.
    private static let quiet: TimeInterval = 2
    private static let reading: TimeInterval = 8

    var nudged: Bool { state.nudged == true }

    func markNudged() {
        state.nudged = true
        keepState()
    }

    /// `ahead`: how long it goes on, for a menu that is open and says nothing when it closes.
    func touch(ahead: TimeInterval = 0) { touched = Date().addingTimeInterval(ahead) }

    func hold(_ what: Hold, _ on: Bool) {
        guard on != holds.contains(what) else { return }
        if on { holds.insert(what) } else { holds.remove(what) }
        if what != .reader || on { touched = max(touched, Date()) }
        if !held, !cards.isEmpty { settle() }
    }

    func take(_ items: [TodayMessages.Item], readFor: TodayMessages.ReadFor, facts: @escaping () -> AppMessageFacts, bedtimeMinute: Int?,
              wakeMinute: Int?) {
        self.items = items
        self.readFor = readFor
        self.facts = facts
        self.bedtimeMinute = bedtimeMinute
        self.wakeMinute = wakeMinute
        settle()
    }

    /// The figure's own sentence for the empty place, or nil.
    func speak(_ card: TodayMessages.Card?) {
        guard card != own else { return }
        own = card
        if !held { settle() }
    }

    /// Today is opened again: the order starts anew, and what was in front keeps no place.
    func reopened() { settle(fresh: true) }

    /// Reads everything again, at once when the card was left alone for a moment, else as soon as it was. Then whatever
    /// is new stands in front, a warning before it.
    func settle(fresh: Bool = false) {
        waiting?.cancel()
        if cards.isEmpty || fresh {
            show(holding: nil)
            return
        }
        // Letting go, or the end of "Undo", asks again: nothing is waited for in between. Under a screen reader the card
        // stays too, but a warning does not wait until it is put away.
        guard holds.isSubset(of: [.reader]), undoing == nil else { return }
        let reading = held
        let rest = (reading ? Self.reading : Self.quiet) - Date().timeIntervalSince(touched)
        guard rest <= 0 else {
            waiting = Task { [weak self] in
                try? await Task.sleep(for: .seconds(rest + 0.05))
                if !Task.isCancelled { self?.settle() }
            }
            return
        }
        let front = cards.first?.id
        show(holding: front, quiet: true, reading: reading)
        if UIAccessibility.isVoiceOverRunning, let card = cards.first, card.warning, card.id != front {
            UIAccessibility.post(notification: .announcement, argument: spoken(card))
        }
    }

    /// What a screen reader says of a card.
    func spoken(_ card: TodayMessages.Card) -> String {
        [card.position, card.warning ? words.warning : "", card.title, card.body, card.time]
            .filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private func show(holding: String?, quiet: Bool = false, reading: Bool = false) {
        let now = Date()
        let parts = Calendar.current.dateComponents([.hour, .month], from: now)
        let context = MessagePictures.Context(hour: parts.hour ?? 12, month: parts.month ?? 1,
                                              region: Locale.current.region?.identifier, sex: Self.sex,
                                              available: ForgeMessagePictures.available)
        // First on its own, so the notification of what no longer holds goes with it.
        let facts = facts()
        UpdateStore.shared.ask(facts)
        let r = TodayMessages.settle(items, inbox: UpdateStore.shared.messageInbox, state: state, now: now,
                                     bedtimeMinute: bedtimeMinute, wakeMinute: wakeMinute, pictures: context, holding: holding, quiet: quiet,
                                     reading: reading, readFor: readFor, facts: facts)
        if r.state != state {
            state = r.state
            keepState()
        }
        UpdateStore.shared.keep(r.inbox)
        let next = r.cards.isEmpty && undoing == nil ? own.map { [$0] } ?? [] : r.cards
        if next != cards { withAnimation(UIAccessibility.isReduceMotionEnabled ? .easeInOut(duration: 0.2) : .snappy) { cards = next } }
    }

    /// Put away or opened. With `undo`, "Undo" stands in the next card for a few seconds.
    func read(_ card: TodayMessages.Card, undo: Bool) {
        touch()
        if card.isFigure {
            own = nil
            cards.removeAll { $0.id == card.id }
            settle()
            return
        }
        var inbox = UpdateStore.shared.messageInbox
        TodayMessages.read(card, inbox: &inbox, state: &state)
        keepState()
        UpdateStore.shared.keep(inbox)
        note(card, read: true)
        cards.removeAll { $0.id == card.id }
        undoTimer?.cancel()
        undoing = undo ? card : nil
        show(holding: cards.first?.id)
        guard undo else {
            settle()
            return
        }
        undoTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(UndoDelete.duration(screenReader: UIAccessibility.isVoiceOverRunning)))
            guard !Task.isCancelled, let self else { return }
            withAnimation(.snappy(duration: 0.35)) { self.undoing = nil }
            self.settle()
        }
    }

    func undo() {
        guard let card = undoing else { return }
        undoTimer?.cancel()
        touch()
        var inbox = UpdateStore.shared.messageInbox
        TodayMessages.unread(card, inbox: &inbox, state: &state)
        keepState()
        UpdateStore.shared.keep(inbox)
        note(card, read: false)
        undoing = nil
        show(holding: card.id)
        settle()
    }

    /// What keeps its own mark of having been read.
    private func note(_ card: TodayMessages.Card, read: Bool) {
        let what = card.id.split(separator: ":", maxSplits: 1).last.map(String.init) ?? ""
        switch card.kind {
        case "hint.whatsNew":
            if let id = UUID(uuidString: what) { read ? UpdateStore.shared.markRead(id) : UpdateStore.shared.markUnread(id) }
        case "hint.tour":
            // A step put away is a step done, so the next one can come.
            if let topic = HelpTopic(rawValue: what) {
                read ? HelpTour.mark(topic, coachAvailable: CoachFeaturePrefs.isEnabled) : HelpTour.unmark(topic)
            }
        default: break
        }
    }

    private func keepState() { UserDefaults.standard.set(state.encoded(), forKey: MessageStack.stateKey) }

    /// Only what the wearer entered: `ProfileStore.sex` answers "male" for somebody who never said.
    private static var sex: String? { UserDefaults.standard.string(forKey: "profile.sex") }
}

extension TodayMessages.Card {
    /// What the figure says by itself.
    var isFigure: Bool { kind == Figure.kind }

    static func figure(_ sentence: String, by name: String, id: String) -> TodayMessages.Card {
        .init(id: id, kind: Figure.kind, title: sentence, body: "", speaker: "none", warning: false, picture: nil, page: nil, action: nil,
              actionTitle: nil, time: name, more: nil, position: "", letter: false, opens: false, inbox: nil, full: true, stands: [], topic: nil, spoken: true)
    }
}

/// The pictures of the messages this app carries, looked for once and off the main thread.
enum ForgeMessagePictures {
    @MainActor private(set) static var available: Set<String> = []

    @MainActor static func find() async {
        guard available.isEmpty else { return }
        available = await Task.detached(priority: .utility) {
            Set(MessagePictures.all.map(\.name).filter { UIImage(named: $0) != nil })
        }.value
    }
}

/// Where the tips of the cards point: the middle of each ring as a share of the card's width, and the ring's colour. A
/// score that is not there has none, and its messages then have no tip.
struct ForgeMessageRings: Equatable {
    struct Ring: Equatable {
        var place: CGFloat
        var tint: Color
    }
    var charge: Ring?
    var effort: Ring?
    var rest: Ring?

    func ring(_ speaker: String) -> Ring? {
        switch speaker {
        case "charge": return charge
        case "effort": return effort
        case "rest": return rest
        default: return nil
        }
    }
}

/// Today's one message card with what the app itself has to say beside `found`, the page's own part. A leaf of its own,
/// so a tick of the strap or a change in the inbox never builds the page again.
struct ForgeTodayMessages: View {
    @FollowsSettings("moved.2026-12.seen", "moved.2026-12.usedBefore", FirstWeekLine.startDayKey) private var followed
    let found: [TodayMessages.Item]
    let bedtimeMinute: Int?
    /// When the wearer got up today: the morning's messages count from here.
    let wakeMinute: Int?
    /// The page has read its day; before that nothing is said.
    let ready: Bool
    /// The days the page, the advice and Momentum were read for: what belongs to an earlier one is not said today.
    let readFor: TodayMessages.ReadFor
    let rings: ForgeMessageRings
    let open: (TodayMessages.Card) -> Void
    let act: (TodayMessages.Card) -> Void
    /// A new day began while the page stood there: it is to be read again.
    let newDay: () -> Void

    @StateObject private var centre = ForgeMessageCentre()
    @ObservedObject private var figure = TodayFigure.shared
    @UnobservedAppModel private var model: AppModel
    @WatchedRepository(.refresh, .guidance) private var repo: Repository
    @WatchedStrap(.history) private var live: LiveState
    @ObservedObject private var updates = UpdateStore.shared
    @ObservedObject private var clock = ForgeStrapClock.shared
    @ObservedObject private var older = OlderStrapRecordsModel.shared
    @ObservedObject private var setup = FinishSetupProgress.shared
    @AppStorage(TodayIllnessHint.dismissedDayKey) private var illnessDismissed = ""
    @AppStorage(HelpTour.activeKey) private var tourActive = false
    @AppStorage(HelpTour.doneKey) private var tourDone = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var illness: TodayMessages.Item?
    @State private var alert: IllnessSignalEngine.Message?
    @State private var jetLag: TodayMessages.Item?
    @State private var trip: JetLag.Trip?
    @State private var day = Repository.logicalDayKey(Date())
    /// The day whose advice was waited for long enough: it can stay away for good.
    @State private var waitedFor = ""

    private var read: TodayMessages.ReadFor {
        var r = readFor
        r.waited = waitedFor == day
        return r
    }

    private func followDay() {
        let now = Repository.logicalDayKey(Date())
        if now != day { day = now }
    }

    var body: some View {
        VStack(spacing: 0) {
            ForgeMessageStackView(centre: centre, figure: figure, rings: rings, open: opened, act: act, away: { figure.putAway(repo) })
            // Asked only where nothing else is said.
            if figure.asks, empty, centre.undoing == nil { FigureOfferCard().padding(.top, 4).transition(.opacity) }
        }
            .task(id: figureKey) {
                // Again while Today stays open: what it wears follows the hour (`Figure.outfit`).
                while !Task.isCancelled {
                    await figure.read(repo, poseOnly: !empty)
                    try? await Task.sleep(for: .seconds(600))
                }
            }
            .onChange(of: ownWords, initial: true) { _, now in centre.speak(now) }
            .onChange(of: items, initial: true) { _, now in hand(now) }
            .onChange(of: ready) { _, _ in hand(items) }
            .onChange(of: read) { _, _ in hand(items) }
            .onChange(of: day) { _, _ in newDay() }
            .task(id: "\(day)|\(ready)") {
                guard ready, waitedFor != day else { return }
                try? await Task.sleep(for: .seconds(2.5))
                if !Task.isCancelled { waitedFor = day }
            }
            .task(id: day) {
                if let guidance = repo.trainingGuidance, guidance.today < day { await repo.refreshTrainingGuidance() }
            }
            .onChange(of: updates.messageInbox) { _, _ in if ready { centre.settle() } }
            .onReceive(model.$healthAlert) { alert = $0?.message }
            .onChange(of: IllnessKey(alert: alert, days: repo.refreshSeq, dismissed: illnessDismissed, day: day), initial: true) { _, _ in readIllness() }
            .task(id: "\(repo.refreshSeq)|\(day)") { await readJetLag() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in Task { await readJetLag() } }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                followDay()
                if ready { centre.reopened() }
            }
            .task {
                await ForgeMessagePictures.find()
                if ready { centre.reopened() }
                // A message's time runs out, or begins, while the page stands open.
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    guard !Task.isCancelled else { return }
                    followDay()
                    if ready { centre.settle() }
                }
            }
    }

    /// Nothing to say today, and not only not yet.
    private var empty: Bool { ready && !read.waits(day: day) && centre.cards.allSatisfy(\.isFigure) }
    private var figureKey: String { "\(day)|\(empty)|\(repo.trainingGuidanceSeq)|\(figure.person?.rawValue ?? "")" }

    private var ownWords: TodayMessages.Card? {
        guard empty, figure.comes, let who = figure.person, let shown = figure.shown, let sentence = shown.sentence, let id = shown.entryId else { return nil }
        return .figure(sentence.words, by: who.name, id: id)
    }

    private struct IllnessKey: Equatable { let alert: IllnessSignalEngine.Message?, days: Int, dismissed: String, day: String }

    private func opened(_ card: TodayMessages.Card) {
        // The trip's plan was looked at: the conversation ledger counts it as answered.
        if card.kind == "hint.jetLag", let trip {
            Task {
                guard let store = await repo.storeHandle() else { return }
                await ConversationLedger.Book(store: store).acted(JetLag.cardID(trip))
            }
        }
        open(card)
    }

    private func hand(_ items: [TodayMessages.Item]) {
        if ready { centre.take(items, readFor: read, facts: { [model] in model.messageFacts }, bedtimeMinute: bedtimeMinute,
                              wakeMinute: wakeMinute) }
    }

    private var items: [TodayMessages.Item] {
        #if DEBUG
        if let photo = TodayFigure.demoMessage { return [photo] }
        #endif
        let day = Repository.logicalDayKey(Date())
        var out: [TodayMessages.Item] = []
        illness.map { out.append($0) }
        (clock.reading?.warning).map { out.append(TodayMessages.strapWarning($0, day: day)) }
        out += found
        TodayMessages.moved().map { out.append($0) }
        // Both keys are read, so a step done in the bell or at a ring moves the tour on at once.
        if tourActive, !tourDone.isEmpty || tourDone.isEmpty, let step = HelpTour.current(coachAvailable: CoachFeaturePrefs.isEnabled) {
            out.append(TodayMessages.tour(step, coachAvailable: CoachFeaturePrefs.isEnabled))
        }
        for status in older.statuses where status.phase == .ask || status.phase == .keeping {
            let words = OlderStrapRecordsText.words(status)
            out.append(TodayMessages.olderRecords(id: String(status.pairingId), title: words.title, detail: words.detail))
        }
        if live.backfilling { ForgeFirstSync.message(live, days: repo.days, day: day).map { out.append($0) } }
        jetLag.map { out.append($0) }
        if let progress = FinishSetup.progress(setup.rows) {
            out.append(TodayMessages.finishSetup(progress: FinishSetupList.progress(done: progress.done, of: progress.of)))
        }
        out += updates.items.filter { ($0.kind == .whatsNew || $0.kind == .newVersion) && !$0.read }
            .sorted { $0.date > $1.date }
            .map { TodayMessages.whatsNew(id: $0.id.uuidString, title: $0.title, body: $0.message) }
        return out
    }

    private func readIllness() {
        let day = Repository.logicalDayKey(Date())
        guard let alert, !TodayIllnessHint.isDismissed(storedDay: illnessDismissed, today: day) else {
            illness = nil
            return
        }
        let hint = IllnessHintText.hint(days: repo.days, message: alert.rawValue)
        illness = TodayMessages.illness(title: hint.title, signals: hint.signals, note: hint.note, day: day)
    }

    /// The trip's plan, on a day of it (`JetLagBook.card` asks the conversation ledger whether it may speak).
    private func readJetLag() async {
        guard let store = await repo.storeHandle() else { return }
        let now = Date()
        let book = JetLagBook(store: store)
        let today = Repository.localDayKey(now)
        let nowTs = Int(now.timeIntervalSince1970)
        await book.observe(deviceOffsetMinutes: JetLagWatch.deviceOffsetMinutes, today: today, now: nowTs)
        let card = await book.card(reader: repo.storeReader(store), today: today, now: nowTs,
                                   caffeineLeadMinutes: JetLagWatch.caffeineLeadMinutes)
        trip = card?.plan.trip
        jetLag = card.map { TodayMessages.jetLag(line: JetLagText.dayLine($0), today: JetLagText.todayLine($0.day), day: today) }
    }
}

/// The strap's first history download (package E, 2026-12-17): "Loading strap history: 40 %" while the first week runs and
/// the strap hands over its history, and after it whenever a longer backlog loads. How far it is comes from
/// `HistoryCatchUp`; without a trustworthy figure it says it is loading without a number.
@MainActor enum ForgeFirstSync {
    static func message(_ live: LiveState, days: [DailyMetric], day: String) -> TodayMessages.Item? {
        let more = live.historyCatchUp.flatMap { SyncProgressWords($0).detail }
        if let text = line(live, days: days) { return TodayMessages.firstSync(text, more: more) }
        guard let catchUp = live.historyCatchUp else { return nil }
        return TodayMessages.firstSync(FirstWeekLine.text(.loadingHistory(percent: catchUp.percent)), more: more, later: day)
    }

    private static func line(_ live: LiveState, days: [DailyMetric]) -> String? {
        let percent = live.historyCatchUp?.percent
        let state = FirstWeekLine.state(days: days, todayKey: Repository.logicalDayKey(Date()),
                                        startDay: UserDefaults.standard.string(forKey: FirstWeekLine.startDayKey),
                                        loading: .some(percent))
        guard let state, case .loadingHistory = state else { return nil }
        return FirstWeekLine.text(state)
    }
}

// MARK: - The stack

/// The front card, the edges of the next two behind it, and what a finger does with them.
private struct ForgeMessageStackView: View {
    @ObservedObject var centre: ForgeMessageCentre
    @ObservedObject var figure: TodayFigure
    let rings: ForgeMessageRings
    let open: (TodayMessages.Card) -> Void
    let act: (TodayMessages.Card) -> Void
    /// The figure's own sentence was put away.
    let away: () -> Void

    @State private var drag: CGFloat = 0
    @State private var leaving = false
    @State private var width: CGFloat = 362
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The front card is one the figure speaks. Beside the largest letters there is no room for anybody.
    private var speaks: Bool { !typeSize.isAccessibilitySize && centre.cards.first?.spoken == true }
    private var beside: Bool { figure.place != .away }
    private var wanted: Bool { speaks && figure.comes }

    /// Comes when the card it speaks is there and no finger is on the page, goes when that card is gone.
    private func call(_ wanted: Bool) async {
        guard wanted else {
            if !leaving { figure.leave() }
            return
        }
        while centre.isTouched {
            try? await Task.sleep(for: .seconds(0.3))
            guard !Task.isCancelled else { return }
        }
        withAnimation(motion) { figure.come() }
    }

    /// How far a card behind looks out, and how much narrower it is on each side.
    private static let peek: CGFloat = 10

    var body: some View {
        VStack(spacing: 0) {
            if !centre.cards.isEmpty {
                stack
                    .padding(.trailing, beside ? TodayFigureView.room : 0)
                    .padding(.bottom, CGFloat(min(2, centre.cards.count - 1)) * Self.peek)
                    .transition(ForgeWordsInTurn.transition)
            } else if centre.undoing != nil {
                gone.transition(ForgeWordsInTurn.transition)
            }
        }
        .frame(minHeight: beside ? FigureStage.height - 12 : 0, alignment: .top)
        .overlay(alignment: .bottomTrailing) { TodayFigureView(figure: figure) }
        .animation(motion, value: beside)
        .task(id: wanted) { await call(wanted) }
        // The page keeps 12 between two cards; the rings and the message stand 16 apart.
        .padding(.top, centre.cards.isEmpty && centre.undoing == nil ? 0 : 4)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { if $0 > 0 { width = $0 } }
        .onChange(of: focused) { _, now in centre.hold(.reader, now) }
        .task(id: centre.cards.count > 1) { await nudge() }
    }

    /// 0 at rest, 1 once the front card is gone: the next one grows with the finger.
    private var progress: CGFloat { min(1, abs(drag) / max(width, 1)) }

    private var stack: some View {
        ZStack(alignment: .top) {
            ForEach(Array(centre.cards.prefix(4).enumerated().reversed()), id: \.element.id) { index, card in
                layer(card, index)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(ForgeSidewaysPan(onChanged: moved, onEnded: ended, onFinger: { centre.hold(.finger, $0) }))
        .onDisappear { centre.hold(.finger, false); centre.hold(.swipe, false); centre.hold(.reader, false) }
        .accessibilityFocused($focused)
    }

    /// The card at its place in the stack: the front one follows the finger, the ones behind come up under it.
    private func layer(_ card: TodayMessages.Card, _ index: Int) -> some View {
        let first = index == 0
        let depth: CGFloat = max(0, CGFloat(index) - progress)
        let scale: CGFloat = max(0.5, (width - 2 * Self.peek * depth) / max(width, 1))
        let turn: Double = first && !reduceMotion ? Double(drag / max(width, 1)) * 3 : 0
        let fade: Double = first && reduceMotion ? Double(1 - progress) : index > 2 ? Double(progress) : 1
        return face(card, first: first, depth: depth)
            .scaleEffect(scale, anchor: .bottom)
            .offset(y: Self.peek * min(depth, 2))
            .offset(x: first ? drag : 0)
            .rotationEffect(.degrees(turn), anchor: UnitPoint(x: 0.5, y: 1.6))
            .opacity(fade)
            .zIndex(Double(-index))
            .modifier(CardAnswers(card: card, opened: { opened(card) }, spoken: [centre.spoken(card), remark(card) ?? ""].filter { !$0.isEmpty }.joined(separator: ". "),
                                  menuOpened: { centre.touch(ahead: 15) }, menu: { menu(card) }))
            // Only the front card answers; the ones behind only stand there. Said here and not by leaving the answers
            // out: a card without them would be another view, and moving back it would fade over itself.
            .allowsHitTesting(first)
            .accessibilityHidden(!first)
            .transition(ForgeWordsInTurn.transition)
    }

    /// What the figure beside it adds in its own words.
    private func remark(_ card: TodayMessages.Card) -> String? { beside ? figure.remark(card) : nil }

    private func face(_ card: TodayMessages.Card, first: Bool, depth: CGFloat) -> some View {
        let behind: CGFloat = max(0, 1 - depth * 2)
        // The figure or a picture, and the figure or a ring: one speaker.
        let ring: ForgeMessageRings.Ring? = beside ? nil : rings.ring(card.speaker)
        let speaker: Bool = first && beside && speaks && figure.place != .leaving
        let undo: String? = first && centre.undoing != nil ? centre.words.undo : nil
        let tip: CGFloat = first ? max(0, 1 - progress * 2) : behind, shown: CGFloat = first ? 1 : behind
        return ForgeMessageFace(card: card, remark: remark(card), front: first, ring: ring, beside: beside, speaker: speaker,
                                warningWord: centre.words.warning, undo: undo, tip: tip, shown: shown, depth: depth,
                                onUndo: { withAnimation(motion) { centre.undo() } }, onAct: { act(card); acted(card) })
    }

    /// The same list for a long press and for VoiceOver.
    @ViewBuilder private func menu(_ card: TodayMessages.Card) -> some View {
        if let title = card.actionTitle, card.action != nil { Button(title) { act(card); acted(card) } }
        if card.opens { Button { opened(card) } label: { Label(centre.words.open, systemImage: "arrow.up.right") } }
        Button { wipe(card, to: -1) } label: { Label(centre.words.done, systemImage: "checkmark") }
        if card.more != nil { Button { wipe(card, to: -1) } label: { Label(centre.words.next, systemImage: "chevron.right") } }
        if centre.undoing != nil { Button { centre.undo() } label: { Label(centre.words.undo, systemImage: "arrow.uturn.backward") } }
        if let topic = card.topic {
            Button { ForgeNotices.add(topic, to: ForgeNotices.lessOftenKey) } label: { Label(centre.words.lessOften, systemImage: "bell.badge") }
            Button { ForgeNotices.add(topic, to: ForgeNotices.mutedKey); wipe(card, to: -1) } label: {
                Label(centre.words.turnOff, systemImage: "bell.slash")
            }
        }
        if card.kind == "hint.tour" {
            Button { HelpTour.skip() } label: { Label("Skip the tour", systemImage: "forward.end") }
        }
    }

    /// Right after the last card: a line with the way back, then the gap closes.
    private var gone: some View {
        HStack(spacing: 10) {
            Image(systemName: "tray").foregroundStyle(ForgeColor.secondary).accessibilityHidden(true)
            Text(verbatim: centre.words.moved).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            Spacer(minLength: 8)
            ForgeMessageUndo(title: centre.words.undo) { withAnimation(motion) { centre.undo() } }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 12)
    }

    // MARK: Doing

    private var motion: Animation { reduceMotion ? .easeInOut(duration: 0.2) : .snappy(duration: 0.35) }

    private func opened(_ card: TodayMessages.Card) {
        guard !leaving else { return }
        dismissed(card)
        withAnimation(motion) { centre.read(card, undo: false) }
        open(card)
    }

    /// The card's own button. What answers the message puts it away; a way to help leaves it until it helped.
    private func acted(_ card: TodayMessages.Card) {
        guard let action = card.action, [.doesntFit, .confirmWake, .accept, .answer].contains(action) else { return }
        withAnimation(motion) { centre.read(card, undo: false) }
    }

    /// The card it spoke is gone, so the figure goes too, unless the next one is also its own.
    private func dismissed(_ card: TodayMessages.Card) {
        guard card.spoken else { return }
        if card.isFigure { away() }
        figure.heard()
        if beside, centre.cards.first(where: { $0.id != card.id })?.spoken != true { figure.leave() }
    }

    private func moved(_ x: CGFloat) {
        guard !leaving else { return }
        centre.hold(.swipe, true)
        drag = x
    }

    private func ended(_ x: CGFloat, _ velocity: CGFloat) {
        guard !leaving, let card = centre.cards.first else { return }
        let flick = abs(velocity) > 700 && velocity * x > 0
        guard abs(x) > width / 3 || flick else {
            centre.hold(.swipe, false)
            withAnimation(motion) { drag = 0 }
            return
        }
        wipe(card, to: x < 0 ? -1 : 1)
    }

    /// Off the page to one side, then the next one is in front without another movement: it stood there already.
    private func wipe(_ card: TodayMessages.Card, to side: CGFloat) {
        guard !leaving else { return }
        leaving = true
        dismissed(card)
        StrandHaptic.commit.play()
        withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.25)) { drag = side * width * 1.15 } completion: {
            let last = centre.cards.count == 1
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                if !last { centre.read(card, undo: true) }
                drag = 0
            }
            if last { withAnimation(motion) { centre.read(card, undo: true) } }
            leaving = false
            centre.hold(.swipe, false)
        }
    }

    /// Once, ever: the front card moves aside and back, to show that it can be swiped.
    private func nudge() async {
        guard centre.cards.count > 1, !centre.nudged, !reduceMotion, !UIAccessibility.isVoiceOverRunning else { return }
        try? await Task.sleep(for: .seconds(1.2))
        guard !Task.isCancelled, drag == 0, !leaving else { return }
        centre.markNudged()
        withAnimation(.easeInOut(duration: 0.3)) { drag = -24 }
        try? await Task.sleep(for: .seconds(0.4))
        guard drag == -24 else { return }
        withAnimation(.snappy(duration: 0.4)) { drag = 0 }
    }
}

/// What a card answers to: a tap, a long press and VoiceOver.
private struct CardAnswers<Menu: View>: ViewModifier {
    let card: TodayMessages.Card
    let opened: () -> Void
    let spoken: String
    let menuOpened: () -> Void
    @ViewBuilder let menu: () -> Menu

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onTapGesture { if card.opens { opened() } }
            // Nothing moves behind an open menu, which says nothing when it closes.
            .contextMenu { Group { menu() }.onAppear(perform: menuOpened) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
            .accessibilityAddTraits(card.opens ? .isButton : [])
            .accessibilityActions { menu() }
    }
}

/// One text gives its place to another: the old words are gone before the new ones come, so two texts never lie on top
/// of each other. Android fades by the same times (`WORDS_OUT` in `ForgeMessageCard.kt`).
private enum ForgeWordsInTurn {
    static let out: Animation = .easeIn(duration: 0.12)
    static let come: Animation = .easeOut(duration: 0.2).delay(0.12)
    static var transition: AnyTransition {
        .asymmetric(insertion: .opacity.animation(come), removal: .opacity.animation(out))
    }
}

// MARK: - One card

/// One message as it is drawn: the words, the foot, the speaker's tip or face, the picture, the surface.
private struct ForgeMessageFace: View {
    let card: TodayMessages.Card
    /// A few words of the figure beside it, under the message.
    let remark: String?
    /// The card in front. As it changes, its words go before those of the next one come.
    let front: Bool
    let ring: ForgeMessageRings.Ring?
    /// The figure stands to the right: no picture and no face then, and the tip of what it says points at it.
    let beside: Bool
    let speaker: Bool
    let warningWord: String
    /// "Undo" in place of the time, right after the card before it was put away.
    let undo: String?
    /// How far the tip is out, 0 to 1.
    let tip: CGFloat
    /// How much of the words is seen; a card behind shows none.
    let shown: CGFloat
    /// 0 in front, 1 and 2 behind it.
    let depth: CGFloat
    let onUndo: () -> Void
    let onAct: () -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    static let tipHeight: CGFloat = 11
    private static let pictureEdge: CGFloat = 104

    private var large: Bool { typeSize.isAccessibilitySize }
    /// A picture never stands beside the largest letters, nor beside a button.
    private var picture: String? { large || beside || card.action != nil ? nil : card.picture }
    /// The coach's face or the strap, where no picture tells the message already.
    private var hasFace: Bool { !large && !beside && picture == nil && (card.speaker == "coach" || card.speaker == "strap") }
    private var fades: Bool { scheme == .dark && !reduceTransparency && contrast != .increased }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            headline
            if !card.body.isEmpty {
                Text(verbatim: card.body).font(ForgeFont.body)
                    .foregroundStyle(ForgeColor.secondary)
                    .lineLimit(large || card.full ? nil : 3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, picture == nil ? 4 : 3)
                    .padding(.trailing, picture == nil ? 0 : 92)
            }
            if let remark {
                Text(verbatim: remark).font(ForgeFont.text(.subheadline, .medium)).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            Spacer(minLength: large ? 12 : 8)
            foot
        }
        .padding(.leading, 20)
        .padding(.trailing, 18)
        .padding(.top, picture == nil ? 18 : 15)
        .padding(.bottom, picture == nil ? 14 : 11)
        .frame(maxWidth: .infinity, minHeight: beside ? FigureStage.height - 12 : 138, maxHeight: .infinity, alignment: .topLeading)
        .opacity(shown)
        .background { surface.padding(.top, -Self.tipHeight) }
        .overlay(alignment: .topTrailing) { if hasFace { face.padding(.trailing, 18).offset(y: -20).opacity(shown) } }
        .animation(front ? ForgeWordsInTurn.come : ForgeWordsInTurn.out, value: front)
    }

    private var headline: some View {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
            if card.warning {
                Image(systemName: "exclamationmark.triangle.fill").font(ForgeFont.cardTitle)
                    .foregroundStyle(StrandPalette.statusWarningForeground)
                    .accessibilityLabel(Text(verbatim: warningWord))
            }
            Text(verbatim: card.title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                .lineLimit(large || card.full ? nil : 3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.trailing, picture != nil ? (fades ? 78 : 90) : hasFace ? 60 : 0)
    }

    @ViewBuilder private var foot: some View {
        if large {
            VStack(alignment: .leading, spacing: 12) {
                times
                if let title = card.actionTitle, card.action != nil {
                    Button(action: onAct) {
                        Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Capsule().fill(ForgeColor.fill))
                    }
                    .buttonStyle(.plain)
                }
            }
        } else {
            HStack(spacing: 12) {
                times
                Spacer(minLength: 0)
                if let title = card.actionTitle, card.action != nil {
                    Button(action: onAct) {
                        Text(verbatim: title).font(ForgeFont.text(.subheadline, .medium)).foregroundStyle(ForgeColor.text).lineLimit(1)
                            .padding(.horizontal, 14).frame(minHeight: 32)
                            .background(Capsule().fill(ForgeColor.fill))
                            .tapArea(6)
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(minHeight: picture == nil ? 32 : 18)
        }
    }

    private var times: some View {
        HStack(spacing: 12) {
            if let undo {
                ForgeMessageUndo(title: undo, action: onUndo).transition(ForgeWordsInTurn.transition)
            } else {
                Text(verbatim: [card.speaker == "coach" && !hasFace ? CoachIdentityStore.shared.identity.name : "", card.time]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                    .transition(ForgeWordsInTurn.transition)
            }
            if let more = card.more { Text(verbatim: more) }
        }
        .font(ForgeFont.caption).foregroundStyle(ForgeColor.tertiary)
        .lineLimit(large ? nil : 1)
    }

    // MARK: Surface

    private var surface: some View {
        GeometryReader { geo in
            let shape = ForgeMessageShape(radius: ForgeRadius.card, tipX: ring.map { $0.place * geo.size.width }, tip: tip, side: speaker ? tip : 0)
            ZStack {
                shape.fill(ForgeColor.card)
                if depth > 0 {
                    // Behind: darker where the card in front lies on it, its lower edge lit.
                    shape.fill(LinearGradient(colors: [.black.opacity(scheme == .dark ? 0.35 : 0.10), .black.opacity(0)],
                                              startPoint: .top, endPoint: .bottom))
                        .opacity(Double(min(1, depth)))
                }
                if let picture { photo(picture, height: geo.size.height).opacity(shown) }
                if let ring, tip > 0 {
                    light(ring, width: geo.size.width).opacity(Double(tip))
                    shape.stroke(ring.tint.opacity(scheme == .dark ? 0.55 : 0.35), lineWidth: 1)
                        .mask { glow(at: ring.place * geo.size.width, [.black, .black.opacity(0.35), .clear]) }
                        .opacity(Double(tip))
                }
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0), .white.opacity(scheme == .dark ? 0.17 : 0.9)],
                                                  startPoint: .center, endPoint: .bottom), lineWidth: 1)
                    .opacity(depth > 0 ? 1 : 0)
            }
            .clipShape(shape)
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.06), radius: 6, y: 2)
        }
        .accessibilityHidden(true)
    }

    /// The ring's light, round, falling from the tip onto the card.
    private func light(_ ring: ForgeMessageRings.Ring, width: CGFloat) -> some View {
        let s = scheme == .dark ? 1.0 : 0.5
        return glow(at: ring.place * width, [ring.tint.opacity(0.40 * s), ring.tint.opacity(0.13 * s), ring.tint.opacity(0)])
    }

    private func glow(at x: CGFloat, _ colors: [Color]) -> some View {
        RadialGradient(colors: colors, center: .center, startRadius: 0, endRadius: 90)
            .frame(width: 180, height: 190)
            .position(x: x, y: 0)
    }

    /// The photograph at the right edge, as high as the card and cut by its outline. In a dark look it fades towards the
    /// words, else it ends in a straight edge.
    private func photo(_ name: String, height: CGFloat) -> some View {
        Image(name).resizable().scaledToFill()
            .frame(width: height * 1.5, height: height)
            .mask(alignment: .trailing) {
                if fades {
                    LinearGradient(stops: [(176, 0), (112, 0.10), (98, 0.24), (84, 0.68), (72, 0.93), (62, 1)].map {
                        .init(color: .black.opacity($0.1), location: max(0, 1 - $0.0 / (height * 1.5)))
                    }, startPoint: .leading, endPoint: .trailing)
                } else {
                    Rectangle().frame(width: Self.pictureEdge)
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityHidden(true)
    }

    private var face: some View {
        Group {
            if card.speaker == "coach" {
                CoachAvatarView(size: 52)
            } else {
                Image("deviceStrap").resizable().scaledToFill().frame(width: 52, height: 52).clipShape(Circle())
            }
        }
        .padding(3.5)
        .background(Circle().fill(ForgeColor.canvas))
        .accessibilityHidden(true)
    }
}

/// "Undo" with its arrow, where the time stood.
private struct ForgeMessageUndo: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "arrow.uturn.backward").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.accent)
                .frame(minHeight: 32)
                .tapArea(6)
        }
        .buttonStyle(.plain)
    }
}

/// A card with a tip on its upper edge, drawn in a frame that is `tipHeight` higher than the card.
struct ForgeMessageShape: InsettableShape {
    var radius: CGFloat
    /// The middle of the tip from the left edge; nil for a card without one.
    var tipX: CGFloat?
    /// 0 sunk in, 1 out.
    var tip: CGFloat
    /// The tip on the right edge, at the height of the figure's mouth, 0 to 1.
    var side: CGFloat = 0
    var inset: CGFloat = 0
    private static let mouth: CGFloat = 26

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(tip, side) }
        set { tip = newValue.first; side = newValue.second }
    }

    func inset(by amount: CGFloat) -> ForgeMessageShape {
        var s = self
        s.inset += amount
        return s
    }

    func path(in rect: CGRect) -> Path {
        let top = ForgeMessageFace.tipHeight
        let body = CGRect(x: rect.minX, y: rect.minY + top, width: rect.width, height: max(0, rect.height - top)).insetBy(dx: inset, dy: inset)
        var path = Path(roundedRect: body, cornerRadius: max(0, radius - inset), style: .continuous)
        if side > 0.01 {
            let half: CGFloat = 9, w = 10 * side, x = body.maxX
            let y = min(max(body.minY + Self.mouth, body.minY + radius * 0.6 + half), body.maxY - radius - half)
            var t = Path()
            t.move(to: CGPoint(x: x - 1, y: y - half))
            t.addLine(to: CGPoint(x: x, y: y - half))
            t.addCurve(to: CGPoint(x: x + w, y: y), control1: CGPoint(x: x, y: y - half * 0.45), control2: CGPoint(x: x + w, y: y - half * 0.30))
            t.addCurve(to: CGPoint(x: x, y: y + half), control1: CGPoint(x: x + w, y: y + half * 0.30), control2: CGPoint(x: x, y: y + half * 0.45))
            t.addLine(to: CGPoint(x: x - 1, y: y + half))
            t.closeSubpath()
            path = path.union(t)
        }
        guard let tipX, tip > 0.01 else { return path }
        // 44 wide at its foot, soft shoulders, a small round point; it keeps clear of the corners.
        let half: CGFloat = 22, h = top * tip
        let x = min(max(tipX, body.minX + radius + half), body.maxX - radius - half)
        let y = body.minY
        var t = Path()
        t.move(to: CGPoint(x: x - half, y: y + 1))
        t.addLine(to: CGPoint(x: x - half, y: y))
        t.addCurve(to: CGPoint(x: x, y: y - h), control1: CGPoint(x: x - half * 0.45, y: y), control2: CGPoint(x: x - half * 0.30, y: y - h))
        t.addCurve(to: CGPoint(x: x + half, y: y), control1: CGPoint(x: x + half * 0.30, y: y - h), control2: CGPoint(x: x + half * 0.45, y: y))
        t.addLine(to: CGPoint(x: x + half, y: y + 1))
        t.closeSubpath()
        path = path.union(t)
        return path
    }
}

// MARK: - The swipe

/// A sideways pan that starts only when it is one: after 12 points, half again as much sideways as up or down, and never
/// at the left edge, which belongs to the way back. While it runs the page does not scroll, and a drag down scrolls the
/// page as anywhere else, which a SwiftUI drag inside a scroll view cannot promise. It stands on the window, like
/// `KeyboardDismiss`'s, and looks only at touches inside its own frame.
private struct ForgeSidewaysPan: UIViewRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat, CGFloat) -> Void
    /// A finger came onto the page, or the last one left it.
    let onFinger: (Bool) -> Void

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ view: Probe, context: Context) {
        view.onChanged = onChanged
        view.onEnded = onEnded
        view.finger.onFinger = onFinger
    }

    static func dismantleUIView(_ view: Probe, coordinator: ()) { view.detach() }

    final class Probe: UIView, UIGestureRecognizerDelegate {
        var onChanged: (CGFloat) -> Void = { _ in }
        var onEnded: (CGFloat, CGFloat) -> Void = { _, _ in }
        private var pan: UIPanGestureRecognizer?
        let finger = FingerWatch()

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            // The page's scroll view, so its own pan gives way to this one.
            guard window != nil, let host = sequence(first: superview, next: { $0?.superview }).first(where: { $0 is UIScrollView }) ?? nil
            else { return }
            let pan = UIPanGestureRecognizer(target: self, action: #selector(panned))
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            host.addGestureRecognizer(pan)
            self.pan = pan
            host.addGestureRecognizer(finger)
        }

        func detach() {
            finger.view?.removeGestureRecognizer(finger)
            if let pan { pan.view?.removeGestureRecognizer(pan) }
            pan = nil
        }

        deinit { detach() }

        @objc private func panned(_ g: UIPanGestureRecognizer) {
            let x = g.translation(in: nil).x
            switch g.state {
            case .began, .changed: onChanged(x)
            case .ended: onEnded(x, g.velocity(in: nil).x)
            case .cancelled, .failed: onEnded(0, 0)
            default: break
            }
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            bounds.contains(touch.location(in: self)) && touch.location(in: nil).x > 24
        }

        override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let t = pan.translation(in: nil)
            return abs(t.x) > 1.5 * abs(t.y)
        }

        /// The page's own pan waits for this one to say no.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer && other.view === g.view
        }
    }

    /// Sees every finger on the page and never recognises anything, so it is in nobody's way.
    final class FingerWatch: UIGestureRecognizer, UIGestureRecognizerDelegate {
        var onFinger: (Bool) -> Void = { _ in }
        private var down: Set<UITouch> = []

        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesEnded = false
            delegate = self
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            down.formUnion(touches)
            onFinger(true)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches) }
        override func reset() { lift(down) }

        private func lift(_ touches: Set<UITouch>) {
            guard !down.isEmpty else { return }
            down.subtract(touches)
            if down.isEmpty {
                state = .failed
                onFinger(false)
            }
        }

        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
#endif
