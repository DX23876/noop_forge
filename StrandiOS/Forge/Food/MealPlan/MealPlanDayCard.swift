#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// How the day stands: what is eaten and planned against the goal, the day's own sentence and the one step that helps now.
/// Every state of `MealPlanBook.State` has its own way on.
struct MealPlanDayCard: View {
    @FollowsSettings("clockFormatPreference") private var followed
    let model: MealPlanModel
    let day: MealPlanBook.Day
    let setGoal: () -> Void
    let leaveOut: () -> Void

    /// Told calmly where no plan is made at all: no figures beside a fasting day or a missing goal.
    private var showsFigures: Bool { day.goal != nil && day.state != .fastingDay }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if day.state == .empty {
                Image("msg_mealplan_fridge").resizable().scaledToFill()
                    .frame(maxWidth: .infinity).frame(height: 150)
                    .clipShape(.rect(cornerRadius: ForgeRadius.inner))
                    .accessibilityHidden(true)
            }
            if showsFigures, let goal = day.goal { MealPlanFigures(day: day, goal: goal) }
            Text(verbatim: sentence).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            if day.state == .empty {
                Text("Forge picks dishes that fill what your goal leaves. Your own dishes come first.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if let lifted = MealPlanText.lifted(day) {
                Text(verbatim: lifted.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            step
            if model.stillTheSame {
                Text(verbatim: MealPlanText.same.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let refusal = model.refusal, refusal.item == nil { MealNote(text: refusal.text) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(padding: 16)
    }

    private var sentence: String {
        let until = day.untilTs.map {
            Date(timeIntervalSince1970: TimeInterval($0)).formatted(.dateTime.hour().minute().locale(AppClock.formattingLocale))
        }
        return MealPlanText.state(day, until: until).words
    }

    @ViewBuilder private var step: some View {
        switch day.state {
        case .empty:
            MealMainButton(title: String(localized: "Plan it"), busy: model.busy, run: plan)
        case .nothingSuits:
            ForgeCardButtons(first: String(localized: "What you leave out"), tint: ForgeColor.nutritionInk, onFirst: leaveOut)
        case .noGoal:
            MealMainButton(title: String(localized: "Set a goal"), run: setGoal)
        case .noFoodTable:
            ForgeCardButtons(first: String(localized: "Try again"), tint: ForgeColor.nutritionInk, busy: model.busy, onFirst: plan)
        case .dayOver, .mealsEaten:
            VStack(alignment: .leading, spacing: 8) {
                ForgeCardButtons(first: FoodText.meal(.dinner), second: FoodText.meal(.snack), tint: ForgeColor.nutritionInk, busy: model.busy,
                                 onFirst: { plan(.dinner) }, onSecond: { plan(.snack) })
                if model.isToday {
                    MealMainButton(title: String(localized: "Plan tomorrow")) { model.when = .tomorrow }
                }
            }
        default:
            if MealPlanShow.replans(day) {
                ForgeCardButtons(first: String(localized: "Plan again"), tint: ForgeColor.nutritionInk, busy: model.busy, onFirst: plan)
            }
        }
    }

    private func plan() { Task { await model.make() } }
    private func plan(_ kind: FoodLog.MealKind) { Task { await model.make(slots: [kind]) } }
}

/// "1,850 of 2,300 kcal", the bar and what of it is eaten and what is planned.
private struct MealPlanFigures: View {
    let day: MealPlanBook.Day
    let goal: MealPlanner.Goal

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 6) { figure; of }
                VStack(alignment: .leading, spacing: 0) { figure; of }
            }
            MealPlanBar(eaten: day.eaten.kcal, planned: day.planned.kcal, goal: goal.kcal)
            Text("\(FoodText.kcal(day.eaten.kcal)) kcal eaten, \(FoodText.kcal(day.planned.kcal)) kcal planned")
                .font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            if goal.proteinG > 0 {
                Text("Protein: \(FoodText.grams((day.eaten.proteinG + day.planned.proteinG).rounded())) of \(FoodText.grams(goal.proteinG.rounded())) g")
                    .font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var figure: some View {
        Text(verbatim: FoodText.kcal(day.eaten.kcal + day.planned.kcal)).font(ForgeFont.figure(34)).foregroundStyle(ForgeColor.text)
    }
    private var of: some View {
        Text("of \(FoodText.kcal(goal.kcal)) kcal").font(ForgeFont.body).monospacedDigit().foregroundStyle(ForgeColor.secondary)
    }
}
#endif
