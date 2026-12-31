#if os(iOS)
import SwiftUI
import StrandCore
import StrandAnalytics

/// The plan for what the day still leaves (`MealPlanBook`): today and tomorrow, each meal with its dish, what the wearer leaves
/// out, and the way to the shopping list. Nothing here is logged without a tap.
///
/// Analysis migration required: no.
struct ForgeMealPlanPage: View {
    @WatchedRepository(.data(.food)) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model = MealPlanModel()
    @State private var sheet: Sheet?

    enum Sheet: Identifiable, Hashable {
        case dish(String), other(String), leaveOut, goal
        var id: Self { self }
    }

    var body: some View {
        ForgePlainPage(title: AppPages.title(.mealPlan), tab: .nutrition, refresh: { await model.read() }) {
            Picker("Day", selection: $model.when) {
                Text("Today").tag(MealPlanModel.When.today)
                Text("Tomorrow").tag(MealPlanModel.When.tomorrow)
            }
            .pickerStyle(.segmented).labelsHidden()
            content
        }
        .animation(reduceMotion ? nil : .smooth, value: model.day)
        .strandHaptic(.success, trigger: model.eatenHere)
        .task {
            await model.open(repo: repo, profile: Repository.analyticsProfile(profile))
            // Left open past the change of day, the page would say it could not be read.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, model.isOfAnotherDay else { continue }
                await model.open(repo: repo, profile: Repository.analyticsProfile(profile))
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active, model.phase != .loading { Task { await model.read() } } }
        .sheet(item: $sheet, onDismiss: sheetClosed) { shown in
            switch shown {
            case .dish(let id): MealDishSheet(model: model, id: id)
            case .other(let id): MealOtherDishesSheet(model: model, id: id)
            case .leaveOut: MealLeaveOutSheet(model: model)
            case .goal: FoodDataSettingsView().environmentObject(repo)
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let day = model.day {
            MealPlanDayCard(model: model, day: day, setGoal: { sheet = .goal }, leaveOut: { sheet = .leaveOut })
            // What was read before stays; that it could not be read again stands under it.
            if model.phase == .failed { failed }
            ForEach(day.items) { item in
                MealPlanItemCard(model: model, item: item, openDish: { sheet = .dish(item.id) }, otherDish: { sheet = .other(item.id) })
            }
            rows
            MealPlanFoot(day: day)
        } else if model.phase == .loading {
            ForgePageLoading(cards: 3)
        } else {
            failed
        }
    }

    private var failed: some View {
        ForgeStateLine(.failed(retry: { Task { await model.read() } })).forgeCard(padding: 16)
    }

    private var rows: some View {
        ForgeGroup {
            Button { sheet = .leaveOut } label: {
                MealPlanRowLabel(title: String(localized: "What you leave out"), detail: leftOut)
            }
            .buttonStyle(.plain)
            if PageReady.shoppingList, model.hasShopping {
                ForgeRowDivider(inset: 16)
                NavigationLink(value: ForgeRoute.shoppingList) {
                    MealPlanRowLabel(title: AppPages.title(.shoppingList), detail: String(localized: "What the planned meals need"))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var leftOut: String {
        let chosen = MealExclusions.Diet.allCases.filter(model.exclusions.diets.contains).map { MealPlanText.diet($0).words } + model.exclusions.foods
        return chosen.isEmpty ? String(localized: "Nothing so far") : chosen.joined(separator: ", ")
    }

    /// A goal set in the food settings and what is left out now count here at once.
    private func sheetClosed() {
        Task {
            if model.day?.state == .noGoal { await model.open(repo: repo, profile: Repository.analyticsProfile(profile)) } else { await model.read() }
        }
    }
}

/// A row that leads on: its name, what stands behind it and the arrow.
private struct MealPlanRowLabel: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(verbatim: detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Which own dishes were left out, how far the figures can be trusted, the word about allergies and where the values come from.
private struct MealPlanFoot: View {
    let day: MealPlanBook.Day

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let unknown = MealPlanText.unknown(day.unknownDishes) { Text(verbatim: unknown.words) }
            Text(verbatim: MealPlanText.estimate.words)
            Text(verbatim: MealPlanText.allergy.words)
            Text("Source: German Nutrient Database (BLS 4.0), Max Rubner-Institut, CC BY 4.0.")
        }
        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
    }
}
#endif
