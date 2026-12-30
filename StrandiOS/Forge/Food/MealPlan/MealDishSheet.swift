#if os(iOS)
import SwiftUI
import StrandCore

/// A planned dish opened: how much of it, what goes in, how it is made, and the way to take it off the plan. The amounts
/// follow the portions and the wearer's units.
struct MealDishSheet: View {
    let model: MealPlanModel
    let id: String
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @Environment(\.dismiss) private var dismiss

    private var item: MealPlanBook.Item? { model.day?.items.first { $0.id == id } }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let item, let dish = item.dish {
                    VStack(alignment: .leading, spacing: ForgeSpacing.cardGapDetail) {
                        head(item, dish)
                        portions(item)
                        ingredients(item, dish)
                        if let recipe = self.recipe(dish) { steps(recipe) }
                        Button(role: .destructive, action: remove) {
                            Text("Take it off the plan").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.destructive)
                                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).disabled(model.busy)
                    }
                    .padding(.horizontal, ForgeSpacing.gutterDetail).padding(.vertical, 16)
                }
            }
            .background(ForgeBackground(tab: .nutrition))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            // The meal is gone from the plan, or its dish is: nothing is left to show here.
            .onChange(of: item?.dish == nil) { _, gone in if gone { dismiss() } }
        }
    }

    private var title: String { FoodText.meal(item.flatMap { FoodLog.MealKind(rawValue: $0.row.slot) } ?? .snack) }
    private func recipe(_ dish: MealPlanner.Dish) -> MealRecipes.Recipe? { dish.source == .recipe ? MealRecipes.recipe(dish.sourceId) : nil }

    private func head(_ item: MealPlanBook.Item, _ dish: MealPlanner.Dish) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let motif = MealPlanShow.motif(dish) { FoodMealPicture(source: .motif(motif), height: 160) }
            Text(verbatim: dish.name).font(ForgeFont.largeTitle).foregroundStyle(ForgeColor.text)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: [MealPlanText.source(dish.source).words, recipe(dish).map { MealPlanText.minutes($0.minutes).words }]
                .compactMap { $0 }.joined(separator: " · "))
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func portions(_ item: MealPlanBook.Item) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Stepper {
                Text(verbatim: MealPlanText.servings(item.row.servings).words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
            } onIncrement: {
                change(item, by: 0.25)
            } onDecrement: {
                change(item, by: -0.25)
            }
            Text("\(FoodText.kcal(item.totals.kcal)) kcal · \(FoodText.grams(item.totals.proteinG)) g protein")
                .font(ForgeFont.body).monospacedDigit().foregroundStyle(ForgeColor.text)
            Text("\(FoodText.grams(item.totals.carbsG)) g carbs · \(FoodText.grams(item.totals.fatG)) g fat")
                .font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            if let refusal = model.refusal, refusal.item == id { MealNote(text: refusal.text) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(padding: 16)
    }

    private func ingredients(_ item: MealPlanBook.Item, _ dish: MealPlanner.Dish) -> some View {
        let rows = MealPlanShow.ingredients(dish, servings: item.row.servings, imperial: unitSystemRaw == UnitSystem.imperial.rawValue) { $0.words }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Ingredients").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: row.name).foregroundStyle(ForgeColor.text)
                    Spacer(minLength: 8)
                    Text(verbatim: row.amount.words).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                        .multilineTextAlignment(.trailing)
                }
                .font(ForgeFont.body)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(padding: 16)
    }

    private func steps(_ recipe: MealRecipes.Recipe) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How to make it").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(verbatim: "\(i + 1)").font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.nutritionInk)
                        .frame(minWidth: 16, alignment: .leading)
                    Text(verbatim: step.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(padding: 16)
    }

    private func change(_ item: MealPlanBook.Item, by step: Double) {
        Task { await model.stepServings(item, by: step) }
    }
    private func remove() { Task { await model.remove(id) } }
}
#endif
