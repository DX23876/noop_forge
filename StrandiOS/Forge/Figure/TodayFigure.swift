#if os(iOS)
import SwiftUI
import UIKit
import StrandCore
import StrandDesign
import WhoopStore

/// The figure on Today: who was chosen, how they stand, and whether they are there. It speaks the advice of the day, or,
/// on a day without a message, a sentence of its own; never both, and once one of its messages was put away it says nothing of
/// its own that day. Every rule about what it says is the core's (`Figure`, `MessageKinds.figureSays`).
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
    @Published private(set) var taps = 0
    /// Taps on a still picture: each shows the next one of its pose or outfit.
    @Published private(set) var looks = 0
    private var clips: FigureClips?

    /// The day it walked in: later that day it simply stands there.
    private static let cameKey = "figure.cameDay"
    /// The day a message it spoke was put away.
    private static let leftKey = "figure.leftDay"
    private var today: String { Repository.localDayKey(Date()) }

    /// The picture it stands in now.
    var still: String? {
        guard let person, let shown else { return nil }
        #if DEBUG
        if let word = Self.demoLook { return "figure_\(person.rawValue)_\(word)" }
        #endif
        return person.still(shown.pose, shown.outfit, turn: Figure.turn(on: today) + looks)
    }

    /// A few words of its own under a message it says.
    func remark(_ card: TodayMessages.Card) -> String? {
        guard card.spoken, !card.isFigure, let person, let shown, !shown.quiet else { return nil }
        return Figure.remark(card.kind, by: person, on: today)?.words
    }

    var act: FigureAct {
        switch place {
        case .coming: return FigureAct(what: .enter)
        case .leaving: return FigureAct(what: .leave)
        case .away, .standing: return taps == 0 ? FigureAct(what: .stand) : FigureAct(what: .gesture, turn: taps)
        }
    }

    /// Reduce Motion and Low Power Mode show the still picture and nothing else.
    var moves: Bool { !UIAccessibility.isReduceMotionEnabled && !ProcessInfo.processInfo.isLowPowerModeEnabled && clips != nil }

    private var heardToday: Bool { UserDefaults.standard.string(forKey: Self.leftKey) == today }
    /// Somebody was chosen, and how they stand is known.
    var comes: Bool { person != nil && shown != nil }

    // MARK: Reading

    /// - Parameter poseOnly: a message stands on Today, so only the pose is asked for and the sentence of the day stays free.
    func read(_ repo: Repository, poseOnly: Bool) async {
        guard PageReady.figure, let store = await repo.storeHandle() else { return }
        #if DEBUG
        await demo(store)
        #endif
        // Not readable is not "nobody": what stood there stays.
        let who: Figure.Person?
        do { who = try await Figure.person(store) } catch { return }
        guard let who else {
            keep(nil)
            asks = await offers(repo, store)
            return
        }
        asks = false
        keep(who)
        guard let advice = repo.trainingGuidance?.forFigure else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = Int(Date().timeIntervalSince1970)
        // What cannot be read (a pause, a plan) may be a reason to keep quiet: then nobody stands there.
        guard let facts = try? await Figure.facts(reader: repo.storeReader(store), advice: advice, now: now, calendar: calendar,
                                                  dismissedDetectedSpans: repo.dismissedDetectedWorkoutSpans),
              let read = try? await Figure.now(facts, store: store, today: today, now: now, poseOnly: poseOnly || heardToday) else { return }
        if shown != read { shown = read }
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
        if who == nil { place = .away; shown = nil }
    }

    /// nil is "nobody", also as the answer to the offer: it is not asked again.
    func choose(_ who: Figure.Person?, _ repo: Repository) async -> Bool {
        guard let store = await repo.storeHandle(), (try? await Figure.choose(who, store: store)) != nil else { return false }
        asks = false
        if who != nil { UserDefaults.standard.removeObject(forKey: Self.leftKey) }
        keep(who)
        await read(repo, poseOnly: true)
        return true
    }

    // MARK: Coming and going

    /// Walks in the first time of a day, later that day it stands there.
    func come() {
        guard comes, place == .away || place == .leaving else { return }
        let first = UserDefaults.standard.string(forKey: Self.cameKey) != today
        UserDefaults.standard.set(today, forKey: Self.cameKey)
        taps = 0
        looks = 0
        place = first && moves && place == .away ? .coming : .standing
    }

    /// A card it spoke was put away or opened: it comes again with the next message and has no sentence of its own today.
    func heard() { UserDefaults.standard.set(today, forKey: Self.leftKey) }

    func leave() {
        guard place == .standing || place == .coming else { return }
        place = .leaving
    }

    func done(_ act: FigureAct) {
        switch (act.what, place) {
        case (.enter, .coming): place = .standing
        case (.leave, .leaving): place = .away
        default: break
        }
    }

    /// A tap plays the gesture of its pose once more; who sits, wears an outfit or has no clips shows the next picture.
    func tapped() {
        guard place == .standing, let shown, let person else { return }
        if moves, !person.leaving(shown.pose, shown.outfit).isEmpty { taps += 1 } else { looks += 1 }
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
    /// with the picture of the day.
    private static let demoWord: String? = {
        let args = CommandLine.arguments
        guard args.contains("--demo-seed"), let i = args.firstIndex(of: "--demo-figure"), i + 1 < args.count else { return nil }
        return args[i + 1]
    }()
    private static let demoParts = demoWord?.components(separatedBy: ":") ?? []
    private static let demoLook = demoParts.count > 1 && !demoParts[1].isEmpty ? demoParts[1] : nil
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

    var body: some View {
        if figure.place != .away, let person = figure.person, let shown = figure.shown, let still = figure.still {
            FigureStage(person: person, pose: shown.pose, outfit: shown.outfit, still: still, act: figure.act, moves: figure.moves, onDone: figure.done)
                .frame(width: Self.width, height: FigureStage.height)
                .contentShape(Rectangle())
                .onTapGesture { figure.tapped() }
                .offset(x: Self.width / 2 - Self.middle)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Choosing

/// The three to choose from, as pictures with their names, and "None" where that is a choice.
struct FigureChoices: View {
    let chosen: Figure.Person?
    /// In Extras nobody is a choice of its own; the offer has a button for it.
    var none = false
    let onChoose: (Figure.Person?) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize.isAccessibilitySize ? 2 : none ? 4 : 3)
        LazyVGrid(columns: columns, spacing: 10) {
            if none { tile(nil) }
            ForEach(Figure.Person.allCases, id: \.self) { tile($0) }
        }
    }

    private func tile(_ who: Figure.Person?) -> some View {
        let isOn = none && who == chosen
        return Button { onChoose(who) } label: {
            VStack(spacing: 6) {
                Group {
                    if let who {
                        Image(who.still(.calm)).resizable().scaledToFit()
                    } else {
                        Image(systemName: "minus").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.tertiary)
                    }
                }
                .frame(height: 96).frame(maxWidth: .infinity)
                .accessibilityHidden(true)
                Group {
                    if let who { Text(verbatim: who.name) } else { Text("None") }
                }
                .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
            .overlay { RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).strokeBorder(ForgeColor.accent, lineWidth: isOn ? 2 : 0) }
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

/// The figure's place on the Extras page: who stands on Today, or nobody.
struct FigureExtraRow: View {
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var figure = TodayFigure.shared
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "figure.stand").font(ForgeFont.bodyStrong).foregroundStyle(AppleInspiredColorRole.orange.menuColor)
                    .frame(minWidth: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("The figure").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text("Stands beside the message on Today and says one sentence now and then. It is often silent.")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            FigureChoices(chosen: figure.person, none: true) { who in Task { failed = await !figure.choose(who, repo) } }
            if failed { FigureNotSaved() }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .task { await figure.read(repo, poseOnly: true) }
    }
}

private struct FigureNotSaved: View {
    var body: some View {
        Text("This could not be saved. Try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
    }
}
#endif
