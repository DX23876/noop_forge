#if os(iOS)
import SwiftUI
import StrandCore

/// The foods of the German Nutrient Database with the most of one nutrient: a plain sorted list to look things up in.
/// It is not tied to what the day lacks and recommends nothing.
struct FoodRichestView: View {
    @State var nutrient: FoodNutrient
    @State private var basis = FoodRichestBasis.portion
    @State private var text = ""
    @State private var rows: [FoodRichRow] = []
    @State private var loaded = false

    private struct Request: Hashable { var nutrient: FoodNutrient, basis: FoodRichestBasis, text: String }

    var body: some View {
        List {
            Section {
                Picker("Nutrient", selection: $nutrient) {
                    ForEach(FoodNutrientReport.groups, id: \.name) { group in
                        Section(FoodText.group(group.name)) {
                            ForEach(group.nutrients, id: \.self) { Text(FoodText.nutrient($0)).tag($0) }
                        }
                    }
                }
                .pickerStyle(.navigationLink)
                Picker("Amount", selection: $basis) {
                    Text("Per portion").tag(FoodRichestBasis.portion)
                    Text("Per 100 g").tag(FoodRichestBasis.per100g)
                    Text("Per 100 kcal").tag(FoodRichestBasis.per100kcal)
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(basis == .portion ? "Everyday foods with a usual portion, from the German Nutrient Database. The list only sorts, it recommends nothing."
                                       : "Foods from the German Nutrient Database. The list only sorts, it recommends nothing.")
            }
            Section {
                ForEach(rows) { row in
                    HStack(spacing: 12) {
                        FoodThumbnail(motif: FoodGroupMotif.forFoodId(row.item.id))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(row.item.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).lineLimit(2)
                            Text(detail(row)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(FoodText.amount(row.amount, nutrient)).font(ForgeFont.cardTitle).monospacedDigit().foregroundStyle(ForgeColor.text)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .overlay { if loaded && rows.isEmpty { ContentUnavailableView.search } }
        .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search foods"))
        .navigationTitle("Foods by nutrient")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Request(nutrient: nutrient, basis: basis, text: text)) { await load() }
    }

    private func load() async {
        try? await Task.sleep(for: .milliseconds(text.isEmpty ? 0 : 200))
        guard !Task.isCancelled else { return }
        try? await FoodCatalog.shared.prepareBundled()
        let found = await FoodCatalog.shared.richest(in: nutrient, per: basis, matching: text)
        guard !Task.isCancelled else { return }
        rows = found
        loaded = true
    }

    private func detail(_ row: FoodRichRow) -> String {
        let kcal = "\(FoodText.kcal(row.item.per100g.scaled(toGrams: row.grams)[.energyKcal])) kcal"
        return [row.portionLabel ?? "\(FoodText.grams(row.grams)) g", kcal].joined(separator: " · ")
    }
}
#endif
