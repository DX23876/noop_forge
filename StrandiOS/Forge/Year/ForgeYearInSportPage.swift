#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// The year in sport (`YearInSport`): one card at a time, each with its picture, and every card can leave the phone as a
/// picture the wearer has seen first. Android draws the same cards (`ForgeYearInSportPage` in Kotlin).
///
/// Analysis migration required: no.
struct ForgeYearInSportPage: View {
    @FollowsSettings("profile.sex") private var followed
    @WatchedRepository(.data(.workouts), .data(.strength)) private var repo: Repository
    /// The year asked for; nil opens with the one that has something to show.
    @State private var asked: Int?
    @State private var year: YearInSport?
    @State private var deck: YearSportDeck?
    @State private var failed = false
    @State private var attempt = 0
    @State private var index = 0
    @State private var sharing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(year: Int? = nil) { _asked = State(initialValue: year) }

    private struct Key: Equatable { let year: Int?, attempt: Int, data: Repository.DataReloadKey }

    /// The year alone while its cards are there: the first of them carries the whole name, large, on its picture.
    private var heading: String {
        guard let deck else { return AppPages.title(.yearInSport) }
        return deck.empty == nil ? String(deck.year) : deck.title
    }

    var body: some View {
        ScrollViewReader { proxy in
            ForgePlainPage(title: heading, tab: .training, refresh: { await load() }) {
                if let deck {
                    if deck.years.count > 1 || (deck.years.first.map { $0 != deck.year } ?? false) { years(deck) }
                    if let empty = deck.empty {
                        ForgeStateLine(.tooLittle(empty, have: deck.have, need: deck.need)).forgeCard()
                    } else if deck.cards.indices.contains(index) {
                        cards(deck, proxy)
                    }
                    if failed { failure }
                } else if failed {
                    failure.forgeCard()
                } else {
                    ForgePageLoading(cards: 2)
                }
            }
        }
        .task(id: Key(year: asked, attempt: attempt, data: repo.reloadKey(.workouts, .strength))) { await load() }
        .sheet(isPresented: $sharing) { shareSheet }
    }

    private var failure: some View { ForgeStateLine(.failed { attempt += 1 }) }

    // MARK: Parts

    private func years(_ deck: YearSportDeck) -> some View {
        let shown = deck.years.contains(deck.year) ? deck.years : [deck.year] + deck.years
        return Picker("Year", selection: Binding(get: { deck.year }, set: { asked = $0; index = 0 })) {
            ForEach(shown, id: \.self) { Text(verbatim: String($0)).tag($0) }
        }
        .modifier(YearPickerLook(few: shown.count <= 4))
    }

    @ViewBuilder private func cards(_ deck: YearSportDeck, _ proxy: ScrollViewProxy) -> some View {
        let card = deck.cards[index]
        VStack(alignment: .leading, spacing: 14) {
            YearSportCardView(card: card)
                .id(card.id)
                .transition(.opacity)
                .contentShape(Rectangle())
                .simultaneousGesture(swipe(deck, proxy))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { steps(deck, proxy) }
                VStack(spacing: 8) { steps(deck, proxy) }
            }
            Button { sharing = true } label: {
                Label("Share a picture", systemImage: "square.and.arrow.up").font(ForgeFont.calloutStrong).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.noopProminent).noopTint(ForgeColor.trainingAccent)
            if let note = deck.undecided {
                Text(verbatim: note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .id("deck")
    }

    @ViewBuilder private func steps(_ deck: YearSportDeck, _ proxy: ScrollViewProxy) -> some View {
        Button { go(-1, deck, proxy) } label: { Text("Back").font(ForgeFont.calloutStrong).frame(maxWidth: .infinity, minHeight: 32) }
            .buttonStyle(.noopBordered).noopTint(ForgeColor.secondary).disabled(index == 0)
        Text(verbatim: String(localized: "\(index + 1) of \(deck.cards.count)"))
            .font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.secondary).fixedSize()
        Button { go(1, deck, proxy) } label: { Text("Next").font(ForgeFont.calloutStrong).frame(maxWidth: .infinity, minHeight: 32) }
            .buttonStyle(.noopBordered).noopTint(ForgeColor.secondary).disabled(index == deck.cards.count - 1)
    }

    /// Sideways to the next card; not from the screen's edge, where the same movement leaves the page.
    private func swipe(_ deck: YearSportDeck, _ proxy: ScrollViewProxy) -> some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .global).onEnded { drag in
            let x = drag.translation.width
            guard drag.startLocation.x > 32, abs(x) > 60, abs(x) > 2 * abs(drag.translation.height) else { return }
            go(x < 0 ? 1 : -1, deck, proxy)
        }
    }

    private func go(_ step: Int, _ deck: YearSportDeck, _ proxy: ScrollViewProxy) {
        let next = index + step
        guard deck.cards.indices.contains(next) else { return }
        StrandHaptic.selection.play()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            index = next
            proxy.scrollTo("deck", anchor: .top)
        }
    }

    // MARK: Sharing

    @ViewBuilder private var shareSheet: some View {
        if let year, let deck, deck.cards.indices.contains(index) {
            let shown = deck.cards[index], plain = YearSportDeck(year.forSharing(includeHealth: false), sex: YearSportReader.sex)
            let whole = YearSportDeck(year.forSharing(includeHealth: true), sex: YearSportReader.sex)
            ForgeShareSheet(title: deck.title, fileName: "forge-year-\(deck.year)",
                            options: shown.isHealth ? [ForgePictureOption(id: "health", label: deck.shareHealth, startsOn: false)] : [],
                            note: deck.shareNote) { on, format in
                let shared = on.contains("health") ? whole : plain
                // A card that may not leave the phone is not in the shared year: the cover stands in for it.
                if let card = shared.cards.first(where: { $0.id == shown.id }) ?? shared.cards.first {
                    YearSportPicture(deck: shared, card: card, format: format)
                }
            }
        }
    }

    // MARK: Reading

    private func load() async {
        let demo = YearSportReader.demo
        if demo == "loading" { return }
        if demo == "failed" { failed = true; return }
        do {
            guard let read = try await YearSportReader.year(repo, demo == "empty" ? 2001 : asked) else { failed = true; return }
            guard !Task.isCancelled else { return }
            let made = YearSportDeck(read, sex: YearSportReader.sex)
            if made.year != deck?.year { index = made.cards.firstIndex { $0.id == demo } ?? 0 }
            index = min(index, max(0, made.cards.count - 1))
            (year, deck, failed) = (read, made, false)
        } catch {
            guard !Task.isCancelled else { return }
            failed = true
        }
    }
}

/// Up to four years stand beside each other, more go into a menu.
private struct YearPickerLook: ViewModifier {
    let few: Bool
    func body(content: Content) -> some View {
        if few { content.pickerStyle(.segmented) } else { content.pickerStyle(.menu).tint(ForgeColor.accent) }
    }
}
#endif
