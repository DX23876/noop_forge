#if os(iOS)
import SwiftUI
import UIKit
import StrandCore
import StrandDesign
import WhoopStore

/// The figure: who was chosen, how they stand on Today, and what they do there and at the other places (`FigureCompanion`). It speaks the advice of the day, or,
/// on a day without a message, a sentence of its own; never both, and once one of its messages was put away it says nothing of
/// its own that day. Every rule about what it says and does is the core's (`Figure`, `MessageKinds.figureSays`).
///
/// Analysis migration required: no.
@MainActor
final class TodayFigure: ObservableObject {
    static let shared = TodayFigure()

    enum Place { case away, coming, standing, leaving }

    /// nil for nobody, which is how it starts.
    @Published private(set) var person: Figure.Person?
    /// The one offer may be shown (`Figure.offerDue`).
    @Published private(set) var asks = false
    /// How it stands today, and its own sentence where nothing else is said.
    @Published private(set) var shown: Figure.Shown?
    @Published private(set) var place = Place.away
    /// What it did last on Today, and how often it did something.
    @Published private(set) var scene: Figure.Scene?
    @Published private(set) var turn = 0
    /// What is true today; the gestures of every place follow from it.
    @Published private(set) var facts: Figure.Facts?
    private var factsAt = Date.distantPast
    /// The turn that is over: the page coming back does not play it again.
    private var over = 0
    /// Counted up by every choice: what was asked before it no longer counts, or somebody turned off could come back.
    private var asked = 0
    private var clips: FigureClips?

    /// The day it walked in: later that day it simply stands there.
    private static let cameKey = "figure.cameDay"
    /// The day a message it spoke was put away.
    private static let leftKey = "figure.leftDay"
    /// The gesture seen last, wherever that was: never the same twice in a row. Of this phone only.
    private static let lastKey = "figure.lastGesture"
    private var today: String { Repository.localDayKey(Date()) }

    /// The picture it stands in now.
    var still: String? {
        guard let person, let shown else { return nil }
        #if DEBUG
        if let word = Self.demoLook, Self.demoGesture == nil { return "figure_\(person.rawValue)_\(word)" }
        #endif
        if let scene { return rests(scene) }
        if moves, clips != nil { return person.standing(shown.outfit) }
        return person.still(shown.pose, shown.outfit, turn: Figure.turn(on: today))
    }

    /// A few words of its own under a message it says.
    func remark(_ card: TodayMessages.Card) -> String? {
        guard card.spoken, !card.isFigure, let person, let shown, !shown.quiet else { return nil }
        return Figure.remark(card.kind, by: person, on: today)?.words
    }

    var act: FigureAct {
        switch place {
        case .coming: return FigureAct(what: .enter)
        case .leaving: return FigureAct(what: .leave, scene: scene)
        case .away, .standing: return scene == nil || over == turn ? FigureAct(what: .stand) : FigureAct(what: .gesture, turn: turn, scene: scene)
        }
    }

    /// With Reduce Motion and in Low Power Mode a gesture is one picture.
    var moves: Bool { !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled }

    private var heardToday: Bool { UserDefaults.standard.string(forKey: Self.leftKey) == today }
    /// Somebody was chosen, and how they stand is known.
    var comes: Bool { person != nil && shown != nil }

    // MARK: Gestures

    private func scenes(at spot: Figure.Spot) -> [Figure.Scene] {
        guard let person, let facts else { return [] }
        #if DEBUG
        if let gesture = Self.demoGesture { return [person.scene(gesture)] }
        if let word = Self.demoLook {
            let picture = "figure_\(person.rawValue)_\(word)"
            return [Figure.Scene(gesture: .idea, steps: [], end: picture, stand: picture)]
        }
        #endif
        return Figure.scenes(facts, at: spot, by: person, turn: Figure.turn(on: today))
    }

    /// The picture before and after a gesture: standing at rest where its clip is played.
    func rests(_ scene: Figure.Scene) -> String { scene.rests(moving: moves && clips?.has([scene.gesture.rawValue]) == true) }

    /// The picture it waits in until it is seen.
    func first(at spot: Figure.Spot) -> String? { scenes(at: spot).first.map(rests) }

    /// What it does when it is seen, or after a tap, there. Remembered as the last one.
    func act(at spot: Figure.Spot, tapped: Bool) -> Figure.Scene? {
        let all = scenes(at: spot), last = UserDefaults.standard.string(forKey: Self.lastKey)
        let next = tapped ? Figure.next(all, last: last) : Figure.arrival(all, last: last)
        next.map { UserDefaults.standard.set($0.gesture.rawValue, forKey: Self.lastKey) }
        return next
    }

    private func perform(tapped: Bool = false) {
        guard let next = act(at: .today, tapped: tapped) else { return }
        scene = next
        turn += 1
    }

    // MARK: Reading

    private enum Known { case unreadable, nobody, somebody }

    /// Who stands there, and what is true today. Without a figure nothing else is read.
    private func learn(_ repo: Repository, _ store: WhoopStore, now: Int) async -> Known {
        #if DEBUG
        await demo(store)
        #endif
        // Not readable is not "nobody": what stood there stays.
        let mine = asked
        let who: Figure.Person?
        do { who = try await Figure.person(store) } catch { return .unreadable }
        guard mine == asked else { return .unreadable }
        guard let who else {
            keep(nil)
            return .nobody
        }
        asks = false
        keep(who)
        guard let advice = repo.trainingGuidance?.forFigure else { return .unreadable }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        // What cannot be read (a pause, a plan) may be a reason to keep quiet: then nobody stands there.
        guard let read = try? await Figure.facts(reader: repo.storeReader(store), advice: advice, now: now, calendar: calendar,
                                                 dismissedDetectedSpans: repo.dismissedDetectedWorkoutSpans) else { return .unreadable }
        // It may have been turned off while the day was read.
        guard mine == asked else { return .unreadable }
        factsAt = Date()
        if facts != read { facts = read }
        return .somebody
    }

    /// - Parameter poseOnly: a message stands on Today, so only the pose is asked for and the sentence of the day stays free.
    func read(_ repo: Repository, poseOnly: Bool) async {
        guard PageReady.figure, let store = await repo.storeHandle() else { return }
        let now = Int(Date().timeIntervalSince1970), before = scenes(at: .today).first?.gesture
        switch await learn(repo, store, now: now) {
        case .unreadable: return
        case .nobody: asks = await offers(repo, store)
        case .somebody:
            guard let facts, let read = try? await Figure.now(facts, store: store, today: today, now: now, poseOnly: poseOnly || heardToday) else { return }
            let other = shown?.pose != read.pose || shown?.outfit != read.outfit
            if shown != read { shown = read }
            // Something happened while it stood there: it reacts. Another hour only changes its clothes.
            if place == .standing, let before, scenes(at: .today).first?.gesture != before { perform() } else if other { scene = nil }
        }
    }

    /// For the other places. After a workout or a medal the day is another one, so there it is read again.
    func readFacts(_ repo: Repository, again: Bool) async {
        guard PageReady.figure, let store = await repo.storeHandle() else { return }
        if !again, person != nil, facts != nil, Date().timeIntervalSince(factsAt) < 600 { return }
        // Opened before Today was read (a notification, a widget): without the day's advice nobody would stand there.
        if repo.trainingGuidance == nil { await repo.refreshTrainingGuidance() }
        _ = await learn(repo, store, now: Int(Date().timeIntervalSince1970))
    }

    private func offers(_ repo: Repository, _ store: WhoopStore) async -> Bool {
        #if DEBUG
        if Self.demoWord == "offer" { return true }
        #endif
        return (try? await Figure.offerDue(reader: repo.storeReader(store), today: today)) ?? false
    }

    private func keep(_ who: Figure.Person?) {
        guard who != person else { return }
        person = who
        clips = who.flatMap(FigureClips.load)
        scene = nil
        if who == nil { place = .away; shown = nil; facts = nil }
    }

    /// nil is "nobody", also as the answer to the offer: it is not asked again.
    func choose(_ who: Figure.Person?, _ repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle() else { return false }
        asked += 1
        guard (try? await Figure.choose(who, store: store)) != nil else { return false }
        asks = false
        if who != nil { UserDefaults.standard.removeObject(forKey: Self.leftKey) }
        keep(who)
        await read(repo, poseOnly: true)
        return true
    }

    /// The switch: on brings back who stood there last.
    func switched(_ on: Bool, _ repo: Repository) async -> Bool {
        guard on else { return await choose(nil, repo) }
        guard let store = await repo.storeHandle(), let who = try? await Figure.lastPerson(store) else { return false }
        return await choose(who, repo)
    }

    // MARK: Coming and going

    /// Walks in the first time of a day where it has the clips for it, else it stands there; then it reacts to the day.
    func come() {
        guard comes, place == .away || place == .leaving else { return }
        let first = UserDefaults.standard.string(forKey: Self.cameKey) != today
        UserDefaults.standard.set(today, forKey: Self.cameKey)
        scene = nil
        place = first && moves && clips != nil && place == .away ? .coming : .standing
        if place == .standing { perform() }
    }

    /// A card it spoke was put away or opened: it comes again with the next message and has no sentence of its own today.
    func heard() { UserDefaults.standard.set(today, forKey: Self.leftKey) }

    func leave() {
        guard place == .standing || place == .coming else { return }
        place = .leaving
    }

    func done(_ act: FigureAct) {
        switch (act.what, place) {
        case (.enter, .coming):
            place = .standing
            perform()
        case (.leave, .leaving): place = .away
        case (.gesture, _): if act.turn == turn { over = turn }
        default: break
        }
    }

    /// A tap plays the next gesture that fits the day.
    func tapped() {
        if place == .standing { perform(tapped: true) }
    }

    /// Its own sentence was put away: the conversation ledger keeps that.
    func putAway(_ repo: Repository) {
        guard let id = shown?.entryId else { return }
        shown?.sentence = nil
        Task {
            guard let store = await repo.storeHandle() else { return }
            await ConversationLedger.Book(store: store).putAway(id)
        }
    }

    // MARK: Test builds

    #if DEBUG
    /// `--demo-figure svea|grist|marv` chooses one in the demo's own store, `offer` shows the question, `marv:night2` shows one of the pictures,
    /// `marv:night2:bedtimeTarget` under a message of that kind, `marv::bedtimeTarget`
    /// with the picture of the day, `marv:play-cheer` plays that gesture at every place (`Figure.Gesture`).
    private static let demoWord: String? = {
        let args = CommandLine.arguments
        guard args.contains("--demo-seed"), let i = args.firstIndex(of: "--demo-figure"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()
    private static let demoParts = demoWord?.components(separatedBy: ":") ?? []
    private static let demoLook = demoParts.count > 1 && !demoParts[1].isEmpty ? demoParts[1] : nil
    private static let demoGesture = demoLook.flatMap { $0.hasPrefix("play-") ? Figure.Gesture(rawValue: String($0.dropFirst(5))) : nil }
    /// Stands alone on Today, whatever the hour and the demo's days would say.
    static let demoMessage = demoParts.count > 2
        ? TodayMessages.Item(id: "demo.\(demoWord ?? "")", kind: demoParts[2], title: "A message for the photo", body: "The figure says it, with a few words of its own below.")
        : nil
    private var demoDone = false

    private func demo(_ store: WhoopStore) async {
        guard !demoDone, let word = Self.demoWord else { return }
        demoDone = true
        UserDefaults.standard.removeObject(forKey: Self.cameKey)
        UserDefaults.standard.removeObject(forKey: Self.leftKey)
        if let who = Figure.Person(rawValue: String(word.prefix { $0 != ":" })) { try? await Figure.choose(who, store: store) }
    }
    #endif
}

/// The figure at the right of Today's message, its soles on the card's lower edge.
struct TodayFigureView: View {
    @ObservedObject var figure: TodayFigure
    /// Its middle from the right edge of the page's content, and what the card beside it leaves free.
    static let middle: CGFloat = 28, room: CGFloat = 76
    private static let width: CGFloat = 60
    @State private var onScreen = true

    var body: some View {
        if figure.place != .away, let person = figure.person, let shown = figure.shown, let still = figure.still {
            FigureStage(person: person, outfit: shown.outfit, still: still, act: figure.act, moves: figure.moves && onScreen, onDone: figure.done)
                .frame(width: Self.width, height: FigureStage.height)
                .contentShape(Rectangle())
                .onTapGesture { figure.tapped() }
                .forgeTracksOnScreen($onScreen)
                .offset(x: Self.width / 2 - Self.middle)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Choosing

/// The three to choose from, as pictures with their names. Nobody is not among them: that is the switch, or the offer's button.
struct FigureChoices: View {
    let chosen: Figure.Person?
    /// The edge of the chosen one: the theme's accent, or the setup's own.
    var ring = ForgeColor.accent
    let onChoose: (Figure.Person) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 2 : 3)
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Figure.Person.allCases, id: \.self) { tile($0) }
        }
    }

    private func tile(_ who: Figure.Person) -> some View {
        let isOn = who == chosen
        return Button { onChoose(who) } label: {
            VStack(spacing: 6) {
                Image(who.still(.calm)).resizable().scaledToFit()
                    .frame(height: 96).frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
                Text(verbatim: who.name).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
            .overlay { RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).strokeBorder(ring, lineWidth: isOn ? 2 : 0) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Asked once, after the first full week, and only where no message stands.
struct FigureOfferCard: View {
    @EnvironmentObject private var repo: Repository
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: Figure.askTitle.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: Figure.askText.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            FigureChoices(chosen: nil) { choose($0) }
            Button { choose(nil) } label: {
                Text(verbatim: Figure.askNo.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if failed { FigureNotSaved() }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func choose(_ who: Figure.Person?) {
        Task { failed = await !TodayFigure.shared.choose(who, repo) }
    }
}

/// The one switch, on Settings › Appearance and on the Extras page: off, nobody stands anywhere; on, who it is.
struct FigureExtraRow: View {
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var figure = TodayFigure.shared
    /// What was just asked for, until it is kept.
    @State private var wanted: Bool?
    @State private var failed = false

    private var isOn: Binding<Bool> {
        Binding(get: { wanted ?? (figure.person != nil) }, set: { on in
            wanted = on
            Task {
                failed = await !figure.switched(on, repo)
                wanted = nil
            }
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForgeExtraRow(symbol: "figure.stand", hue: .orange, title: String(localized: "The figure"),
                          text: String(localized: "Keeps you company on Today, beside your medals and after a workout. Now and then it says a sentence. Turned off, it is gone everywhere."),
                          isOn: isOn)
                // One answer after the other: two at once could be kept in the wrong order.
                .disabled(wanted != nil)
            if let person = figure.person {
                FigureChoices(chosen: person) { who in Task { failed = await !figure.choose(who, repo) } }
                    .padding(.horizontal, 16).padding(.bottom, 12)
            }
            if failed { FigureNotSaved().padding(.horizontal, 16).padding(.bottom, 12) }
        }
        .task { await figure.readFacts(repo, again: false) }
    }
}

private struct FigureNotSaved: View {
    var body: some View {
        Text("This could not be saved. Try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
    }
}
#endif
