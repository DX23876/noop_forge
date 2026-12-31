#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// Every route of the wearer, planned or taken: searched, by sport, and in the order they ask for (`RouteShelf`).
///
/// Analysis migration required: no.
struct OwnRoutesPage: View {
    let model: WaysModel
    @State private var wish = RouteShelf.Wish()
    @State private var choice = WaysChoice()
    @State private var answer: WhereIAm.Answer?
    @State private var isLocating = false
    @State private var locator = WhereIAm()
    private let changes = PlannedRouteChanges.shared
    @EnvironmentObject private var repo: Repository
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed

    var body: some View {
        let found = RouteShelf.shown(model.items, asked)
        ForgePlainPage(title: String(localized: "All your routes"), tab: .training) {
            search
            WaysChoiceBar(families: model.own?.families ?? [], years: [], choice: $choice)
            WaysChipRow(label: String(localized: "Order"), items: RouteShelf.Order.allCases.map { .init(id: $0.rawValue, title: RouteShelfText.order($0).words) },
                        chosen: wish.order.rawValue) { id in if let order = RouteShelf.Order(rawValue: id) { sort(by: order) } }
            if isLocating { ProgressView().accessibilityLabel(Text("Looking for where you are")) }
            if let answer { WhereIAmNote(answer: answer, instead: String(localized: "The other orders work without it.")) }
            if found.isEmpty {
                ForgeStateLine(.empty(RouteShelfText.nothing.words)).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else {
                ForgeGroup {
                    LazyVStack(spacing: 0) {
                        ForEach(found) { item in
                            if let way = model.shown[item.id] {
                                if item.id != found.first?.id { ForgeRowDivider(inset: 76) }
                                WayRow(way: way, isFavourite: item.isFavourite, away: away(item))
                            }
                        }
                    }
                }
            }
        }
        // A route opened from here may have been changed, marked or deleted.
        .task(id: changes.count) { await model.loadOwn(repo) }
    }

    private var asked: RouteShelf.Wish {
        var w = wish
        w.family = choice.family?.rawValue
        return w
    }

    private var search: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField("", text: $wish.search, prompt: Text("Search routes").foregroundColor(ForgeColor.secondary))
                .accessibilityLabel(Text("Search routes")).autocorrectionDisabled().submitLabel(.done).foregroundStyle(ForgeColor.text)
            if !wish.search.isEmpty {
                Button { wish.search = "" } label: { Image(systemName: "xmark.circle.fill").tapArea(12) }.accessibilityLabel(Text("Clear"))
            }
        }
        .font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.secondary)
        .padding(.horizontal, 12).frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
    }

    private func away(_ item: RouteShelf.Item) -> String? {
        guard wish.order == .nearest, let from = wish.from, let start = item.start else { return nil }
        return String(localized: "Starts \(RaceUnits.distance(RouteMatch.distance(from, start))) from you")
    }

    /// The nearest first needs to know where the wearer is; asked for only when this order is tapped.
    private func sort(by order: RouteShelf.Order) {
        answer = nil
        guard order == .nearest, wish.from == nil else { wish.order = order; return }
        guard !isLocating else { return }
        isLocating = true
        Task {
            let got = await locator.ask()
            isLocating = false
            if case .here(let place) = got {
                wish.from = place
                wish.order = .nearest
            } else {
                answer = got
            }
        }
    }
}
#endif
