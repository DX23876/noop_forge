#if os(iOS)
import SwiftUI
import StrandCore

/// What the wearer does not eat: the usual groups and single foods in their own words. A word no food goes by is said, since
/// it leaves nothing out. Kept on this phone.
struct MealLeaveOutSheet: View {
    let model: MealPlanModel
    @Environment(\.dismiss) private var dismiss
    @State private var word = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(MealExclusions.Diet.allCases, id: \.self) { diet in
                        Toggle(isOn: Binding(get: { model.exclusions.diets.contains(diet) }, set: { set(diet, $0) })) {
                            Text(verbatim: MealPlanText.diet(diet).words)
                        }
                        .tint(ForgeColor.accent)
                    }
                } footer: {
                    if let own = MealPlanText.fromPlan(model.food.plan?.addon) { Text(verbatim: own.words) }
                }
                Section {
                    ForEach(model.exclusions.foods, id: \.self) { food in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(verbatim: food)
                                Spacer(minLength: 8)
                                Button("Remove \(food)", systemImage: "xmark") { drop(food) }
                                    .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(ForgeColor.secondary)
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            if model.unmatched.contains(food) { MealNote(text: MealPlanText.unmatched(food).words) }
                        }
                    }
                    HStack {
                        TextField("A food, for example mushrooms", text: $word).onSubmit(add)
                            .submitLabel(.done).autocorrectionDisabled()
                        Button("Add", action: add).disabled(trimmed.isEmpty)
                    }
                } header: {
                    Text("Single foods")
                } footer: {
                    VStack(alignment: .leading, spacing: 8) {
                        if let refusal = model.refusal, refusal.item == nil { MealNote(text: refusal.text) }
                        Text(verbatim: MealPlanText.allergy.words)
                        Text("This stays on your phone.")
                    }
                }
            }
            .navigationTitle("What you leave out")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done", action: finish) } }
        }
    }

    private var trimmed: String { word.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func set(_ diet: MealExclusions.Diet, _ on: Bool) {
        var next = model.exclusions
        if on { next.diets.insert(diet) } else { next.diets.remove(diet) }
        model.leaveOut(next)
    }

    private func drop(_ food: String) {
        var next = model.exclusions
        next.foods.removeAll { $0 == food }
        model.leaveOut(next)
    }

    /// The word stays in the field until it is kept.
    private func add() { Task { await keepWord() } }

    @discardableResult
    private func keepWord() async -> Bool {
        guard !trimmed.isEmpty else { return true }
        guard !model.exclusions.foods.contains(trimmed) else { word = ""; return true }
        let kept = await model.leaveOut(MealExclusions(diets: model.exclusions.diets, foods: model.exclusions.foods + [trimmed])).value
        if kept { word = "" }
        return kept
    }

    /// A word typed but not added yet counts too: leaving it unsaid could put it on somebody's plate.
    private func finish() { Task { if await keepWord() { dismiss() } } }
}
#endif
