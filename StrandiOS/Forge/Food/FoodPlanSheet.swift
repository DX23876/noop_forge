#if os(iOS)
import SwiftUI
import StrandCore
import WhoopStore

/// Which day and meal some food is planned for.
struct FoodPlanSheet: View {
    let kind: FoodLog.MealKind
    /// Answers whether it was stored; the sheet stays open when it was not.
    let plan: (String, FoodLog.MealKind) async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var day = Date.now
    @State private var meal = FoodLog.MealKind.dinner
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Day", selection: $day, in: Self.range, displayedComponents: .date)
                        .environment(\.locale, AppLanguage.activeLocale)
                    Picker("Meal", selection: $meal) {
                        ForEach(FoodLog.MealKind.allCases, id: \.self) { Text(FoodText.meal($0)).tag($0) }
                    }
                } footer: {
                    Text("Planned food is not counted. On the day, one tap marks it as eaten.")
                }
            }
            .navigationTitle("Plan ahead")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Plan ahead", action: save).disabled(saving) }
            }
            .onAppear {
                meal = kind
                day = Calendar.current.date(byAdding: .day, value: 1, to: Self.range.lowerBound) ?? .now
            }
        }
        .tint(ForgeColor.accent)
        .presentationDetents([.medium])
    }

    /// Today to the last day a plan can be made for.
    static var range: ClosedRange<Date> {
        let today = Repository.logicalDay(.now)
        return today...(Calendar.current.date(byAdding: .day, value: FoodPlan.daysAhead, to: today) ?? today)
    }

    private func save() {
        saving = true
        Task {
            let done = await plan(Repository.localDayKey(day), meal)
            saving = false
            if done { dismiss() }
        }
    }
}

/// The Food page's sheets for supplements and planned food, as one modifier: the page's own chain is long enough.
struct FoodPlanSheets: ViewModifier {
    struct PlannedMeal: Identifiable {
        let id = UUID()
        let meal: FoodLog.Meal
    }

    let model: ForgeFoodModel
    @Binding var supplement: FoodSupplementSheet.Target?
    /// The logged meal being planned for another day.
    @Binding var planningMeal: PlannedMeal?
    /// The planned food whose amount is being changed.
    @Binding var changing: FoodPlanItem?
    @EnvironmentObject private var repo: Repository
    @State private var grams = ""

    func body(content: Content) -> some View {
        content
            .sheet(item: $supplement) { FoodSupplementSheet(target: $0, model: model).environmentObject(repo) }
            .sheet(item: $planningMeal) { planned in
                FoodPlanSheet(kind: planned.meal.kind) { day, kind in
                    await model.planFood(planned.meal.entries, day: day, meal: kind, repo: repo)
                }
            }
            .onChange(of: changing?.id) { if let item = changing { grams = FoodPortionText.input(item.grams) } }
            .alert("Change the amount", isPresented: isChanging, presenting: changing) { item in
                TextField("Grams", text: $grams).keyboardType(.decimalPad)
                Button("Cancel", role: .cancel) {}
                Button("Save") { change(item) }
            } message: { item in
                Text(item.name)
            }
    }

    private var isChanging: Binding<Bool> {
        Binding(get: { changing != nil }, set: { if !$0 { changing = nil } })
    }
    private func change(_ item: FoodPlanItem) {
        guard let amount = FoodPortionText.amount(grams) else { return }
        Task { await model.change(item, grams: amount, repo: repo) }
    }
}
#endif
