#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// The Food page's one figure: a ring for the calories eaten against the day's goal, with what is left of it in the
/// middle. Protein, carbohydrate and fat stand under it as bars (`FoodMacroBars`), so one ring means one thing.
struct FoodPlate: View {
    let eaten: Double
    let goal: Double?
    let totals: NutrientAmounts
    let macroGoals: FoodTargets.Macros?

    private static let diameter: CGFloat = 200, line: CGFloat = 10
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let share = goal.map { eaten / max(1, $0) } ?? 0
        ZStack {
            Circle().strokeBorder(ForgeColor.foodFill.opacity(0.2), lineWidth: Self.line)
            arc(share, ForgeColor.foodFill)
            // Past a full turn a second lap in a deeper shade, so an overshoot is seen as one.
            if share > 1 {
                arc(share - 1, ForgeColor.foodFill)
                arc(share - 1, .black.opacity(0.28))
            }
            centre
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .animation(reduceMotion ? nil : .smooth, value: share)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    private func arc(_ share: Double, _ color: Color) -> some View {
        Circle().inset(by: Self.line / 2)
            .trim(from: 0, to: min(1, max(0, share)))
            .stroke(color, style: StrokeStyle(lineWidth: Self.line, lineCap: share > 0 ? .round : .butt))
            .rotationEffect(.degrees(-90))
    }

    @ViewBuilder private var centre: some View {
        VStack(spacing: 0) {
            if let goal {
                let left = goal - eaten
                Text(FoodText.kcal(abs(left))).font(ForgeFont.figure(48))
                    .foregroundStyle(left >= 0 ? ForgeColor.text : ForgeColor.effortInk)
                    .contentTransition(.numericText())
                Text(left >= 0 ? "kcal left" : "kcal over").font(ForgeFont.text(.footnote)).foregroundStyle(ForgeColor.secondary)
            } else {
                Text(FoodText.kcal(eaten)).font(ForgeFont.figure(48)).foregroundStyle(ForgeColor.text)
                    .contentTransition(.numericText())
                Text("kcal eaten").font(ForgeFont.text(.footnote)).foregroundStyle(ForgeColor.secondary)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: Self.diameter - Self.line * 2 - 24)
    }

    struct Macro { let name: String; let grams: Double; let goal: Double?; let share: Double }

    /// The three macronutrients, each filled against its gram goal.
    var macros: [Macro] {
        func make(_ name: String, _ n: FoodNutrient, _ goal: Double?) -> Macro {
            let grams = totals[n] ?? 0
            return Macro(name: name, grams: grams, goal: goal, share: goal.map { grams / max(1, $0) } ?? 0)
        }
        return [make(String(localized: "Protein"), .proteinG, macroGoals?.proteinG),
                make(String(localized: "Carbs"), .carbsG, macroGoals?.carbsG),
                make(String(localized: "Fat"), .fatG, macroGoals?.fatG)]
    }

    private var accessibilityText: String {
        var parts = [String(localized: "\(FoodText.kcal(eaten)) kcal eaten")]
        if let goal { parts.append(String(localized: "goal \(FoodText.kcal(goal)) kcal")) }
        for m in macros { parts.append("\(m.name) \(FoodText.grams(m.grams)) g") }
        return parts.joined(separator: ", ")
    }
}
#endif
