#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// One planned meal: what it is, when, and the tap that logs it. The dish itself opens with a tap on its picture and name.
struct MealPlanItemCard: View {
    @FollowsSettings("clockFormatPreference") private var followed
    let model: MealPlanModel
    let item: MealPlanBook.Item
    let openDish: () -> Void
    let otherDish: () -> Void

    private var kind: FoodLog.MealKind { FoodLog.MealKind(rawValue: item.row.slot) ?? .snack }
    private var name: String { item.dish?.name ?? item.row.name }
    private var isNext: Bool { model.nextId == item.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if item.eaten { eaten } else { open }
            if let refusal = model.refusal, refusal.item == item.id { MealNote(text: refusal.text) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(padding: 16)
    }

    private var eaten: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark").font(ForgeFont.bodyStrong).foregroundStyle(ForgeColor.nutritionInk)
                .frame(minWidth: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(FoodText.meal(kind)), eaten").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                Text(verbatim: name).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            Button { Task { await model.notEaten(item) } } label: {
                Text("Undo").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.nutritionInk)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(model.busy)
            .accessibilityHint(Text("Takes the meal out of your food log"))
        }
    }

    @ViewBuilder private var open: some View {
        if let dish = item.dish {
            Button(action: openDish) { head(dish) }.buttonStyle(.plain)
                .accessibilityHint(Text("Shows the ingredients and the steps"))
        } else {
            head(nil)
        }
        if item.dish == nil { MealNote(text: MealPlanText.refusal(.gone).words) }
        if let conflict = item.conflict.flatMap(MealPlanText.conflict) { MealNote(text: conflict.words) }
        buttons
    }

    private func head(_ dish: MealPlanner.Dish?) -> some View {
        HStack(spacing: 14) {
            FoodThumbnail(motif: dish.flatMap(MealPlanShow.motif), size: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(FoodText.meal(kind)), around \(time)").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                Text(verbatim: name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                if dish != nil { Text(verbatim: figures).font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            if dish != nil {
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var buttons: some View {
        let other = String(localized: "Another dish")
        if item.dish == nil {
            ForgeCardButtons(first: other, second: String(localized: "Remove"), tint: ForgeColor.nutritionInk, busy: model.busy,
                             onFirst: otherDish, onSecond: { Task { await model.remove(item.id) } })
        } else if !model.isToday {
            ForgeCardButtons(first: other, tint: ForgeColor.nutritionInk, busy: model.busy, onFirst: otherDish)
        } else if item.conflict == .holds {
            ForgeCardButtons(first: other, second: String(localized: "Ate it"), tint: ForgeColor.nutritionInk, busy: model.busy,
                             onFirst: otherDish, onSecond: eat)
        } else if isNext {
            VStack(spacing: 8) {
                MealMainButton(title: String(localized: "Ate it"), busy: model.busy, run: eat)
                Button(action: otherDish) {
                    Text(verbatim: other).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.nutritionInk)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(model.busy)
            }
        } else {
            ForgeCardButtons(first: String(localized: "Ate it"), second: other, tint: ForgeColor.nutritionInk, busy: model.busy,
                             onFirst: eat, onSecond: otherDish)
        }
    }

    private var time: String {
        Date(timeIntervalSince1970: TimeInterval(item.row.plannedTs)).formatted(.dateTime.hour().minute().locale(AppClock.formattingLocale))
    }
    private var figures: String { MealPlanFacts.line(servings: item.row.servings, totals: item.totals) }

    private func eat() { Task { await model.eat(item.id) } }
}

/// "1 portion · 540 kcal · 32 g protein", the same on the card, in the dish and among the other dishes.
enum MealPlanFacts {
    static func line(servings: Double, totals: MealPlanner.Totals) -> String {
        MealPlanText.servings(servings).words + " · " + String(localized: "\(FoodText.kcal(totals.kcal)) kcal · \(FoodText.grams(totals.proteinG)) g protein")
    }
}
#endif
