#if os(iOS)
import SwiftUI
import StrandCore

/// "Usually at breakfast": what the wearer eats at this meal again and again, one tap away with its usual amount.
struct FoodUsualSection: View {
    let kind: FoodLog.MealKind
    let foods: [FoodUsual.Food]
    let pick: (FoodItem) -> Void
    let add: (FoodItem, Double) -> Void
    /// Puts every food shown into the cart with its usual amount.
    let addAll: () -> Void

    var body: some View {
        if !foods.isEmpty {
            Section {
                ForEach(foods) { food in
                    HStack(spacing: 12) {
                        Button { pick(food.item) } label: {
                            HStack(spacing: 12) {
                                FoodThumbnail(motif: FoodGroupMotif.forFoodId(food.item.id) ?? FoodGroupMotif.forGroup(food.item.group))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(food.item.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).lineLimit(2)
                                    Text("On \(food.days) of the last \(FoodUsual.windowDays) days").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                                }
                                Spacer(minLength: 8)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Button { add(food.item, food.grams) } label: {
                            HStack(spacing: 4) {
                                Text(verbatim: "\(FoodText.grams(food.grams)) \(food.item.liquid == true ? "ml" : "g")")
                                    .monospacedDigit()
                                Image(systemName: "plus").fontWeight(.bold)
                            }
                            .font(ForgeFont.caption.weight(.semibold))
                            .foregroundStyle(ForgeColor.food)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(ForgeColor.fill, in: .capsule)
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: "\(String(localized: "Add")), \(food.item.name)"))
                    }
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Usually at this meal: \(FoodText.meal(kind))")
                    Spacer(minLength: 8)
                    if foods.count > 1 {
                        Button("Add all", action: addAll)
                            .font(ForgeFont.caption.weight(.semibold))
                            .foregroundStyle(ForgeColor.food)
                            .frame(minHeight: 44)
                    }
                }
            }
        }
    }
}
#endif
