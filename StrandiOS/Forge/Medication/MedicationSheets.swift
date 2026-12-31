#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore

enum MedicationSheet: Identifiable {
    case new, edit(Medication), takeOver

    var id: String {
        switch self {
        case .new: return "new"
        case .edit(let m): return m.id
        case .takeOver: return "takeOver"
        }
    }
}

struct MedicationSheetView: View {
    let sheet: MedicationSheet
    let model: MedicationPageModel

    var body: some View {
        NavigationStack {
            switch sheet {
            case .new: MedicationEditor(medication: nil, model: model)
            case .edit(let m): MedicationEditor(medication: m, model: model)
            case .takeOver: MedicationTakeOver(model: model)
            }
        }
    }
}

/// One medicine: its name, its times, its days. Everything else is there and not asked for.
private struct MedicationEditor: View {
    @FollowsSettings private var followed
    let medication: Medication?
    let model: MedicationPageModel
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var note: String
    @State private var times: [DoseTime]
    @State private var weekdays: Set<Int>
    @State private var start: Date
    @State private var end: Date?
    @State private var remind: Bool
    @State private var saving = false
    @State private var problem: String?
    @State private var asksDelete = false

    struct DoseTime: Identifiable {
        let id = UUID()
        var date: Date
    }

    init(medication: Medication?, model: MedicationPageModel) {
        self.medication = medication
        self.model = model
        _name = State(initialValue: medication?.name ?? "")
        _note = State(initialValue: medication?.note ?? "")
        _times = State(initialValue: (medication?.times ?? [8 * 60]).map { DoseTime(date: MedicationFormat.date($0)) })
        _weekdays = State(initialValue: Set(medication?.weekdays ?? Array(1...7)))
        _start = State(initialValue: medication.map { MedicationFormat.date(day: $0.startDay) } ?? Date())
        _end = State(initialValue: medication?.endDay.map { MedicationFormat.date(day: $0) })
        _remind = State(initialValue: medication?.remind ?? true)
    }

    var body: some View {
        Form {
            if let problem { Section { Text(verbatim: problem).font(ForgeFont.body).foregroundStyle(ForgeColor.text) } }
            Section { TextField("Name", text: $name) }
            Section("Times") {
                ForEach($times) { $time in
                    HStack {
                        DatePicker("Time", selection: $time.date, displayedComponents: .hourAndMinute)
                        if times.count > 1 {
                            Button { let gone = time.id; withAnimation { times.removeAll { $0.id == gone } } } label: {
                                Image(systemName: "minus.circle").foregroundStyle(ForgeColor.secondary).frame(minWidth: 44, minHeight: 44)
                            }
                            .buttonStyle(.plain).accessibilityLabel(Text("Remove this time"))
                        }
                    }
                }
                Button("Add a time") { withAnimation { times.append(DoseTime(date: MedicationFormat.date(20 * 60))) } }
            }
            Section("Days") {
                ForgeFlowLayout(spacing: 6) {
                    ForEach(MedicationFormat.week, id: \.self) { day in
                        ForgeChoiceChip(title: MedicationFormat.short(day), isOn: weekdays.contains(day)) {
                            if weekdays.remove(day) == nil { weekdays.insert(day) }
                        }
                        .accessibilityLabel(Text(verbatim: MedicationFormat.long(day)))
                    }
                }
                .padding(.vertical, 2)
            }
            Section { Toggle("Remind me", isOn: $remind) } footer: { Text("The reminder never says which medicine it is about.") }
            Section {
                DatePicker("From", selection: $start, displayedComponents: .date)
                Toggle("It ends on a day", isOn: Binding(get: { end != nil }, set: { end = $0 ? max(start, Date()) : nil }))
                if let last = end { DatePicker("Last day", selection: Binding(get: { last }, set: { end = $0 }), displayedComponents: .date) }
                TextField("Note", text: $note, axis: .vertical)
            }
            if medication != nil {
                Section { Button("Delete this medicine", role: .destructive) { asksDelete = true } }
            }
        }
        .forgeListBackground()
        .navigationTitle(medication == nil ? "Add a medicine" : "Change")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                if saving { ProgressView() } else {
                    Button("Save") { run { await model.save(entry, id: medication?.id, repo) } }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .alert("Delete this medicine?", isPresented: $asksDelete) {
            Button("Delete", role: .destructive) { if let medication { run { await model.delete(medication.id, repo) } } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Its times and ticks are gone for good. What it wrote in your journal stays there.") }
    }

    private var entry: MedicationPlan.Entry {
        .init(name: name, note: note, times: times.map { MedicationFormat.minute($0.date) }, weekdays: Array(weekdays),
              startDay: Repository.localDayKey(start), endDay: end.map { Repository.localDayKey($0) }, remind: remind)
    }

    private func run(_ work: @escaping () async -> MedicationPageModel.Outcome) {
        saving = true
        Task {
            let outcome = await work()
            saving = false
            problem = outcome.text
            if outcome == .done { dismiss() }
        }
    }
}

/// The journal's medicines, each with a time, and the ones that are wanted chosen.
private struct MedicationTakeOver: View {
    @ObservedObject var model: MedicationPageModel
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var left: Set<String> = []
    @State private var times: [String: Date] = [:]
    @State private var saving = false
    @State private var problem: String?

    var body: some View {
        Form {
            Section { Text(verbatim: MedicationJournalText.text.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
            if let problem { Section { Text(verbatim: problem).font(ForgeFont.body).foregroundStyle(ForgeColor.text) } }
            ForEach(model.found) { found in
                Section {
                    Toggle(isOn: Binding(get: { !left.contains(found.id) }, set: { if $0 { left.remove(found.id) } else { left.insert(found.id) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: [found.name, found.amountText].compactMap { $0 }.joined(separator: ", ")).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            Text(verbatim: MedicationJournalText.days(found.days).words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                    }
                    if !left.contains(found.id) {
                        DatePicker("Time", selection: Binding(get: { time(found) }, set: { times[found.id] = $0 }), displayedComponents: .hourAndMinute)
                    }
                } footer: { if found.minute == nil, !left.contains(found.id) { Text(verbatim: MedicationJournalText.noTime.words) } }
            }
        }
        .forgeListBackground()
        .navigationTitle(MedicationJournalText.title.words)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                if saving { ProgressView() } else { Button("Add", action: save).disabled(model.found.allSatisfy { left.contains($0.id) }) }
            }
        }
    }

    private func time(_ found: MedicationJournal.Found) -> Date { times[found.id] ?? MedicationFormat.date(found.minute ?? 8 * 60) }

    private func save() {
        saving = true
        Task {
            let chosen = model.found.filter { !left.contains($0.id) }.map { (found: $0, minute: MedicationFormat.minute(time($0))) }
            let outcome = await model.takeOver(chosen, repo)
            saving = false
            problem = outcome.text
            if outcome == .done { dismiss() }
        }
    }
}
#endif
