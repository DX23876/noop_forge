#if os(iOS)
import StrandAnalytics
import StrandCore
import StrandDesign
import SwiftUI

/// Something logged at the hour that was tapped: one tap for water, coffee or a marked moment, one line for the rest.
struct ForgeDayLogSheet: View {
    @State var at: Date
    let earliest: Date

    @FollowsSettings(UnitPrefs.systemKey) private var followed
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    DatePicker(selection: $at, in: earliest...max(earliest, Date()), displayedComponents: [.date, .hourAndMinute]) {
                        Text("Time").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary)
                    }
                    .tint(ForgeColor.accent)
                    ForgeQuickLineField(coachOn: false, onPick: { _ in }, at: at, shortcuts: [
                        .init(title: "\(String(localized: "Water")) · \(WaterText.drink(Double(HydrationStore.localCupML)))", symbol: "drop.fill",
                              line: QuickLineSheet.typed(water: HydrationStore.localCupML)),
                        .init(title: String(localized: "Coffee"), symbol: "cup.and.saucer.fill", line: QuickLineSheet.typedCoffee)])
                    ForgeChip(title: String(localized: "Mark this moment"), systemImage: "bookmark.fill") {
                        MarkedMomentsModel.shared.mark(at: at, repo: repo)
                        dismiss()
                    }
                }
                .padding(.horizontal, ForgeSpacing.gutter)
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(Text("Add entry"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// An entry opened: when it was, what the pulse did around it, and what can be changed. The pulse is what was measured,
/// never a claim about why.
struct ForgeDayEntrySheet: View {
    let entry: DayPage.Entry
    let read: ForgeDayTrailModel.Read
    @ObservedObject var model: ForgeDayTrailModel
    let undo: ForgeUndoQueue
    let onChanged: () -> Void
    /// Opens the entry's own page.
    let onOpen: (() -> Void)?

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.dismiss) private var dismiss
    @State private var at: Date
    @State private var note: String
    @State private var failed = false
    @State private var saving = false

    init(entry: DayPage.Entry, read: ForgeDayTrailModel.Read, model: ForgeDayTrailModel, undo: ForgeUndoQueue, onChanged: @escaping () -> Void,
         onOpen: (() -> Void)?) {
        self.entry = entry
        self.read = read
        self.model = model
        self.undo = undo
        self.onChanged = onChanged
        self.onOpen = onOpen
        _at = State(initialValue: Date(timeIntervalSince1970: TimeInterval(entry.start)))
        _note = State(initialValue: entry.detail ?? "")
    }

    /// What the entry's figure is; the title above already names the entry.
    private var valueName: String {
        switch entry.kind {
        case .workout: ForgeDayRing.name(.effort)
        case .meal: String(localized: "Energy")
        case .drinks, .caffeine: String(localized: "Amount")
        case .night, .nap: String(localized: "Duration")
        default: entry.title
        }
    }

    private var moves: Bool { ForgeDayTrailModel.canMove(entry, in: read) }

    var body: some View {
        let around = DayTrail.around(start: entry.start, end: entry.end, samples: read.samples, now: read.now)
        NavigationStack {
            Form {
                Section {
                    if moves {
                        DatePicker(selection: $at, in: ...Date()) { Text("Time") }.tint(ForgeColor.accent)
                    } else {
                        LabeledContent("Time") { Text(verbatim: times) }
                    }
                    if let value = entry.value { LabeledContent { Text(verbatim: value) } label: { Text(verbatim: valueName) } }
                    if entry.kind != .moment, let detail = entry.detail, !detail.isEmpty { Text(verbatim: detail).foregroundStyle(ForgeColor.secondary) }
                }
                if !entry.ahead, !around.isEmpty {
                    Section {
                        HStack(alignment: .top) {
                            pulse("Before", around.before)
                            if entry.end != nil { pulse("During", around.during) }
                            pulse("After", around.after)
                        }
                    } header: { Text("Heart rate") } footer: {
                        Text("The average half an hour before and after.")
                    }
                }
                if entry.kind == .moment {
                    Section { TextField("What was it?", text: $note, axis: .vertical).lineLimit(1...4) } header: { Text("Note") }
                }
                if failed { Text("Not saved. Try again.").foregroundStyle(StrandPalette.statusCritical) }
                if let onOpen {
                    Section { Button("Open") { dismiss(); onOpen() } }
                }
                if ForgeDayTrailModel.canDelete(entry, in: read) {
                    Section {
                        Button("Delete", role: .destructive) {
                            model.delete(entry, undo: undo, repo: repo, profile: profile)
                            dismiss()
                        }
                    }
                }
            }
            .forgeListBackground()
            .navigationTitle(Text(verbatim: entry.title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if moves || entry.kind == .moment {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(saving) }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var times: String {
        func clock(_ ts: Int) -> String {
            Date(timeIntervalSince1970: TimeInterval(ts)).formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))
        }
        return entry.end.map { String(localized: "\(clock(entry.start)) to \(clock($0))") } ?? clock(entry.start)
    }

    private func pulse(_ label: LocalizedStringKey, _ bpm: Int?) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: bpm.map(String.init) ?? "–").font(ForgeFont.figure(24)).foregroundStyle(ForgeColor.text)
            Text(label).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityValue(bpm.map { Text("\($0) bpm") } ?? Text("No data"))
    }

    private func save() {
        saving = true
        Task {
            let done = entry.kind == .moment ? await MarkedMomentsModel.shared.setNote(note, of: entry.start, repo: repo)
                : await model.move(entry, to: at, repo: repo, profile: profile)
            saving = false
            failed = !done
            if done { onChanged(); dismiss() }
        }
    }
}
#endif
