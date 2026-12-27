#if os(iOS)
import SwiftUI
import StrandCore

/// One nutrient: the average against the recommended amount, a thin bar, and on a tap the foods it mostly came from.
struct FoodNutrientRow: View {
    let row: FoodNutrientReport.Row
    var pinned = false
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    FoodNutrientBadge(nutrient: row.nutrient)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(FoodText.nutrient(row.nutrient)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                            if pinned {
                                Image(systemName: "pin.fill").font(.caption2).foregroundStyle(ForgeColor.tertiary)
                                    .accessibilityLabel(Text("Pinned"))
                            }
                            if row.status == .attention {
                                Image(systemName: "exclamationmark.circle.fill").font(.caption).foregroundStyle(ForgeColor.effort)
                            }
                            Spacer()
                            Text(FoodText.amount(row.average, row.nutrient)).font(ForgeFont.text(.subheadline)).bold().foregroundStyle(ForgeColor.text)
                            if let reference = row.reference {
                                Text(reference.kind == .atLeast ? "of \(FoodText.amount(reference.amount, row.nutrient))"
                                                                : "max \(FoodText.amount(reference.amount, row.nutrient))")
                                    .font(ForgeFont.text(.footnote)).foregroundStyle(ForgeColor.secondary)
                            }
                        }
                        if let reference = row.reference {
                            let scale = max(reference.amount, row.average)
                            FoodShareBar(share: row.average / max(0.0001, scale), tint: tint, height: 4)
                        }
                        if let supplements {
                            Text(supplements).font(.caption).foregroundStyle(ForgeColor.secondary)
                        }
                        if let over {
                            Text(over).font(.caption).foregroundStyle(ForgeColor.effortInk)
                        }
                        if let note {
                            Text(note).font(ForgeFont.text(.caption)).foregroundStyle(ForgeColor.secondary)
                        }
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if expanded, !row.topFoods.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Mostly from").font(ForgeFont.text(.caption)).bold().foregroundStyle(ForgeColor.secondary)
                    ForEach(row.topFoods, id: \.name) { source in
                        LabeledContent(source.name, value: FoodText.amount(source.amount, row.nutrient)).font(ForgeFont.text(.footnote))
                    }
                }
                .padding(.leading, 36)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(statusWord))
    }

    /// The page's one tone; amber when it is outside what is recommended, grey when it cannot be judged.
    private var tint: Color {
        switch row.status {
        case .attention: ForgeColor.effort
        case .incomplete, .mostlyModel: ForgeColor.tertiary
        default: ForgeColor.food
        }
    }

    /// The amount beside it is the wearer's own target, not a recommendation.
    private var own: Bool { row.reference?.source == FoodNutrientTargets.ownSource }

    private var statusWord: String {
        switch row.status {
        case .fine: String(localized: "In range")
        case .attention where own: row.reference?.kind == .atMost ? String(localized: "Above your target") : String(localized: "Below your target")
        case .attention: row.reference?.kind == .atMost ? String(localized: "Above the recommendation") : String(localized: "Below the recommendation")
        case .incomplete: String(localized: "Not enough data")
        case .mostlyModel: String(localized: "Estimated")
        case .none: String(localized: "No recommendation")
        }
    }

    /// What came from food and what from supplements, when both can be told apart.
    private var supplements: String? {
        guard row.supplementAverage > 0 else { return nil }
        let food = FoodText.amount(max(0, row.average - row.supplementAverage), row.nutrient)
        return String(localized: "\(food) from food, \(FoodText.amount(row.supplementAverage, row.nutrient)) from supplements")
    }

    /// The upper level the average goes over with supplements in it (core `FoodSupplements.uppers`).
    private var over: String? {
        guard let upper = row.over else { return nil }
        let level = FoodText.amount(upper.amount, row.nutrient)
        return upper.supplementsOnly ? String(localized: "Above the upper level of \(level) a day from supplements (EFSA).")
                                     : String(localized: "Above the upper level of \(level) a day (EFSA).")
    }

    /// Said only when the figure cannot be read at face value.
    private var note: String? {
        switch row.status {
        case .incomplete: return String(localized: "Too few of your foods state it.")
        case .mostlyModel: return String(localized: "Mostly estimated by your coach.")
        default:
            let estimated = row.estimatedShare + row.modelShare
            let notes = [own ? String(localized: "Your target") : nil,
                         estimated >= 0.25 ? String(localized: "\(FoodText.percent(estimated)) estimated") : nil].compactMap { $0 }
            return notes.isEmpty ? nil : notes.joined(separator: " · ")
        }
    }

    private func toggle() { withAnimation(reduceMotion ? nil : .smooth) { expanded.toggle() } }
}
#endif
