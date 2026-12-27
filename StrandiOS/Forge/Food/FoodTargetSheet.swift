#if os(iOS)
import SwiftUI
import StrandCore

/// The wearer's own target for one nutrient: an amount, whether to reach it or stay under it, and the way back to the
/// recommendation.
struct FoodTargetSheet: View {
    let nutrient: FoodNutrient
    let model: ForgeFoodModel
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var amount = ""
    @State private var kind = FoodReference.Kind.atLeast

    private var typed: Double? { FoodNutrientTargets.amount(typed: amount, nutrient) }
    private var own: FoodNutrientTargets.Target? { model.nutrientTargets.values[nutrient] }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Direction", selection: $kind) {
                        Text("At least").tag(FoodReference.Kind.atLeast)
                        Text("At most").tag(FoodReference.Kind.atMost)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        TextField("Amount per day", text: $amount).keyboardType(.decimalPad)
                        Text(verbatim: FoodNutrientTargets.inputUnit(nutrient).name).foregroundStyle(ForgeColor.secondary)
                    }
                } footer: {
                    if let recommended = model.recommendations[nutrient] {
                        Text(FoodText.recommendation(recommended, nutrient))
                    }
                }
                if own != nil {
                    Button("Back to the recommendation", role: .destructive, action: clear)
                }
                Section {
                    Text("Your target replaces the recommendation on every page. Set one when you and your doctor or dietitian agreed on it.")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .navigationTitle(FoodText.nutrient(nutrient))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(typed == nil) }
            }
            .onAppear(perform: fill)
        }
        .presentationDetents([.medium])
    }

    private func fill() {
        guard let current = own.map({ ($0.amount, $0.kind) }) ?? model.recommendations[nutrient].map({ ($0.amount, $0.kind) }) else { return }
        kind = current.1
        amount = FoodPortionText.input(current.0 * FoodNutrientTargets.inputUnit(nutrient).perStored)
    }
    private func close() { dismiss() }
    private func save() {
        guard let typed else { return }
        Task { await model.setTarget(nutrient, to: .init(amount: typed, kind: kind), repo: repo); dismiss() }
    }
    private func clear() { Task { await model.setTarget(nutrient, to: nil, repo: repo); dismiss() } }
}
#endif
