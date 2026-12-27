#if os(iOS)
import SwiftUI
import StrandCore
import WhoopStore

/// What is planned for the shown day, meal by meal, and on today the days ahead with a plan. None of it is counted until
/// the wearer says it was eaten.
struct FoodPlannedCard: View {
    let plan: FoodPlan.Day
    let eatenKcal: Double
    /// False on a day ahead: tomorrow's breakfast has not been eaten.
    let canEat: Bool
    let showsAhead: Bool
    let eat: ([FoodPlanItem]) async -> Void
    let change: (FoodPlanItem) -> Void
    let remove: ([FoodPlanItem]) -> Void
    let open: (String) -> Void
    /// While one meal is being logged, a second tap waits.
    @State private var eating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(plan.meals) { meal in
                if meal.kind != plan.meals.first?.kind { Divider().padding(.vertical, 8) }
                header(meal)
                ForEach(meal.items) { row($0) }
            }
            if !plan.meals.isEmpty {
                Text("With the plan, the day comes to \(FoodText.kcal(eatenKcal + plan.kcal)) kcal.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .padding(.top, 8)
            }
            if showsAhead {
                ForEach(plan.ahead) { ahead in
                    if !plan.meals.isEmpty || ahead.day != plan.ahead.first?.day { Divider().padding(.vertical, 4) }
                    Button { open(ahead.day) } label: {
                        HStack(spacing: 8) {
                            Text(Self.title(ahead.day)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                            Spacer(minLength: 8)
                            Text("\(FoodText.kcal(ahead.kcal)) kcal").font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .forgeCard()
    }

    private func header(_ meal: FoodPlan.Meal) -> some View {
        HStack(spacing: 8) {
            Text(FoodText.meal(meal.kind)).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
            Text("\(FoodText.kcal(meal.totals[.energyKcal])) kcal").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            Spacer(minLength: 8)
            if canEat {
                Button { confirm(meal.items) } label: {
                    Label("Ate it", systemImage: "checkmark")
                        .font(ForgeFont.caption.weight(.semibold)).foregroundStyle(ForgeColor.nutritionInk)
                        .padding(.horizontal, 12).frame(minHeight: 32)
                        .background(ForgeColor.fill, in: .capsule)
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(eating)
                .accessibilityLabel(Text(verbatim: "\(String(localized: "Ate it")), \(FoodText.meal(meal.kind))"))
            }
        }
        .frame(minHeight: 44)
    }

    private func row(_ item: FoodPlanItem) -> some View {
        Menu {
            if canEat { Button("Ate it", systemImage: "checkmark") { confirm([item]) } }
            Button("Change the amount", systemImage: "scalemass") { change(item) }
            Button("Remove", systemImage: "trash", role: .destructive) { remove([item]) }
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(ForgeFont.body).foregroundStyle(ForgeColor.text).lineLimit(2).multilineTextAlignment(.leading)
                    Text([item.portionLabel ?? "\(FoodText.grams(item.grams)) g", item.brand].compactMap { $0 }.joined(separator: " · "))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(FoodText.kcal(FoodPlan.totals(item)[.energyKcal])).font(ForgeFont.body).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(eating)
    }

    private func confirm(_ items: [FoodPlanItem]) {
        guard !eating else { return }
        eating = true
        Task { await eat(items); eating = false }
    }

    private static func title(_ day: String) -> String {
        let today = Repository.logicalDay(.now)
        if let next = Calendar.current.date(byAdding: .day, value: 1, to: today), day == Repository.localDayKey(next) {
            return String(localized: "Tomorrow")
        }
        return FoodDayPicker.title(day)
    }
}
#endif
