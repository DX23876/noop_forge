#if os(iOS)
import SwiftUI
import StrandCore

/// Carbohydrate with and without fibre, and nutrients set against each other. Numbers only: none of them has an agreed
/// reference, so none is judged.
struct FoodRatiosCard: View {
    let report: FoodNutrientReport.Report

    var body: some View {
        if let carbs = report.netCarbs {
            VStack(alignment: .leading, spacing: 8) {
                Text("Carbohydrate").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                LabeledContent("Net carbs, without fibre", value: FoodText.amount(carbs.net, .carbsG))
                if carbs.fiberKnown {
                    Divider()
                    LabeledContent("With fibre", value: FoodText.amount(carbs.withFiber, .carbsG))
                }
                Text("European labels and the German Nutrient Database already leave fibre out, so nothing is subtracted. American labels count it in.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .font(ForgeFont.body)
            .forgeCard()
        }
        if !report.ratios.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Ratios").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                ForEach(report.ratios) { row in
                    Divider()
                    LabeledContent {
                        Text(verbatim: FoodText.ratio(row)).monospacedDigit().foregroundStyle(row.enough ? ForgeColor.text : ForgeColor.tertiary)
                    } label: {
                        Text(FoodText.ratioName(row.kind))
                        if !row.enough { Text("Too few of your foods state it.").font(ForgeFont.caption) }
                    }
                }
                Text("Omega-6 is what remains of the polyunsaturated fat without omega-3; labels do not state it. No agreed target exists for these ratios.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .font(ForgeFont.body)
            .forgeCard()
        }
    }
}

extension FoodText {
    static func ratioName(_ kind: FoodNutrientRatio.Kind) -> String {
        switch kind {
        case .omega6ToOmega3: String(localized: "Omega-6 to omega-3")
        case .potassiumToSodium: String(localized: "Potassium to sodium")
        case .calciumToMagnesium: String(localized: "Calcium to magnesium")
        case .zincToCopper: String(localized: "Zinc to copper")
        }
    }

    static func ratio(_ row: FoodNutrientRatio.Row) -> String {
        row.value.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.activeLocale)) + " : 1"
    }
}
#endif
