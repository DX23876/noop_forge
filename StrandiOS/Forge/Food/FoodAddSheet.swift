#if os(iOS)
import StrandDesign
import SwiftUI
import UIKit
import StrandCore
import WhoopStore

/// The add sheet: search, recent, favourites and own foods, a cart that is checked before anything is saved, a
/// quick calorie entry, the barcode scanner and, with the coach on, describing a meal.
struct FoodAddSheet: View {
    @FollowsSettings(FoodReminders.warnKey) private var followed
    let model: ForgeFoodModel
    /// The meal whose plus opened the sheet: everything added then joins it.
    var slot: FoodAddSlot? = nil

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var coach: AICoachEngine
    @Environment(\.dismiss) private var dismiss
    @AppStorage(FoodProductDataPrefs.modeKey) private var modeRaw = FoodProductDataMode.none.rawValue
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false
    @State private var search = FoodSearchModel()
    @State private var cart: [FoodCartLine] = []
    @State private var portionFor: FoodItem?
    @State private var showQuick = false
    @State private var showScan = false
    @State private var showDescribe = false
    @State private var showProductData = false
    @State private var meal: FoodLog.MealKind?
    @State private var time = Date.now
    @State private var saving = false
    @State private var quickAdded = 0
    @State private var mealEditor: FoodMealEditor.Target?
    @State private var namingCart = false
    @State private var cartName = ""
    @State private var keptCart = 0
    /// Text pasted from a chat app, shown in the food block preview.
    @State private var pastedBlock: PastedText?
    @State private var copiedTemplate = 0
    @State private var editingPot: FoodRecipe?
    @State private var weighingPot: FoodRecipe?
    @State private var plateGrams = ""
    @State private var showRecipeText = false
    /// What usually comes with the foods in the cart (`FoodCompanions`).
    @State private var companions: [FoodCompanions.Suggestion] = []
    /// What is usually eaten at this meal (`FoodUsual`).
    @State private var usual: [FoodUsual.Food] = []
    @State private var planningCart = false
    /// Asked when the sheet is closed with foods still in the cart, so a filled cart is never lost by one tap.
    @State private var confirmingDiscard = false

    private var mode: FoodProductDataMode { FoodProductDataMode(rawValue: modeRaw) ?? .none }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    FoodAddActions(coachOn: coachFeatureEnabled, scan: openScan, quick: openQuick, describe: openDescribe)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                if search.query.isEmpty {
                    FoodCompanionSection(offers: companions, add: addCompanion)
                    // At breakfast the breakfast foods, above everything that is only recent.
                    FoodUsualSection(kind: mealKind, foods: usualLeft, pick: pick, add: quickAdd, addAll: addUsual)
                    chatSection
                    recipeTextSection
                    if !model.pots.isEmpty { potsSection }
                    favouritesSection
                    FoodListSection(title: String(localized: "Recent"), items: recentLeft,
                                    empty: String(localized: "What you log shows up here."), loading: !search.listsLoaded, lastGrams: search.lastGrams,
                                    favouriteIds: model.favouriteIds, onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
                    if !search.mine.isEmpty {
                        Section {
                            NavigationLink {
                                mineList
                            } label: {
                                LabeledContent("My foods", value: "\(search.mine.count)")
                                    .font(ForgeFont.cardTitle)
                            }
                        } footer: {
                            Text("Foods you scan or type in, and your recipes.")
                        }
                    }
                    if mode == .none {
                        Section {
                            Button(action: openProductData) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Find branded products too").font(ForgeFont.text(.headline)).foregroundStyle(ForgeColor.text)
                                    Text("Choose online search or a download for your country. Until then Forge searches the German Nutrient Database and your own foods, offline.")
                                        .font(ForgeFont.text(.footnote)).foregroundStyle(ForgeColor.secondary)
                                }
                            }
                        }
                    }
                } else {
                    if let phrase = search.phrase { FoodPhraseSection(reading: phrase, swap: swapPhrase, add: addPhrase) }
                    FoodListSection(items: search.local, empty: nil, lastGrams: search.lastGrams,
                                    favouriteIds: model.favouriteIds, onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
                    if mode == .online {
                        Section("Open Food Facts") {
                            if search.onlineFailed {
                                Text("Online search is not reachable right now.").font(ForgeFont.text(.footnote)).foregroundStyle(ForgeColor.secondary)
                            }
                            ForEach(search.online) { item in
                                FoodItemRow(item: item, lastGrams: nil, isFavourite: model.favouriteIds.contains(item.id),
                                            onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
                            }
                        }
                    }
                }
            }
            .forgeListBackground()
            .overlay {
                if !search.query.isEmpty && search.searched && search.phrase == nil && search.local.isEmpty && search.online.isEmpty {
                    ContentUnavailableView.search
                }
            }
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search foods"))
            .navigationTitle(slot.map { Text(FoodText.meal($0.kind)) } ?? Text("Add food"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: close) } }
            .safeAreaInset(edge: .bottom) {
                if !cart.isEmpty {
                    FoodCartBar(cart: $cart, meal: $meal, time: $time, saving: saving, add: model.isAhead ? planShownDay : addCart,
                                saveAsMeal: nameCart, planLater: model.isAhead ? nil : { planningCart = true }, planning: model.isAhead,
                                overGoal: model.isAhead ? nil : overGoal)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.smooth, value: cart.isEmpty)
            .strandHaptic(.commit, trigger: quickAdded)
            .strandHaptic(.success, trigger: keptCart)
            .sheet(item: $mealEditor) { FoodMealEditor(model: model, target: $0).environmentObject(repo) }
            .alert("Save as meal", isPresented: $namingCart) {
                TextField("Name", text: $cartName)
                Button("Cancel", role: .cancel) {}
                Button("Save", action: keepCart)
            } message: {
                Text("Each food keeps its own values. The cart stays, so you can still add it now.")
            }
            .task(id: search.query) { await search.run(repo: repo, online: mode == .online) }
            .onAppear {
                time = startTime
                meal = slot?.mark
            }
            .task { await search.loadLists(repo: repo) }
            .sheet(item: $portionFor) { item in
                FoodPortionSheet(item: item, model: model, lastGrams: search.lastGrams[item.id], add: addLine)
            }
            .sheet(isPresented: $showQuick) {
                FoodQuickSheet(at: startTime, save: saveQuick)
            }
            .fullScreenCover(isPresented: $showScan) {
                FoodScanView(found: scanned).environmentObject(repo)
            }
            .sheet(isPresented: $showDescribe) {
                FoodDescribeSheet(add: addLines).environmentObject(repo).environmentObject(coach)
            }
            .sheet(isPresented: $showProductData) { FoodDataSettingsView().environmentObject(repo) }
            .sheet(item: $pastedBlock) { pasted in
                FoodBlockPreviewSheet(model: model, text: pasted.text).environmentObject(repo)
            }
            .strandHaptic(.success, trigger: copiedTemplate)
            .sheet(isPresented: $showRecipeText) { FoodRecipeTextSheet(model: model).environmentObject(repo) }
            .task(id: cart.map(\.item.id)) { await findCompanions() }
            .task(id: mealKind) { await findUsual() }
            .sheet(isPresented: $planningCart) { FoodPlanSheet(kind: mealKind, plan: planCart) }
            .alert("Log by weight", isPresented: Binding(get: { weighingPot != nil }, set: { if !$0 { weighingPot = nil } }), presenting: weighingPot) { pot in
                TextField("Grams", text: $plateGrams).keyboardType(.decimalPad)
                Button("Cancel", role: .cancel) {}
                Button("Log it") { logPlate(of: pot) }
            } message: { pot in
                Text(pot.cookedGrams == nil
                     ? "The whole pot counts as \(FoodText.grams(FoodPot.weight(of: pot))) g, the weight of its raw ingredients. Enter the weight after cooking under Change pot for an exact portion."
                     : "The whole pot weighs \(FoodText.grams(FoodPot.weight(of: pot))) g.")
            }
            .sheet(item: $editingPot) { FoodPotEditSheet(pot: $0, model: model).environmentObject(repo) }
            .confirmationDialog(Text(discardTitle), isPresented: $confirmingDiscard, titleVisibility: .visible) {
                Button("Discard", role: .destructive, action: discard)
                Button("Keep adding", role: .cancel) {}
            } message: {
                Text("Nothing in the cart is logged yet.")
            }
        }
        // A filled cart is not swiped away: Close asks first instead (decision 7, 2026-12-17).
        .interactiveDismissDisabled(!cart.isEmpty)
        // One tint wherever the sheet is opened from: Today's stack and Health's tint their bars differently.
        .tint(ForgeColor.accent)
    }

    /// Food from a cooking chat (plan "Topf aus Zutaten", Q1 and Q2): the template to give the AI app, and the paste
    /// of the block it writes back, which opens the preview.
    @ViewBuilder private var chatSection: some View {
        Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Copied block").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text("Copied in ChatGPT, Claude or Gemini").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                Spacer(minLength: 8)
                // The system's paste control: it reads the clipboard without asking "Allow Paste?" each time. iOS
                // draws it and ignores a smaller control size, so it stays the one filled button of the section.
                PasteButton(payloadType: String.self) { strings in
                    guard let text = strings.first, !text.isEmpty else { return }
                    Task { @MainActor in pastedBlock = PastedText(text: text) }
                }
                .labelStyle(.titleOnly)
                .buttonBorderShape(.capsule)
                .tint(ForgeColor.food)
            }
            // A text action without an icon, so both rows of the card start on the same line.
            Button("Copy the template for your AI app", action: copyTemplate)
                .font(ForgeFont.body)
                .foregroundStyle(ForgeColor.food)
        } header: {
            Text("From an AI chat")
        } footer: {
            Text("Give the template to your AI app while you plan a meal. It writes a block back with every ingredient, you check it here, and each ingredient is logged on its own")
        }
    }

    /// A recipe from anywhere, pasted as its ingredient list.
    private var recipeTextSection: some View {
        Section {
            Button("Recipe from a pasted ingredient list", systemImage: "list.clipboard") { showRecipeText = true }
                .font(ForgeFont.body)
                .foregroundStyle(ForgeColor.food)
        }
    }

    /// Pots of meal prep: one tap logs a portion (or half of one) as its share of every ingredient.
    @ViewBuilder private var potsSection: some View {
        Section {
            ForEach(model.pots, id: \.id) { pot in
                FoodPotRow(pot: pot,
                           log: { servings in logPortion(pot, servings) },
                           weigh: { plateGrams = ""; weighingPot = pot },
                           refill: { Task { await model.refill(pot, repo: repo) } },
                           edit: { editingPot = pot },
                           remove: { Task { await model.deletePot(pot, repo: repo) } })
            }
        } header: {
            Text("Pots")
        }
    }

    /// Kept meals and starred foods together, above everything else: what is eaten again and again sits first.
    @ViewBuilder private var favouritesSection: some View {
        Section {
            if model.savedMeals.isEmpty && model.favouriteFoods.isEmpty {
                Text("Star a food, build a meal, or keep one from its menu on the Food page, to find it here.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            ForEach(model.savedMeals) { meal in
                FoodSavedMealRow(meal: meal, log: logMeal, edit: editMeal, remove: removeMeal)
            }
            ForEach(model.favouriteFoods) { item in
                FoodItemRow(item: item, lastGrams: search.lastGrams[item.id] ?? model.lastGrams[item.id], isFavourite: true,
                            onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
            }
            Button("Build a meal", systemImage: "plus.square.on.square", action: buildMeal)
                .font(ForgeFont.cardTitle)
                .foregroundStyle(ForgeColor.food)
        } header: {
            Text("Favourites")
        }
    }

    private var mineList: some View {
        List {
            FoodListSection(items: search.mine, empty: nil, lastGrams: search.lastGrams, favouriteIds: model.favouriteIds,
                            onPick: pick, onFavourite: favourite, onQuickAdd: quickAdd)
        }
        .forgeListBackground()
        .navigationTitle("My foods")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Actions

    private var startTime: Date { slot?.at ?? model.defaultTime() }
    /// The cart's clock time on the shown day. The picker sets hours and minutes only, so at 01:00 on today (the
    /// evening before, by the 04:00 day) a picked 22:00 would land on the calendar date's evening, a day ahead;
    /// placed on the shown logical day it stays on the page it was added from.
    private var loggedAt: Date { LogicalDay.moment(onDay: model.day, timeOf: time) ?? time }
    private func copyTemplate() {
        UIPasteboard.general.string = FoodBlockFormat.template(language: Locale.current.language.languageCode?.identifier ?? "en")
        copiedTemplate += 1
    }
    /// A portion of a pot is logged at once, at the sheet's time and meal; the sheet closes unless the cart holds more.
    private func logPortion(_ pot: FoodRecipe, _ servings: Double) {
        Task {
            guard await model.logPortion(of: pot, servings: servings, at: loggedAt, meal: meal ?? slot?.mark, repo: repo) else { return }
            if cart.isEmpty { dismiss() }
        }
    }
    private func logPlate(of pot: FoodRecipe) {
        guard let grams = FoodPortionText.amount(plateGrams), let servings = FoodPot.servings(forGrams: grams, in: pot) else { return }
        logPortion(pot, servings)
    }
    private func findCompanions() async {
        guard !cart.isEmpty, let store = await repo.storeHandle() else { companions = []; return }
        let found = await FoodCompanions.suggest(store: store, cart: cart.map(\.item.id), day: LogicalDay.key(loggedAt), meal: meal ?? slot?.kind)
        if !Task.isCancelled { companions = found }
    }
    /// The meal this sheet adds to: the picked one, the one it was opened from, or the hour's.
    private var mealKind: FoodLog.MealKind { meal ?? slot?.kind ?? .around(time) }
    private func findUsual() async {
        guard let store = await repo.storeHandle() else { return }
        let found = await FoodUsual.foods(store: store, day: model.day, kind: mealKind)
        if !Task.isCancelled { usual = found }
    }
    /// The usual foods that are not in the cart yet.
    private var usualLeft: [FoodUsual.Food] {
        let ids = Set(cart.map(\.item.id))
        return usual.filter { !ids.contains($0.item.id) }
    }
    private func addUsual() { for food in usualLeft { quickAdd(food.item, food.grams) } }
    /// The recent foods the list has not shown above already.
    private var recentLeft: [FoodItem] {
        let shown = model.favouriteIds.union(usualLeft.map(\.item.id))
        return search.recents.filter { !shown.contains($0.id) }
    }
    private func planCart(day: String, meal: FoodLog.MealKind) async -> Bool {
        guard await model.planFood(cart, day: day, meal: meal, repo: repo) else { return false }
        cart.removeAll()
        dismiss()
        return true
    }
    /// On a day ahead the cart is planned for the shown day.
    private func planShownDay() {
        saving = true
        Task {
            let done = await model.planFood(cart, day: model.day, meal: mealKind, repo: repo)
            saving = false
            if done { dismiss() }
        }
    }
    private func addCompanion(_ offer: FoodCompanions.Suggestion) {
        quickAdd(offer.item, offer.grams)
    }
    private func close() {
        if cart.isEmpty { dismiss() } else { confirmingDiscard = true }
    }
    private func discard() {
        cart.removeAll()
        dismiss()
    }
    private var discardTitle: String {
        cart.count == 1 ? String(localized: "Discard 1 item?") : String(localized: "Discard \(cart.count) items?")
    }
    private func openProductData() { showProductData = true }
    private func openScan() { showScan = true }
    private func openQuick() { showQuick = true }
    private func openDescribe() { showDescribe = true }
    private func pick(_ item: FoodItem) { portionFor = item }
    private func addLine(_ line: FoodCartLine) { cart.append(line) }
    private func addLines(_ lines: [FoodCartLine]) { cart.append(contentsOf: lines) }
    /// A typed meal goes into the cart, where every amount is still open to change, and the field is free again.
    private func swapPhrase(at index: Int, to food: FoodItem) { search.swapPhrase(at: index, to: food, repo: repo) }
    private func addPhrase(_ reading: FoodPhrase.Reading) {
        cart.append(contentsOf: reading.lines.map { FoodCartLine(item: $0.item, grams: $0.grams, portionLabel: $0.portionLabel) })
        search.query = ""
        quickAdded += 1
    }
    private func quickAdd(_ item: FoodItem, _ grams: Double) {
        cart.append(FoodItemRow.quickLine(item, grams))
        quickAdded += 1
    }

    /// A kept meal is logged at once; the sheet closes unless the cart still holds something to add.
    private func logMeal(_ meal: FoodSavedMeal) {
        Task {
            let done = model.isAhead ? await model.planFood(meal, day: model.day, meal: mealKind, repo: repo)
                                     : await model.logSavedMeal(meal, slot: slot, repo: repo)
            guard done else { return }
            if cart.isEmpty { dismiss() }
        }
    }

    /// The warning while logging: only while losing weight, with the switch on, when the cart takes the day more than
    /// 20 % over its goal.
    private var overGoal: (dayKcal: Double, goalKcal: Double)? {
        let cartDay = FoodLog.day(of: loggedAt)
        guard FoodReminders.warnOn, let goal = model.calories(for: cartDay)?.kcal else { return nil }
        let adding = NutrientAmounts.sum(cart.map(\.totals))[.energyKcal] ?? 0
        let before = cartDay == model.day ? model.eatenKcal : 0
        return FoodGoalState.overWarning(dayKcal: before, adding: adding, goalKcal: goal, losing: model.losingWeight)
            .map { ($0, goal) }
    }

    private func removeMeal(_ meal: FoodSavedMeal) { Task { await model.deleteMeal(meal, repo: repo) } }
    private func editMeal(_ meal: FoodSavedMeal) { mealEditor = .edit(meal) }
    private func buildMeal() { mealEditor = .new }
    private func nameCart() {
        cartName = FoodText.meal(meal ?? FoodLog.MealKind.around(time))
        namingCart = true
    }
    private func keepCart() {
        let name = cartName
        let lines = cart
        Task { if await model.saveMeal(name: name, cart: lines, repo: repo) { keptCart += 1 } }
    }

    private func scanned(_ item: FoodItem) {
        showScan = false
        portionFor = item
        Task { await search.loadLists(repo: repo) }
    }

    private func favourite(_ item: FoodItem, _ on: Bool) {
        Task { await model.setFavourite(item, on: on, repo: repo); await search.loadLists(repo: repo) }
    }

    /// The quick sheet stays open until the entry is stored; a failed save keeps its input there (decision 7).
    private func saveQuick(_ quick: FoodQuickEntry) async -> Bool {
        var entry = quick
        entry.meal = slot?.mark
        guard await model.quick(entry, repo: repo) else { return false }
        showQuick = false
        if cart.isEmpty { dismiss() }
        return true
    }

    private func addCart() {
        saving = true
        Task {
            let done = await model.log(cart, at: loggedAt, meal: meal, repo: repo, coach: coach)
            saving = false
            if done { dismiss() }
        }
    }
}
/// Pasted text, so the preview sheet can be presented as an item.
struct PastedText: Identifiable {
    let id = UUID()
    let text: String
}

/// One pot in the add sheet: its name, the portions left of all, and logging one or half a portion.
struct FoodPotRow: View {
    let pot: FoodRecipe
    let log: (Double) -> Void
    /// Asks for the plate's weight and logs that share.
    let weigh: () -> Void
    let refill: () -> Void
    let edit: () -> Void
    let remove: () -> Void

    private var left: Double { FoodPot.left(in: pot) }

    /// The row opens the pot's menu; the capsule logs one portion in one tap, like a favourite's quick add.
    var body: some View {
        HStack(spacing: 12) {
            Menu {
                Button("Log one portion", systemImage: "plus") { log(1) }
                Button("Log half a portion", systemImage: "circle.lefthalf.filled") { log(0.5) }
                Button("Log by weight", systemImage: "scalemass", action: weigh)
                Button("Cooked again", systemImage: "arrow.counterclockwise", action: refill)
                Button("Change pot", systemImage: "pencil", action: edit)
                Button("Delete pot", systemImage: "trash", role: .destructive, action: remove)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(pot.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).lineLimit(2)
                    Text("\(FoodPortionText.servings(left)) of \(FoodPortionText.servings(pot.servings)) portions left")
                        .font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button { log(1) } label: {
                HStack(spacing: 4) {
                    Text("1 portion")
                    Image(systemName: "plus").fontWeight(.bold)
                }
                .font(ForgeFont.caption.weight(.semibold))
                .foregroundStyle(ForgeColor.food)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(ForgeColor.fill, in: .capsule)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Log a portion of \(pot.name)"))
        }
    }
}
#endif
