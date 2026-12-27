#if os(iOS)
import SwiftUI
import StrandCore

/// A recipe from a pasted list of ingredients: the text is read on the phone, every line is checked here (its food can
/// be swapped, its amount changed), and it is kept as a pot.
struct FoodRecipeTextSheet: View {
    let model: ForgeFoodModel
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var reading: FoodRecipeText.Reading?
    /// Going back shows the text again and keeps what was read and corrected; an unchanged text leads back to it.
    @State private var editing = true
    @State private var readText = ""
    @State private var lines: [Row] = []
    @State private var name = ""
    @State private var servings = 1.0
    @State private var cooked = ""
    @State private var working = false

    struct Row: Identifiable {
        let id = UUID()
        var text: String
        var item: FoodItem
        var grams: String
        var assumed: Bool
        var word: String
        var alternatives: [FoodItem]
        var amount: Double? { FoodPortionText.amount(grams) }
    }

    private var cookedGrams: Double? { FoodPortionText.amount(cooked) }
    private var ready: Bool {
        !working && !name.trimmingCharacters(in: .whitespaces).isEmpty && !lines.isEmpty && lines.allSatisfy { $0.amount != nil }
            && (cooked.trimmingCharacters(in: .whitespaces).isEmpty || cookedGrams != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let reading, !editing { checked(reading) } else { entry }
            }
            .navigationTitle("Recipe from text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if editing { Button("Cancel", action: close) } else { Button("Back", action: again) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if editing {
                        Button("Read list", action: read).disabled(working || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    } else {
                        Button("Save", action: save).disabled(!ready)
                    }
                }
            }
        }
        .interactiveDismissDisabled(reading != nil || working)
    }

    private var entry: some View {
        Section {
            TextEditor(text: $text).frame(minHeight: 240).accessibilityLabel(Text("Ingredients"))
            PasteButton(payloadType: String.self) { strings in
                guard let pasted = strings.first else { return }
                Task { @MainActor in text = pasted }
            }
            .buttonBorderShape(.capsule).tint(ForgeColor.food)
        } footer: {
            Text("Paste the ingredient list of a recipe, one ingredient per line. It is read on your phone, without the internet and without the coach.")
        }
    }

    @ViewBuilder private func checked(_ reading: FoodRecipeText.Reading) -> some View {
        Section {
            TextField("Name", text: $name)
            Stepper(value: $servings, in: 0.5...40, step: 0.5) {
                LabeledContent("Servings", value: FoodPortionText.servings(servings))
            }
        }
        Section("Ingredients") {
            if lines.isEmpty { Text("No ingredient was found.").foregroundStyle(ForgeColor.secondary) }
            ForEach($lines) { $line in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        if line.alternatives.isEmpty {
                            Text(line.item.name).lineLimit(2)
                        } else {
                            Menu {
                                ForEach(line.alternatives) { other in Button(other.name) { choose($line, to: other) } }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(line.item.name).lineLimit(2).multilineTextAlignment(.leading)
                                    Image(systemName: "chevron.up.chevron.down").font(.caption2).accessibilityHidden(true)
                                }
                            }
                            .tint(ForgeColor.text)
                            .accessibilityHint(Text("Choose another food"))
                        }
                        Spacer(minLength: 8)
                        TextField("Grams", text: $line.grams).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth: 80)
                        Text("g").foregroundStyle(ForgeColor.secondary)
                    }
                    Text(line.assumed ? line.text + " · " + String(localized: "amount assumed") : line.text)
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .onDelete { lines.remove(atOffsets: $0) }
        }
        if !reading.unmatched.isEmpty {
            Section("Not found") { ForEach(Array(reading.unmatched.enumerated()), id: \.offset) { Text(verbatim: $0.element) } }
        }
        if !reading.withoutAmount.isEmpty {
            Section {
                Text(verbatim: reading.withoutAmount.joined(separator: ", "))
            } header: {
                Text("Left out, no amount given")
            }
        }
        FoodCookedWeightSection(cooked: $cooked)
    }

    private func choose(_ line: Binding<Row>, to other: FoodItem) {
        let old = line.wrappedValue.item
        line.wrappedValue.alternatives.removeAll { $0.id == other.id }
        line.wrappedValue.alternatives.insert(old, at: 0)
        line.wrappedValue.item = other
        let word = line.wrappedValue.word
        Task { await model.rememberChoice(word: word, foodId: other.id, repo: repo) }
    }
    private func close() { dismiss() }
    private func again() { editing = true }
    private func read() {
        if reading != nil, text == readText { editing = false; return }
        working = true
        let asked = text
        Task {
            let found = await model.readRecipe(asked, repo: repo)
            working = false
            guard let found else { return }
            name = found.name ?? name
            servings = found.servings.map { ($0 * 2).rounded() / 2 } ?? servings
            lines = found.lines.map {
                Row(text: $0.text, item: $0.item, grams: FoodPortionText.input($0.grams), assumed: $0.assumed, word: $0.word,
                    alternatives: $0.alternatives)
            }
            reading = found; readText = asked; editing = false
        }
    }
    private func save() {
        working = true
        Task {
            let saved = await model.saveRecipe(name: name, servings: servings,
                                               lines: lines.compactMap { line in line.amount.map { (item: line.item, grams: $0) } },
                                               cookedGrams: cookedGrams, repo: repo)
            working = false
            if saved { dismiss() }
        }
    }
}

/// What the finished dish weighs, asked wherever a pot is made or changed.
struct FoodCookedWeightSection: View {
    @Binding var cooked: String

    var body: some View {
        Section {
            HStack {
                TextField("Not weighed", text: $cooked).keyboardType(.decimalPad)
                Text("g").foregroundStyle(ForgeColor.secondary)
            }
        } header: {
            Text("Weight after cooking")
        } footer: {
            Text("Weigh the finished dish without the pot. Then you can log a plate by its weight. The nutrients stay those of the ingredients.")
        }
    }
}

extension FoodPortionText {
    /// A number as it stands in a text field: no thousands separator, so it reads back as what it is.
    static func input(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
    static func amount(_ text: String) -> Double? {
        guard let value = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
              value.isFinite, value > 0 else { return nil }
        return value
    }
}
#endif
