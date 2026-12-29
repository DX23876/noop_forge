#if os(iOS)
import SwiftUI
import StrandCore

/// What the planned meals of today and tomorrow need, by kind of food and in the wearer's units. A tick keeps until the list
/// needs more of it.
///
/// Analysis migration required: no.
struct ForgeShoppingListPage: View {
    @WatchedRepository(.data(.food)) private var repo: Repository
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @State private var model = ShoppingListModel()

    var body: some View {
        ForgePlainPage(title: AppPages.title(.shoppingList), tab: .nutrition, refresh: { await model.read() }) {
            if model.needs.isEmpty {
                Group {
                    switch model.phase {
                    case .loading: ForgePageLoading(cards: 3)
                    case .failed: ForgeStateLine(.failed(retry: again)).forgeCard(padding: 16)
                    case .ready: empty
                    }
                }
            } else {
                Text(verbatim: headline).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(model.groups) { group in
                    ShoppingGroupCard(group: group, imperial: unitSystemRaw == UnitSystem.imperial.rawValue) { need in
                        Task { await model.tick(need) }
                    }
                }
                if model.notKept { MealNote(text: MealPlanText.refusal(.notSaved).words) }
                if model.phase == .failed { ForgeStateLine(.failed(retry: again)).forgeCard(padding: 16) }
                Text(verbatim: MealPlanText.shoppingNote.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            }
        }
        .strandHaptic(.selection, trigger: model.ticks)
        .task { await model.open(repo: repo) }
    }

    private var headline: String {
        model.needs.allSatisfy(\.ticked) ? String(localized: "Everything is ticked.")
                                         : String(localized: "For the meals planned today and tomorrow.")
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image("msg_mealplan_pot").resizable().scaledToFill()
                .frame(maxWidth: .infinity).frame(height: 150)
                .clipShape(.rect(cornerRadius: ForgeRadius.inner))
                .accessibilityHidden(true)
            Text("Nothing to buy. The list fills itself from the meals you plan.").font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            if PageReady.mealPlan {
                NavigationLink(value: ForgeRoute.mealPlan) {
                    Text(verbatim: AppPages.title(.mealPlan)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.nutritionInk)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(padding: 16)
    }

    private func again() { Task { await model.read() } }
}

/// One kind of food: its picture and name, and a line to tick for each thing.
private struct ShoppingGroupCard: View {
    let group: ShoppingListModel.Group
    let imperial: Bool
    let tick: (MealPlanBook.Need) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                FoodThumbnail(motif: group.motif, size: 40)
                Text(verbatim: group.motif.map(FoodText.motif) ?? String(localized: "Everything else")).font(ForgeFont.cardTitle)
                    .foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 6)
            ForEach(group.needs) { need in
                Button { tick(need) } label: { line(need) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(need.ticked ? .isSelected : [])
            }
        }
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(padding: 0)
    }

    private func line(_ need: MealPlanBook.Need) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: need.ticked ? "checkmark.circle.fill" : "circle").font(.title3)
                .foregroundStyle(need.ticked ? ForgeColor.nutritionInk : ForgeColor.tertiary)
                .frame(minWidth: 40).accessibilityHidden(true)
            Text(verbatim: need.name).foregroundStyle(need.ticked ? ForgeColor.secondary : ForgeColor.text).strikethrough(need.ticked)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Text(verbatim: MealAmount.phrase(need.grams, unit: need.unit, imperial: imperial, shopping: true).words).monospacedDigit()
                .foregroundStyle(ForgeColor.secondary).multilineTextAlignment(.trailing)
        }
        .font(ForgeFont.body)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}
#endif
