#if os(iOS)
import SwiftUI
import StrandCore

/// The rest of today: the wearer's own dishes that fit what the day still leaves (`FoodIdeas`), pots with portions left and
/// kept meals, one tap logs one; under them the way to the plan of the open meals (`MealPlanShow.card`). Shown only while
/// one of the two has something to say, so the page never holds an empty card.
struct FoodRestOfTodayCard: View {
    let ideas: [FoodIdea]
    /// Nil while it is being read, and where the plan has no place on this page.
    let plan: MealPlanShow.Card?
    let log: (FoodIdea) async -> Void
    /// The page reads again after each one, so a quick second press would log it twice.
    @State private var logging = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !ideas.isEmpty {
                Text("Your own dishes that fit what is left today.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                ForEach(ideas) { idea in
                    FoodIdeaRow(idea: idea) {
                        guard !logging else { return }
                        logging = true
                        Task { await log(idea); logging = false }
                    }
                }
            }
            if let plan, plan.shown {
                if !ideas.isEmpty { Divider() }
                NavigationLink(value: ForgeRoute.mealPlan) { FoodPlanItRow(plan: plan) }.buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(padding: 16)
    }
}

/// The way to the plan: what is planned next, or that the open meals can be planned.
private struct FoodPlanItRow: View {
    let plan: MealPlanShow.Card

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.nutritionInk)
                Text(verbatim: detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var title: LocalizedStringKey { plan.planned.isEmpty ? "Plan it" : "Open the plan" }
    private var detail: String {
        guard let next = plan.planned.first else { return String(localized: "Meals for what your goal still leaves, with a shopping list") }
        return FoodText.meal(FoodLog.MealKind(rawValue: next.slot) ?? .snack) + ": " + next.name
    }
}

private struct FoodIdeaRow: View {
    let idea: FoodIdea
    let log: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            FoodThumbnail(motif: idea.motif)
            VStack(alignment: .leading, spacing: 2) {
                Text(idea.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).lineLimit(2)
                Text(detail).font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            }
            Spacer(minLength: 8)
            Button("Log \(idea.name)", systemImage: "plus.circle.fill", action: log)
                .labelStyle(.iconOnly).font(.title2).tint(ForgeColor.nutritionInk)
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityElement(children: .contain)
    }

    private var detail: String {
        let energy = String(localized: "\(FoodText.kcal(idea.kcal)) kcal · \(FoodText.grams(idea.proteinG)) g protein")
        guard idea.kind == .pot else { return energy }
        return (idea.servings < 1 ? String(localized: "Half a portion") : String(localized: "1 portion")) + " · " + energy
    }
}

extension ForgeFoodModel {
    /// What fits today, from what the page already holds; empty on another day and while the day is still being read.
    var ideas: [FoodIdea] {
        guard isToday, let summary, let goal = calories?.kcal else { return [] }
        return FoodIdeas.fitting(pots: pots, meals: savedMeals, leftKcal: goal - eatenKcal,
                                 leftProteinG: macroGoals.map { $0.proteinG - (summary.totals[.proteinG] ?? 0) },
                                 today: summary.entries)
    }

    func log(_ idea: FoodIdea, repo: Repository) async {
        switch idea.kind {
        case .pot:
            guard let pot = pots.first(where: { $0.id == idea.sourceId }) else { return }
            await logPortion(of: pot, servings: idea.servings, at: defaultTime(), meal: nil, repo: repo)
        case .meal:
            guard let meal = savedMeals.first(where: { $0.id == idea.sourceId }) else { return }
            await logSavedMeal(meal, repo: repo)
        }
    }
}
#endif
