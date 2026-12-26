#if os(iOS)
import SwiftUI
import StrandCore

/// "Had this too?": what the wearer usually eats with the foods in the cart, one tap away with its last amount.
struct FoodCompanionSection: View {
    let offers: [FoodCompanions.Suggestion]
    let add: (FoodCompanions.Suggestion) -> Void

    var body: some View {
        if !offers.isEmpty {
            Section {
                ForEach(offers) { offer in
                    Button { add(offer) } label: {
                        HStack(spacing: 12) {
                            FoodThumbnail(motif: FoodGroupMotif.forFoodId(offer.item.id) ?? FoodGroupMotif.forGroup(offer.item.group))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(offer.item.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).lineLimit(2)
                                Text("In \(offer.together) of \(offer.meals) meals with it").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                            }
                            Spacer(minLength: 8)
                            Text(verbatim: "\(FoodText.grams(offer.grams)) \(offer.item.liquid == true ? "ml" : "g")")
                                .font(ForgeFont.caption.weight(.semibold)).monospacedDigit().foregroundStyle(ForgeColor.food)
                            Image(systemName: "plus").fontWeight(.bold).foregroundStyle(ForgeColor.food).accessibilityHidden(true)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Had this too?")
            }
        }
    }
}
#endif
