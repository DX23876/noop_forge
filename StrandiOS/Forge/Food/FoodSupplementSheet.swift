#if os(iOS)
import SwiftUI
import StrandCore

/// One supplement as its label states it: a name, what one dose is and the amounts in it.
struct FoodSupplementSheet: View {
    /// What is being edited; nil for a new product.
    struct Target: Identifiable {
        let id = UUID()
        var row: FoodSupplements.Row? = nil
    }

    let target: Target
    let model: ForgeFoodModel
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var dose = ""
    @State private var fields: [FoodNutrient: Field] = [:]
    @State private var saving = false

    struct Field: Equatable {
        var text = ""
        /// Index into `FoodSupplements.units`.
        var unit = 0
        var isEmpty: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("One dose, for example 1 capsule", text: $dose)
                }
                if target.row == nil {
                    Section("Usual sizes") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(FoodSupplements.presets) { preset in
                                    FoodPresetChip(title: title(preset), selected: isChosen(preset)) { choose(preset) }
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                }
                Section {
                    ForEach(FoodSupplements.nutrients, id: \.self) { amountRow($0) }
                } header: {
                    Text("In one dose")
                } footer: {
                    Text("Copy the amounts from the label. They count in your nutrients beside what you eat, and stay out of Apple Health.")
                }
            }
            .navigationTitle(target.row == nil ? Text("Add a supplement") : Text("Edit supplement"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(values == nil || trimmedName.isEmpty || saving) }
            }
            .onAppear(perform: fill)
        }
        .tint(ForgeColor.accent)
    }

    private func amountRow(_ nutrient: FoodNutrient) -> some View {
        let units = FoodSupplements.units(nutrient)
        return HStack(spacing: 12) {
            FoodNutrientBadge(nutrient: nutrient)
            Text(FoodText.nutrient(nutrient)).foregroundStyle(ForgeColor.text)
            Spacer(minLength: 8)
            TextField("–", text: text(nutrient))
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(minWidth: 64)
                .foregroundStyle(isValid(nutrient) ? ForgeColor.text : ForgeColor.effort)
                .accessibilityLabel(Text(FoodText.nutrient(nutrient)))
            if units.count > 1 {
                Picker("Unit", selection: unit(nutrient)) {
                    ForEach(units.indices, id: \.self) { Text(verbatim: FoodSupplementText.unit(units[$0])).tag($0) }
                }
                .labelsHidden().fixedSize()
            } else {
                Text(verbatim: units[0].name).foregroundStyle(ForgeColor.secondary)
            }
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The typed amounts as stored ones; nil while none is given or one is no number.
    private var values: FoodNutrientValues? {
        var out: FoodNutrientValues = [:]
        for (nutrient, field) in fields where !field.isEmpty {
            guard let amount = FoodSupplements.amount(typed: field.text, nutrient, unit: field.unit) else { return nil }
            out[nutrient.rawValue] = amount
        }
        return out.isEmpty ? nil : out
    }

    private func isValid(_ nutrient: FoodNutrient) -> Bool {
        guard let field = fields[nutrient], !field.isEmpty else { return true }
        return FoodSupplements.amount(typed: field.text, nutrient, unit: field.unit) != nil
    }
    private func text(_ nutrient: FoodNutrient) -> Binding<String> {
        Binding(get: { fields[nutrient]?.text ?? "" }, set: { fields[nutrient, default: Field()].text = $0 })
    }
    private func unit(_ nutrient: FoodNutrient) -> Binding<Int> {
        Binding(get: { fields[nutrient]?.unit ?? 0 }, set: { fields[nutrient, default: Field()].unit = $0 })
    }

    private static func field(_ amount: Double, _ nutrient: FoodNutrient) -> Field {
        Field(text: FoodPortionText.input(amount * FoodSupplements.units(nutrient)[0].perStored), unit: 0)
    }
    private func title(_ preset: FoodSupplements.Preset) -> String {
        "\(FoodText.nutrient(preset.nutrient)) \(FoodSupplementText.dose(preset.amount, preset.nutrient))"
    }
    private func isChosen(_ preset: FoodSupplements.Preset) -> Bool {
        fields[preset.nutrient] == Self.field(preset.amount, preset.nutrient)
    }
    /// A chip fills in its amount, and the name while the wearer has typed none.
    private func choose(_ preset: FoodSupplements.Preset) {
        fields[preset.nutrient] = Self.field(preset.amount, preset.nutrient)
        if trimmedName.isEmpty { name = FoodText.nutrient(preset.nutrient) }
    }

    private func fill() {
        guard let row = target.row, name.isEmpty else { return }
        name = row.name
        dose = row.doseLabel ?? ""
        for nutrient in FoodSupplements.nutrients {
            if let amount = row.perDose[nutrient.rawValue] { fields[nutrient] = Self.field(amount, nutrient) }
        }
    }

    private func save() {
        guard let values else { return }
        saving = true
        Task {
            let done = await model.saveSupplement(id: target.row?.id, name: name, doseLabel: dose, perDose: values, repo: repo)
            saving = false
            if done { dismiss() }
        }
    }
}

/// How a supplement's amounts are written: in the unit its label uses.
enum FoodSupplementText {
    /// The core names international units "IU"; labels print the reader's own abbreviation.
    static func unit(_ unit: FoodSupplements.Unit) -> String { unit.name == "IU" ? String(localized: "IU") : unit.name }

    static func dose(_ amount: Double, _ nutrient: FoodNutrient) -> String {
        let first = FoodSupplements.units(nutrient)[0]
        let value = (amount * first.perStored).formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.activeLocale))
        return "\(value) \(unit(first))"
    }
}
#endif
