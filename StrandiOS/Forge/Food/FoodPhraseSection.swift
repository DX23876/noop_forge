#if os(iOS)
import SwiftUI
import StrandCore

/// A meal typed into the search field, read on the phone (`FoodPhrase`): each food with its amount, a word where the
/// amount was assumed, and one button that puts them into the cart to check.
struct FoodPhraseSection: View {
    let reading: FoodPhrase.Reading
    let swap: (Int, FoodItem) -> Void
    let add: (FoodPhrase.Reading) -> Void

    var body: some View {
        Section {
            ForEach(Array(reading.lines.enumerated()), id: \.offset) { index, line in
                VStack(alignment: .leading, spacing: 4) {
                    if line.alternatives.isEmpty {
                        Text(line.item.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).lineLimit(2)
                    } else {
                        Menu {
                            ForEach(line.alternatives, id: \.item.id) { other in
                                Button { swap(index, other.item) } label: {
                                    Text(other.item.name)
                                    if let brand = other.item.brand { Text(brand) }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(line.item.name).font(ForgeFont.cardTitle).lineLimit(2).multilineTextAlignment(.leading)
                                Image(systemName: "chevron.up.chevron.down").font(.caption2).accessibilityHidden(true)
                            }
                        }
                        .tint(ForgeColor.text)
                        .accessibilityHint(Text("Choose another food"))
                    }
                    Text(detail(line)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                .accessibilityElement(children: line.alternatives.isEmpty ? .combine : .contain)
            }
            Button("Add all to the cart", systemImage: "plus", action: addAll)
                .font(ForgeFont.cardTitle)
                .foregroundStyle(ForgeColor.food)
        } header: {
            Text("Your meal")
        } footer: {
            if !reading.unmatched.isEmpty {
                Text("Not found") + Text(verbatim: ": " + reading.unmatched.joined(separator: ", "))
            }
        }
    }

    private func addAll() { add(reading) }

    private func detail(_ line: FoodPhrase.Line) -> String {
        let unit = line.item.liquid == true ? "ml" : "g"
        var parts = [line.portionLabel ?? "\(FoodText.grams(line.grams)) \(unit)",
                     "\(FoodText.kcal(line.item.per100g.scaled(toGrams: line.grams)[.energyKcal])) kcal"]
        if line.assumed { parts.append(String(localized: "amount assumed")) }
        return parts.joined(separator: " · ")
    }
}
#endif
