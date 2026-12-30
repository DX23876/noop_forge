#if os(iOS)
import SwiftUI

/// Protein, carbohydrate and fat under the plate: three bars in the calories' own tone, each with "91 of 139 g".
/// Large type gives each its own line instead of a cut word.
struct FoodMacroBars: View {
    let macros: [FoodPlate.Macro]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) { bars }
        } else {
            HStack(alignment: .top, spacing: 16) { bars }
        }
    }

    private var bars: some View {
        ForEach(macros, id: \.name) { macro in
            VStack(alignment: .leading, spacing: 4) {
                Text(macro.name).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(FoodText.grams(macro.grams)).font(ForgeFont.figure(17)).foregroundStyle(ForgeColor.text)
                        .contentTransition(.numericText())
                    Group {
                        if let goal = macro.goal { Text("of \(FoodText.grams(goal) + " g")") } else { Text(verbatim: "g") }
                    }
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                .monospacedDigit()
                FoodShareBar(share: macro.share, tint: ForgeColor.foodFill)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .animation(.smooth, value: macro.grams)
            .accessibilityElement(children: .combine)
        }
    }
}
#endif
