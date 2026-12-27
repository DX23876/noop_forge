#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore

/// What the sober page asks for on a sheet.
enum SoberSheet: Identifiable {
    case choose, start(SoberKind), urge(String, SoberEntry?), relapse(String), use(String), resume(String), since(String), edit(String)

    var id: String {
        switch self {
        case .choose: return "choose"
        case .start(let kind): return "start.\(kind.rawValue)"
        case .urge(let id, let entry): return "urge.\(id).\(entry?.id ?? "")"
        case .relapse(let id): return "relapse.\(id)"
        case .use(let id): return "use.\(id)"
        case .resume(let id): return "resume.\(id)"
        case .since(let id): return "since.\(id)"
        case .edit(let id): return "edit.\(id)"
        }
    }
}

struct SoberSheetView: View {
    let sheet: SoberSheet
    let model: SoberPageModel

    var body: some View {
        NavigationStack {
            switch sheet {
            case .choose: SoberChooseSheet(model: model)
            case .start(let kind): SoberStartSheet(kind: kind, model: model)
            case .urge(let id, let entry): SoberUrgeSheet(counterId: id, entry: entry, model: model)
            case .relapse(let id): SoberRelapseSheet(counterId: id, model: model)
            case .use(let id): SoberUseSheet(counterId: id, model: model)
            case .resume(let id): SoberResumeSheet(counterId: id, model: model)
            case .since(let id): SoberSinceSheet(counterId: id, model: model)
            case .edit(let id): SoberEditSheet(counterId: id, model: model)
            }
        }
    }
}

/// The frame of a sheet that saves: its name, "Cancel", the one button, and the refusal beside the fields it is about.
/// The sheet stays open with everything in it until the entry is stored.
private struct SoberForm<Content: View>: View {
    let title: LocalizedStringKey
    var act: LocalizedStringKey = "Save"
    var enabled = true
    let save: () async -> SoberPageModel.Outcome
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        Form {
            if let problem {
                Section { Text(verbatim: problem).font(ForgeFont.body).foregroundStyle(ForgeColor.text) }
            }
            content()
        }
        .forgeListBackground()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                if saving { ProgressView() } else { Button(act, action: confirm).disabled(!enabled) }
            }
        }
    }

    private func confirm() {
        saving = true
        Task {
            let outcome = await save()
            saving = false
            problem = outcome.text
            if outcome == .done { dismiss() }
        }
    }
}

/// The notice before a first day, word for word, with one yes. Nothing starts without it.
private struct SoberNoticePage: View {
    let notice: SoberSafety.Notice
    let yes: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let lines = notice.body.map(\.words)
        ForgeConsentPage(title: notice.title.words, text: lines.first ?? "",
                         points: zip(["stethoscope", "phone"], lines.dropFirst()).map { .init(symbol: $0, text: $1) },
                         source: URL(string: notice.source.url).map { (notice.source.name, $0) },
                         moreSources: notice.more.compactMap { s in URL(string: s.url).map { (s.name, $0) } },
                         yes: String(localized: "I have read this"), no: String(localized: "Not now"),
                         onYes: yes, onNo: { dismiss() })
    }
}

/// A further counter beside the ones there are.
private struct SoberChooseSheet: View {
    @ObservedObject var model: SoberPageModel
    @Environment(\.dismiss) private var dismiss
    @State private var kind: SoberKind?

    var body: some View {
        if let kind {
            SoberStartSheet(kind: kind, model: model)
        } else {
            ScrollView {
                SoberKindList(taken: Set(model.counters.filter { $0.status.state != .ended }.map(\.status.kind))) { kind = $0 }
                    .padding(ForgeSpacing.gutterDetail)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle("Count something else")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

/// The first day: the notice where there is one, then what and since when. Money and time are asked for and never needed.
private struct SoberStartSheet: View {
    let kind: SoberKind
    let model: SoberPageModel
    @EnvironmentObject private var repo: Repository
    @State private var confirmed = false
    @State private var name = ""
    @State private var goal = SoberGoal.none
    @State private var since = Date()
    @State private var figures = SoberFigures()

    var body: some View {
        if let notice = SoberSafety.notice(beforeStarting: kind), !confirmed {
            SoberNoticePage(notice: notice) { withAnimation { confirmed = true } }
        } else {
            SoberForm(title: "Start counting", act: "Start", enabled: kind != .custom || !name.trimmingCharacters(in: .whitespaces).isEmpty, save: save) {
                if kind == .custom {
                    Section("What do you want to leave out?") { TextField("A name only you see", text: $name) }
                } else {
                    Section { Text(verbatim: SoberText.name(kind).words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text) }
                }
                if kind.allowsLess {
                    Section {
                        Picker(SoberText.name(kind).words, selection: $goal) {
                            Text("None at all").tag(SoberGoal.none)
                            Text("Less than now").tag(SoberGoal.less)
                        }
                        .pickerStyle(.segmented)
                    } footer: { Text("This stays as it is for this counter. You can start another one later.") }
                }
                Section { DatePicker("Since", selection: $since, in: ...Date()) }
                SoberFigureFields(figures: $figures, less: goal == .less)
            }
        }
    }

    private func save() async -> SoberPageModel.Outcome {
        // A start in the future cannot be picked; a minute that passed while the sheet was open is no reason to refuse.
        await model.start(.init(kind: kind, customName: name, goal: goal, since: min(Int(since.timeIntervalSince1970), SoberPageModel.now),
                                moneyPerWeek: figures.money, currency: figures.money == nil ? nil : figures.currency, minutesPerWeek: figures.minutes,
                                usualPerWeek: goal == .less ? figures.usual : nil, limitPerWeek: goal == .less ? figures.limit : nil,
                                noticeConfirmed: confirmed), repo)
    }
}

/// What it cost before, in money and time, and the amounts of "less". Empty stays empty: then the page says nothing of it.
private struct SoberFigures {
    var money: Double?, currency = SoberFormat.here, hours: Double?, usual: Double?, limit: Double?
    var minutes: Double? { hours.map { $0 * 60 } }

    init() {}
    init(_ h: SoberHabit) {
        money = h.moneyPerWeek
        currency = h.currency ?? SoberFormat.here
        hours = h.minutesPerWeek.map { $0 / 60 }
        usual = h.usualPerWeek
        limit = h.limitPerWeek
    }
}

private struct SoberFigureFields: View {
    @Binding var figures: SoberFigures
    let less: Bool

    var body: some View {
        if less {
            Section("How much in a week") {
                field("What was usual before", $figures.usual)
                field("The most you want now", $figures.limit)
            }
        }
        Section {
            LabeledContent {
                TextField("Optional", value: $figures.money, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
            } label: { Text("Money (\(figures.currency))") }
            field("Hours", $figures.hours)
        } header: { Text("What it took in a usual week") } footer: { Text("Only if you want to see what you no longer spend on it.") }
    }

    private func field(_ title: LocalizedStringKey, _ value: Binding<Double?>) -> some View {
        LabeledContent(title) {
            TextField("Optional", value: value, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
        }
    }
}

/// An urge: how strong, what brought it on, what helped. Only the strength is needed, so it is quick in a bad moment.
private struct SoberUrgeSheet: View {
    let counterId: String
    let entry: SoberEntry?
    let model: SoberPageModel
    @EnvironmentObject private var repo: Repository
    @State private var strength = 3
    @State private var trigger: String?
    @State private var helped: String?
    @State private var note = ""
    @State private var at = Date()

    init(counterId: String, entry: SoberEntry?, model: SoberPageModel) {
        self.counterId = counterId
        self.entry = entry
        self.model = model
        guard let entry else { return }
        _strength = State(initialValue: entry.strength ?? 3)
        _trigger = State(initialValue: entry.trigger)
        _helped = State(initialValue: entry.helped)
        _note = State(initialValue: entry.note ?? "")
        _at = State(initialValue: SoberFormat.date(entry.ts))
    }

    var body: some View {
        SoberForm(title: "An urge", save: save) {
            Section("How strong is it?") {
                ForgeFlowLayout(spacing: 8) {
                    ForEach(1...5, id: \.self) { level in
                        ForgeChoiceChip(title: SoberText.strength(level).words, isOn: strength == level) { strength = level }
                    }
                }
                .padding(.vertical, 2)
            }
            Section("What brought it on?") { ForgeChoiceChips(choices: SoberChoices.triggers(with: entry?.trigger), chosen: $trigger) }
            Section {
                ForgeChoiceChips(choices: SoberChoices.helped(with: entry?.helped), chosen: $helped)
                NavigationLink { BreathingView() } label: { Label("Breathe slowly now", systemImage: "wind") }
            } header: { Text("What helped?") } footer: { Text("You can add this later: tap the entry in your log.") }
            Section {
                TextField("Note", text: $note, axis: .vertical)
                DatePicker("Time", selection: $at, in: ...Date())
            }
            if let entry {
                Section {
                    SoberRemoveButton { await model.remove(counterId, entry: entry.id, repo) }
                }
            }
        }
    }

    private func save() async -> SoberPageModel.Outcome {
        await model.urge(counterId, entry: entry?.id, at: min(Int(at.timeIntervalSince1970), SoberPageModel.now), strength: strength, trigger: trigger,
                         helped: helped, note: note, repo)
    }
}

private struct SoberRemoveButton: View {
    let remove: () async -> SoberPageModel.Outcome
    @Environment(\.dismiss) private var dismiss
    @State private var asks = false
    @State private var problem: String?

    var body: some View {
        if let problem { Text(verbatim: problem).font(ForgeFont.caption).foregroundStyle(ForgeColor.text) }
        Button("Remove this entry", role: .destructive) { asks = true }
            .confirmationDialog("Remove this entry?", isPresented: $asks, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    Task {
                        let outcome = await remove()
                        problem = outcome.text
                        if outcome == .done { dismiss() }
                    }
                }
            }
    }
}

/// It happened: when, and what brought it on if the wearer wants to say so. The core has the words for afterwards.
private struct SoberRelapseSheet: View {
    let counterId: String
    let model: SoberPageModel
    @EnvironmentObject private var repo: Repository
    @State private var at = Date()
    @State private var trigger: String?
    @State private var note = ""

    var body: some View {
        SoberForm(title: "It happened after all", save: save) {
            Section { DatePicker("When", selection: $at, in: ...Date()) } footer: {
                Text("The counter goes on from here. Your days before it stay.")
            }
            Section("What brought it on?") { ForgeChoiceChips(choices: SoberChoices.triggers(with: nil), chosen: $trigger) }
            Section { TextField("Note", text: $note, axis: .vertical) }
        }
    }

    private func save() async -> SoberPageModel.Outcome {
        await model.relapse(counterId, at: min(Int(at.timeIntervalSince1970), SoberPageModel.now), trigger: trigger, note: note, repo)
    }
}

/// "Less instead of none": how much it was.
private struct SoberUseSheet: View {
    let counterId: String
    let model: SoberPageModel
    @EnvironmentObject private var repo: Repository
    @State private var amount = 1.0
    @State private var at = Date()
    @State private var note = ""

    var body: some View {
        SoberForm(title: "I had some", save: save) {
            Section {
                Stepper(value: $amount, in: 0.5...50, step: 0.5) {
                    LabeledContent("How much") { Text(amount, format: .number.precision(.fractionLength(0...1))).monospacedDigit() }
                }
            } footer: { Text("Count it the way you count your week, for example in cups.") }
            Section {
                DatePicker("Time", selection: $at, in: ...Date())
                TextField("Note", text: $note, axis: .vertical)
            }
        }
    }

    private func save() async -> SoberPageModel.Outcome {
        await model.use(counterId, at: min(Int(at.timeIntervalSince1970), SoberPageModel.now), amount: amount, note: note, repo)
    }
}

/// Going on after a pause or an end: one question. After a "no" the notice is due again where the habit has one.
private struct SoberResumeSheet: View {
    let counterId: String
    @ObservedObject var model: SoberPageModel
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var showsNotice = false
    @State private var problem: String?

    private var kind: SoberKind? { model.counters.first { $0.id == counterId }?.status.kind }

    var body: some View {
        if showsNotice, let notice = kind.flatMap(SoberSafety.notice(beforeStarting:)) {
            SoberNoticePage(notice: notice) { go(stayed: false, confirmed: true) }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Did you stay without it in the meantime?").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("With a yes your days run on as if there had been no pause. With a no a new stretch starts now and the days before it stay.")
                        .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    if let problem { Text(verbatim: problem).font(ForgeFont.body).foregroundStyle(ForgeColor.text) }
                    ForgeCardButtons(first: String(localized: "Yes"), second: String(localized: "No"), onFirst: { go(stayed: true, confirmed: false) }, onSecond: {
                        if kind.flatMap(SoberSafety.notice(beforeStarting:)) != nil { withAnimation { showsNotice = true } } else { go(stayed: false, confirmed: false) }
                    })
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(ForgeSpacing.gutterDetail)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle("Go on counting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func go(stayed: Bool, confirmed: Bool) {
        Task {
            let outcome = await model.resume(counterId, stayedWithout: stayed, noticeConfirmed: confirmed, repo)
            problem = outcome.text
            if outcome == .done { dismiss() } else { showsNotice = false }
        }
    }
}

private struct SoberSinceSheet: View {
    let counterId: String
    let model: SoberPageModel
    @EnvironmentObject private var repo: Repository
    @State private var since: Date

    init(counterId: String, model: SoberPageModel) {
        self.counterId = counterId
        self.model = model
        _since = State(initialValue: SoberFormat.date(model.counters.first { $0.id == counterId }?.status.since ?? SoberPageModel.now))
    }

    var body: some View {
        SoberForm(title: "Change the start", save: { await model.setSince(counterId, min(Int(since.timeIntervalSince1970), SoberPageModel.now), repo) }) {
            Section { DatePicker("Since", selection: $since, in: ...Date()) }
        }
    }
}

private struct SoberEditSheet: View {
    let counterId: String
    let model: SoberPageModel
    @EnvironmentObject private var repo: Repository
    @State private var name: String
    @State private var figures: SoberFigures
    private let habit: SoberHabit?

    init(counterId: String, model: SoberPageModel) {
        self.counterId = counterId
        self.model = model
        habit = model.counters.first { $0.id == counterId }?.record.habit
        _name = State(initialValue: habit?.customName ?? "")
        _figures = State(initialValue: habit.map(SoberFigures.init) ?? SoberFigures())
    }

    var body: some View {
        SoberForm(title: "Money, time and amounts", save: save) {
            if habit?.kind == SoberKind.custom.rawValue { Section("Name") { TextField("A name only you see", text: $name) } }
            SoberFigureFields(figures: $figures, less: habit?.goal == SoberGoal.less.rawValue)
        }
    }

    private func save() async -> SoberPageModel.Outcome {
        await model.edit(counterId, name: name, money: figures.money, currency: figures.money == nil ? nil : figures.currency, minutes: figures.minutes,
                         usual: figures.usual, limit: figures.limit, repo)
    }
}

/// The answers the core knows, with the wearer's own word first where an entry holds one.
private enum SoberChoices {
    static func triggers(with own: String?) -> [(id: String, text: String)] {
        all(SoberTrigger.allCases.map(\.rawValue), own) { SoberText.trigger($0).words }
    }
    static func helped(with own: String?) -> [(id: String, text: String)] {
        all(SoberHelp.allCases.map(\.rawValue), own) { SoberText.helped($0).words }
    }
    private static func all(_ known: [String], _ own: String?, _ words: (String) -> String) -> [(id: String, text: String)] {
        ((own.map { known.contains($0) ? [] : [$0] } ?? []) + known).map { ($0, words($0)) }
    }
}
#endif
