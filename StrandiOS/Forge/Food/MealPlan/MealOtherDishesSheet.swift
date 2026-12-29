#if os(iOS)
import SwiftUI
import StrandCore

/// Other dishes for one planned meal, the best one first, each already in the portion that suits the rest of the day.
struct MealOtherDishesSheet: View {
    let model: MealPlanModel
    let id: String
    @Environment(\.dismiss) private var dismiss
    @State private var phase = MealPlanModel.Phase.loading
    @State private var meals: [MealPlanner.Meal] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    switch phase {
                    case .loading: ForgeStateLine(.loading(lines: 4)).padding(16)
                    case .failed: ForgeStateLine(.failed(retry: { Task { await read() } })).padding(16)
                    case .ready where meals.isEmpty:
                        ForgeStateLine(.empty(String(localized: "No other dish suits this meal and what you leave out."))).padding(16)
                    case .ready:
                        ForEach(Array(meals.enumerated()), id: \.element.dish.id) { i, meal in
                            if i > 0 { ForgeRowDivider(inset: 84) }
                            row(meal)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(padding: 0)
                .padding(.horizontal, ForgeSpacing.gutterDetail).padding(.vertical, 16)
            }
            .background(ForgeBackground(tab: .nutrition))
            .navigationTitle("Another dish")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task { await read() }
    }

    private func row(_ meal: MealPlanner.Meal) -> some View {
        Button { pick(meal) } label: {
            HStack(spacing: 12) {
                FoodThumbnail(motif: MealPlanShow.motif(meal.dish), size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: meal.dish.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                    Text(verbatim: MealPlanFacts.line(servings: meal.servings, totals: .of(meal.dish, meal.servings)))
                        .font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                    if meal.dish.source != .recipe {
                        Text(verbatim: MealPlanText.source(meal.dish.source).words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(model.busy)
    }

    private func read() async {
        phase = .loading
        guard let found = await model.alternatives(id) else { phase = .failed; return }
        meals = found
        phase = .ready
    }

    private func pick(_ meal: MealPlanner.Meal) {
        Task {
            await model.swap(id, to: meal)
            dismiss()
        }
    }
}
#endif
