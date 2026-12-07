import SwiftUI
import StrandDesign
import StrandCore
import WhoopStore

// The journal's sheets (journal plan 2026-12-07, section 2): one entry in detail, the catalogue, an own entry,
// the tidy-up of imported wordings and the one-tap sets. Shared by the iPhone and the Mac.
//
// Analysis migration required: no.

/// A sheet's frame: a title, Done, and the content scrolling under it.
struct JournalSheetFrame<Content: View>: View {
    let title: String
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder let content: () -> Content

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) { content() }
                    .padding(16)
            }
            .navigationTitle(Text(verbatim: title))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 560)
        #endif
    }
}

// MARK: - Effect wording

/// What a stored comparison says, in plain words: never a cause, only what went together.
enum JournalEffectText {
    static func outcome(_ key: String) -> String {
        switch key {
        case "recovery": return String(localized: "Charge")
        case "hrv": return "HRV"
        case "rhr": return String(localized: "Resting HR")
        case "sleep_performance": return String(localized: "Rest")
        case "deep_share": return String(localized: "Deep sleep")
        default: return JournalBehaviourNames.name(key, languageTag: JournalLanguage.tag) ?? key
        }
    }

    static func amount(_ row: BehaviourEffectRow) -> String {
        let delta = abs(JournalInsights.shownDelta(row) ?? 0)
        let number = delta.formatted(.number.precision(.fractionLength(0...1)))
        switch row.outcome {
        case "hrv": return "\(number) ms"
        case "rhr": return "\(number) bpm"
        case "deep_share": return "\(number) %"
        default: return number
        }
    }

    static func lag(_ days: Int) -> String {
        switch days {
        case 0: return String(localized: "the same day")
        case 1: return String(localized: "the next morning")
        default: return String(localized: "\(days) days later")
        }
    }

    /// One sentence for one row, for example "Charge 8 lower the next morning on days with it".
    static func line(_ row: BehaviourEffectRow) -> String {
        let higher = (JournalInsights.shownDelta(row) ?? 0) > 0
        let what = outcome(row.outcome), size = amount(row), when = lag(row.lag)
        switch row.kind {
        case "amount":
            let step = row.behaviourId == "caffeine" ? String(localized: "100 mg") : String(localized: "unit")
            return higher ? String(localized: "\(what) \(size) higher \(when) for each \(step) more")
                          : String(localized: "\(what) \(size) lower \(when) for each \(step) more")
        case "timing":
            return higher ? String(localized: "\(what) \(size) higher \(when) when it was late")
                          : String(localized: "\(what) \(size) lower \(when) when it was late")
        default:
            return higher ? String(localized: "\(what) \(size) higher \(when) on days with it")
                          : String(localized: "\(what) \(size) lower \(when) on days with it")
        }
    }

    static func stage(_ row: BehaviourEffectRow) -> String {
        switch row.stage {
        case "clear": return String(localized: "Clear")
        case "tendency": return String(localized: "First tendency")
        default: return String(localized: "Collecting")
        }
    }
}

// MARK: - Entry editor

/// One entry for the shown day: yes or no, amount, time and minutes, more intakes, and below it the entry's
/// last eight weeks and what it went with.
struct JournalEntryEditor: View {
    @ObservedObject var model: JournalBookModel
    let row: JournalBook.Row

    @State private var yes = true
    @State private var amountText = ""
    @State private var hasTime = false
    @State private var time = Date()
    @State private var minutes = 0.0
    @State private var history: [JournalObservation] = []
    @Environment(\.dismiss) private var dismiss

    private var entry: JournalBook.Entry? { model.entries[row.id] }
    private var captures: [String] { entry?.captures ?? [] }

    var body: some View {
        JournalSheetFrame(title: entry?.name ?? row.id) {
            if model.page?.canEdit == true && !(entry?.isFeeling ?? false) { form }
            historySection
            effectSection
        }
        .task {
            yes = row.answer ?? true
            amountText = row.amount.map { $0 == $0.rounded() ? String(Int($0)) : String($0) } ?? ""
            if let m = row.minuteOfDay {
                hasTime = true
                time = Calendar.current.date(bySettingHour: (m % 1440) / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
            }
            minutes = row.durationMinutes ?? 0
            history = await model.history(row.id)
        }
    }

    private var amount: Double? { Double(amountText.replacingOccurrences(of: ",", with: ".")) }
    private var minuteOfDay: Int? { hasTime ? JournalBookModel.minuteNow(time) : nil }

    private var form: some View {
        NoopCard(padding: 16) {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Answer", selection: $yes) {
                    Text("Yes").tag(true)
                    Text("No").tag(false)
                }
                .pickerStyle(.segmented)
                if yes {
                    if captures.contains("amount") {
                        HStack {
                            TextField(String(localized: "Amount"), text: $amountText)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                                .textFieldStyle(.roundedBorder)
                            if let unit = entry?.unitName { Text(verbatim: unit).foregroundStyle(StrandPalette.textSecondary) }
                        }
                        if let presets = entry?.presets, !presets.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(presets, id: \.id) { preset in
                                        Button {
                                            amountText = preset.amount == preset.amount.rounded()
                                                ? String(Int(preset.amount)) : String(preset.amount)
                                        } label: {
                                            Text(verbatim: "\(preset.name) · \(JournalFormat.amount(preset.amount, unit: entry?.unitName))")
                                                .font(StrandFont.footnote)
                                                .padding(.horizontal, 10).padding(.vertical, 6)
                                                .background(Capsule().fill(StrandPalette.surfaceInset))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    if captures.contains("time") || captures.contains("amount") {
                        Toggle("With time", isOn: $hasTime)
                        if hasTime {
                            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                        }
                    }
                    if captures.contains("duration") {
                        Stepper(value: $minutes, in: 0...600, step: 5) {
                            Text("\(Int(minutes)) minutes")
                        }
                    }
                }
                HStack(spacing: 12) {
                    Button {
                        Task {
                            await model.answer(row.id, yes: yes, amount: yes ? amount : nil, unit: entry?.unit,
                                               minute: yes ? minuteOfDay : nil, duration: yes && minutes > 0 ? minutes : nil,
                                               origin: row.state == "suggested" ? .edited : .new)
                            dismiss()
                        }
                    } label: { Text("Save").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    if yes && captures.contains("amount") && row.state == "answered" {
                        Button {
                            Task {
                                await model.addIntake(row.id, amount: amount, unit: entry?.unit,
                                                      minute: minuteOfDay ?? (model.day == JournalBookModel.today
                                                                              ? JournalBookModel.minuteNow() : nil))
                                dismiss()
                            }
                        } label: { Text("Add another").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                    }
                }
                .controlSize(.large)
            }
        }
    }

    // MARK: History

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last eight weeks").strandOverline()
            NoopCard(padding: 16) {
                let byDay = Dictionary(history.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })
                let days = (0..<56).reversed().map { JournalBookModel.day(offset: $0) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(days, id: \.self) { day in
                        let o = byDay[day]
                        RoundedRectangle(cornerRadius: 4)
                            .fill(color(o))
                            .frame(height: 18)
                            .accessibilityLabel(Text(verbatim: "\(day): \(o?.answer == true ? "yes" : o?.answer == false ? "no" : "-")"))
                    }
                }
                let amounts = history.compactMap(\.amount)
                if !amounts.isEmpty {
                    let average = amounts.reduce(0, +) / Double(amounts.count)
                    Text("On average \(JournalFormat.amount(average, unit: entry?.unitName)) on days with it")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                        .padding(.top, 8)
                }
            }
        }
    }

    private func color(_ o: JournalObservation?) -> Color {
        if let scale = o?.scale { return StrandPalette.accent.opacity(0.2 + Double(scale) * 0.15) }
        switch o?.answer {
        case true?: return StrandPalette.accent
        case false?: return StrandPalette.accent.opacity(0.18)
        default: return StrandPalette.surfaceInset
        }
    }

    // MARK: Effects

    @ViewBuilder private var effectSection: some View {
        let rows = model.effects.filter { ($0.behaviourId == row.id || $0.behaviourId.hasPrefix(row.id + ".")) && $0.shown }
        let progress = model.progress.first { $0.behaviourId == row.id }
        VStack(alignment: .leading, spacing: 8) {
            Text("What it went with").strandOverline()
            NoopCard(padding: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    if rows.isEmpty {
                        Text(progress.map { JournalProgressText.line($0, name: entry?.name ?? row.id) }
                             ?? String(localized: "Nothing to show yet. Days both with and without it are needed."))
                            .font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(rows, id: \.outcome) { r in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: JournalEffectText.line(r)).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                            Text(verbatim: [JournalEffectText.stage(r), String(localized: "\(r.nWith + r.nWithout) days")].joined(separator: " · "))
                                .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                        }
                    }
                    Text("What went together, not what caused it.")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
    }
}

/// How far an entry is from its first insight, without streaks or points.
enum JournalProgressText {
    static func line(_ p: JournalInsights.Progress, name: String) -> String {
        let withIt = p.side == "with"
        if p.nextStage == "clear" {
            return withIt ? String(localized: "\(name): \(p.daysNeeded) more days with it until it is clear.")
                          : String(localized: "\(name): \(p.daysNeeded) more days without it until it is clear.")
        }
        return withIt ? String(localized: "\(name): \(p.daysNeeded) more days with it, then a first tendency.")
                      : String(localized: "\(name): \(p.daysNeeded) more days without it, then a first tendency.")
    }
}

// MARK: - Catalogue

/// "What should I ask?": every entry by category, searchable, each with its switch and its options.
struct JournalCatalogSheet: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var coach: AICoachEngine
    @ObservedObject var model: JournalBookModel
    @State private var search = ""
    @State private var showOwn = false

    var body: some View {
        JournalSheetFrame(title: String(localized: "What to ask")) {
            TextField(String(localized: "Search"), text: $search)
                .textFieldStyle(.roundedBorder)
            Button { showOwn = true } label: { Label("Own entry", systemImage: "plus.circle.fill") }
                .buttonStyle(.borderedProminent)
            let entries = (model.page?.entries ?? []).filter { !$0.archived && !$0.derived }
                .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            let categories = JournalBehaviourCategory.displayOrder.map(\.rawValue)
            ForEach(categories, id: \.self) { category in
                let rows = entries.filter { $0.category == category }.sorted { $0.sortIndex < $1.sortIndex }
                if !rows.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: rows[0].categoryName).strandOverline()
                        NoopCard(padding: 12) {
                            VStack(spacing: 0) {
                                ForEach(Array(rows.enumerated()), id: \.element.id) { index, entry in
                                    if index > 0 { Divider().overlay(StrandPalette.hairline) }
                                    catalogRow(entry)
                                }
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showOwn) { JournalOwnEntrySheet(model: model).environmentObject(coach) }
    }

    private func catalogRow(_ entry: JournalBook.Entry) -> some View {
        HStack(spacing: 12) {
            Image(systemName: entry.symbol).foregroundStyle(StrandPalette.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: entry.name).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                if entry.section == JournalSection.mostlySame.rawValue {
                    Text("Mostly the same").font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                }
            }
            Spacer()
            if !entry.isFeeling {
                Menu {
                    Button(entry.section == JournalSection.mostlySame.rawValue ? "Ask daily" : "Move to Mostly the same") {
                        Task { await model.setSection(entry.id, mostlySame: entry.section != JournalSection.mostlySame.rawValue) }
                    }
                    Button(entry.coachPrivate ? "Share with the coach" : "Keep from the coach") {
                        Task { await model.setCoachPrivate(entry.id, !entry.coachPrivate) }
                    }
                    if !entry.autoSources.isEmpty {
                        Button(entry.autoMissingIsNo ? "Ask when no data comes" : "Always recorded by a source") {
                            Task { await model.setAutoMissingIsNo(entry.id, !entry.autoMissingIsNo) }
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle").foregroundStyle(StrandPalette.textSecondary) }
                .menuStyle(.borderlessButton)
                .fixedSize()
                Toggle("", isOn: Binding(get: { entry.active }, set: { on in Task { await model.setActive(entry.id, on) } }))
                    .labelsHidden()
            }
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Own entry

/// The assistant for an own entry: name, category, what to record, when to ask. With the coach on, one sentence
/// fills the fields.
struct JournalOwnEntrySheet: View {
    @EnvironmentObject private var coach: AICoachEngine
    @ObservedObject var model: JournalBookModel
    var startName = ""
    var onCreated: (String) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss

    @State private var sentence = ""
    @State private var asking = false
    @State private var note: String?
    @State private var name = ""
    @State private var category = JournalBehaviourCategory.other.rawValue
    @State private var amount = false
    @State private var time = false
    @State private var duration = false
    @State private var unit = JournalUnit.mg.rawValue
    @State private var evening = false
    @State private var mostlySame = false

    var body: some View {
        JournalSheetFrame(title: String(localized: "Own entry")) {
            if CoachFeaturePrefs.isEnabled && coach.isConfigured {
                NoopCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Describe it in one sentence").font(StrandFont.subhead.weight(.semibold))
                        TextField(String(localized: "I take 2 g of glycine before bed"), text: $sentence, axis: .vertical)
                            .textFieldStyle(.roundedBorder)
                        Button { Task { await suggest() } } label: {
                            if asking { ProgressView() } else { Label("Fill in", systemImage: "sparkles") }
                        }
                        .buttonStyle(.bordered)
                        .disabled(sentence.trimmingCharacters(in: .whitespaces).isEmpty || asking)
                        if let note { Text(verbatim: note).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary) }
                    }
                }
            }
            NoopCard(padding: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    TextField(String(localized: "Name"), text: $name).textFieldStyle(.roundedBorder)
                    Picker("Category", selection: $category) {
                        ForEach(JournalBehaviourCategory.displayOrder, id: \.self) {
                            Text(verbatim: JournalBehaviourNames.categoryName($0, languageTag: JournalLanguage.tag)).tag($0.rawValue)
                        }
                    }
                    Text("What to record").strandOverline()
                    Toggle("How much", isOn: $amount)
                    if amount {
                        Picker("Unit", selection: $unit) {
                            ForEach([JournalUnit.mg, .g, .ug, .iu, .ml, .drinks, .minutes], id: \.self) {
                                Text(verbatim: $0.rawValue).tag($0.rawValue)
                            }
                        }
                    }
                    Toggle("When", isOn: $time)
                    Toggle("How long", isOn: $duration)
                    Toggle("Ask in the evening", isOn: $evening)
                    Toggle("Rarely changes (Mostly the same)", isOn: $mostlySame)
                }
            }
            Button {
                Task {
                    let own = JournalBook.OwnEntry(
                        name: name.trimmingCharacters(in: .whitespaces), category: category,
                        captures: [amount ? "amount" : nil, time ? "time" : nil, duration ? "duration" : nil].compactMap { $0 },
                        unit: amount ? unit : nil,
                        section: mostlySame ? JournalSection.mostlySame.rawValue : JournalSection.daily.rawValue,
                        askWhen: evening ? JournalAskWhen.evening.rawValue : JournalAskWhen.morning.rawValue)
                    if let id = await model.create(own) { onCreated(id) }
                    dismiss()
                }
            } label: { Text("Add").frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .onAppear { if name.isEmpty { name = startName } }
    }

    private func suggest() async {
        asking = true
        defer { asking = false }
        switch await coach.journalAssistantEntry(for: sentence) {
        case .own(let own)?:
            name = own.name
            category = own.category
            amount = own.captures.contains("amount")
            time = own.captures.contains("time")
            duration = own.captures.contains("duration")
            unit = own.unit ?? unit
            evening = own.askWhen == JournalAskWhen.evening.rawValue
            mostlySame = own.section == JournalSection.mostlySame.rawValue
            note = String(localized: "Check the fields, then add.")
        case .catalogue(let id)?:
            await model.setActive(id, true)
            note = String(localized: "The journal already has this: \(JournalAnswers.label(forStored: id, languageTag: JournalLanguage.tag)). It is now asked.")
        case nil:
            note = String(localized: "The coach could not fill this in. Fill in the fields yourself.")
        }
    }
}

// MARK: - Tidy-up

/// Imported wordings the journal does not know yet: sort each once, to an entry, as a new one, or leave it out.
/// With the coach on it proposes all of them at once; nothing changes before the wearer confirms.
struct JournalTidyUpSheet: View {
    @EnvironmentObject private var coach: AICoachEngine
    @ObservedObject var model: JournalBookModel
    @State private var suggestions: [JournalCleanup.Suggestion] = []
    @State private var accepted: Set<String> = []
    @State private var asking = false
    @State private var failed = false
    @State private var picking: JournalBook.Unsorted?
    @State private var creating: JournalBook.Unsorted?

    var body: some View {
        JournalSheetFrame(title: String(localized: "Tidy up")) {
            Text("These questions came with an import and fit no entry yet. Sort each once; every answer follows it.")
                .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if CoachFeaturePrefs.isEnabled && coach.isConfigured && suggestions.isEmpty && !model.unsorted.isEmpty {
                Button { Task { await ask() } } label: {
                    if asking { ProgressView() } else { Label("Let the coach propose", systemImage: "sparkles") }
                }
                .buttonStyle(.bordered)
                .disabled(asking)
                Text("Only the question texts are sent, never your answers.")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                if failed {
                    Text("The coach could not be reached or gave no usable answer. Sort them yourself or try again.")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                }
            }
            if !suggestions.isEmpty { proposals }
            ForEach(model.unsorted, id: \.wording) { item in
                NoopCard(padding: 12) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: item.wording).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                            Text("\(item.answers) answers").font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                        }
                        Spacer()
                        Menu {
                            Button("Assign to an entry") { picking = item }
                            Button("New entry") { creating = item }
                            Button("Leave out", role: .destructive) { Task { await model.decide(item.wording, behaviourId: nil) } }
                        } label: { Image(systemName: "ellipsis.circle") }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
            }
            if model.unsorted.isEmpty {
                Text("Nothing left to sort.").font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .sheet(item: $picking) { item in
            JournalEntryPicker(entries: model.page?.entries ?? []) { id, qualifier in
                Task { await model.decide(item.wording, behaviourId: id, qualifier: qualifier) }
            }
        }
        .sheet(item: $creating) { item in
            JournalOwnEntrySheet(model: model, startName: item.wording.trimmingCharacters(in: CharacterSet(charactersIn: "?"))) { id in
                Task { await model.decide(item.wording, behaviourId: id) }
            }
            .environmentObject(coach)
        }
    }

    private var proposals: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("The coach proposes").strandOverline()
            NoopCard(padding: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(suggestions, id: \.wording) { s in
                        Toggle(isOn: Binding(get: { accepted.contains(s.wording) },
                                             set: { if $0 { accepted.insert(s.wording) } else { accepted.remove(s.wording) } })) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: s.wording).font(StrandFont.subhead)
                                Text(verbatim: proposalText(s)).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                            }
                        }
                    }
                    Button {
                        Task {
                            await model.apply(suggestions.filter { accepted.contains($0.wording) })
                            suggestions = []
                        }
                    } label: { Text("Apply \(accepted.count)").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .disabled(accepted.isEmpty)
                }
            }
        }
    }

    private func proposalText(_ s: JournalCleanup.Suggestion) -> String {
        switch s.action {
        case "map":
            let key = s.qualifier.map { "\(s.behaviourId ?? "").\($0)" } ?? (s.behaviourId ?? "")
            return "→ " + JournalAnswers.label(forStored: key, languageTag: JournalLanguage.tag)
        case "new": return String(localized: "New entry: \(s.own?.name ?? s.wording)")
        default: return String(localized: "Leave out")
        }
    }

    private func ask() async {
        asking = true
        failed = false
        defer { asking = false }
        guard let result = await coach.journalCleanupSuggestions(for: model.unsorted.map(\.wording)) else {
            failed = true
            return
        }
        suggestions = result
        accepted = Set(result.map(\.wording))
    }
}

extension JournalBook.Unsorted: @retroactive Identifiable {
    public var id: String { wording }
}

/// Picks the entry a wording means; a feeling asks for its end.
struct JournalEntryPicker: View {
    let entries: [JournalBook.Entry]
    let pick: (String, String?) -> Void
    @State private var search = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        JournalSheetFrame(title: String(localized: "Assign to an entry")) {
            TextField(String(localized: "Search"), text: $search).textFieldStyle(.roundedBorder)
            let shown = entries.filter { !$0.archived && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
            ForEach(shown) { entry in
                if entry.isFeeling {
                    HStack {
                        Text(verbatim: entry.name).font(StrandFont.subhead)
                        Spacer()
                        Button(entry.steps.first?.word ?? "low") { pick(entry.id, "low"); dismiss() }.buttonStyle(.bordered)
                        Button(entry.steps.last?.word ?? "high") { pick(entry.id, "high"); dismiss() }.buttonStyle(.bordered)
                    }
                } else {
                    Button { pick(entry.id, nil); dismiss() } label: {
                        HStack {
                            Image(systemName: entry.symbol).frame(width: 24)
                            Text(verbatim: entry.name)
                            Spacer()
                            Text(verbatim: entry.categoryName).font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Sets

/// A one-tap set ("Morning": creatine 5 g, magnesium 300 mg): its name and its entries with amounts.
struct JournalStackEditor: View {
    @ObservedObject var model: JournalBookModel
    @State var stack: JournalStack
    @State private var picking = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        JournalSheetFrame(title: String(localized: "Set")) {
            TextField(String(localized: "Name, for example Morning"), text: $stack.name).textFieldStyle(.roundedBorder)
            ForEach(stack.items.indices, id: \.self) { i in
                let entry = model.entries[stack.items[i].behaviourId]
                NoopCard(padding: 12) {
                    HStack(spacing: 12) {
                        Text(verbatim: entry?.name ?? stack.items[i].behaviourId).font(StrandFont.subhead)
                        Spacer()
                        if entry?.captures.contains("amount") == true {
                            TextField(String(localized: "Amount"), value: $stack.items[i].amount, format: .number)
                                .frame(width: 80)
                                .textFieldStyle(.roundedBorder)
                            Text(verbatim: entry?.unitName ?? "").foregroundStyle(StrandPalette.textSecondary)
                        }
                        Button(role: .destructive) { stack.items.remove(at: i) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.plain)
                    }
                }
            }
            Button { picking = true } label: { Label("Add entry", systemImage: "plus") }.buttonStyle(.bordered)
            Button {
                Task {
                    stack.updatedTs = Int(Date().timeIntervalSince1970)
                    await model.save(stack)
                    dismiss()
                }
            } label: { Text("Save").frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(stack.name.trimmingCharacters(in: .whitespaces).isEmpty || stack.items.isEmpty)
        }
        .sheet(isPresented: $picking) {
            JournalEntryPicker(entries: (model.page?.entries ?? []).filter { !$0.isFeeling && !$0.derived }) { id, _ in
                let entry = model.entries[id]
                stack.items.append(.init(behaviourId: id, amount: entry?.presets.first?.amount, unit: entry?.unit))
            }
        }
    }
}
