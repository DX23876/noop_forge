import SwiftUI
import StrandCore
import StrandDesign

/// A marked moment opened: when it was, the pulse then, a short note and Delete. The delete goes to the undo bar of the
/// screen the sheet returns to.
struct MarkedMomentSheet: View {
    let moment: MarkedMoments.Line
    let undo: ForgeUndoQueue

    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var note: String
    @State private var notSaved = false

    init(moment: MarkedMoments.Line, undo: ForgeUndoQueue) {
        self.moment = moment
        self.undo = undo
        _note = State(initialValue: moment.note ?? "")
    }

    private var date: Date { Date(timeIntervalSince1970: TimeInterval(moment.ts)) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Time") {
                        Text(date.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute()
                            .locale(AppLanguage.activeLocale)))
                    }
                    if let pulse = moment.pulse {
                        LabeledContent("Heart rate") { Text(verbatim: "\(pulse) bpm") }
                    }
                }
                Section {
                    TextField("What was it?", text: $note, axis: .vertical).lineLimit(1...4)
                } header: {
                    Text("Note")
                } footer: {
                    if notSaved { Text("Not saved. Try again.").foregroundStyle(StrandPalette.statusCritical) }
                }
                Section {
                    Button("Delete", role: .destructive) {
                        MarkedMomentsModel.shared.delete(moment.ts, undo: undo, repo: repo)
                        dismiss()
                    }
                }
            }
            .forgeListBackground()
            .navigationTitle("Marked moment")
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            notSaved = !(await MarkedMomentsModel.shared.setNote(note, of: moment.ts, repo: repo))
                            if !notSaved { dismiss() }
                        }
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 320)
        #endif
    }
}

/// Marked moments as rows: the time, the note and the pulse then. A tap opens one for its note or to delete it.
struct MarkedMomentRows: View {
    let moments: [MarkedMoments.Line]
    let undo: ForgeUndoQueue
    /// The day is said where the rows are not already under one.
    var namesDay = false
    @State private var opened: MarkedMoments.Line?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(moments) { moment in
                Button { opened = moment } label: { row(moment) }
                    .buttonStyle(.plain)
            }
        }
        .sheet(item: $opened) { MarkedMomentSheet(moment: $0, undo: undo).presentationDetents([.medium, .large]) }
    }

    private func row(_ moment: MarkedMoments.Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(time(moment))
                .font(StrandFont.captionNumber).foregroundStyle(StrandPalette.textSecondary)
            Text(moment.note ?? String(localized: "Add a note"))
                .font(StrandFont.subhead)
                .foregroundStyle(moment.note == nil ? StrandPalette.textTertiary : StrandPalette.textPrimary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let pulse = moment.pulse {
                Text(verbatim: "\(pulse) bpm").font(StrandFont.captionNumber).foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .frame(minHeight: NoopButtonMetrics.minHitTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func time(_ moment: MarkedMoments.Line) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(moment.ts))
        let style = Date.FormatStyle.dateTime.hour().minute().locale(AppLanguage.activeLocale)
        return date.formatted(namesDay ? style.weekday(.abbreviated).day().month(.abbreviated) : style)
    }
}

/// The full day's list of its marked moments; absent on a day without one.
struct MarkedMomentsCard: View {
    let moments: [MarkedMoments.Line]
    let undo: ForgeUndoQueue

    var body: some View {
        if !moments.isEmpty {
            NoopCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Marked moments").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                    MarkedMomentRows(moments: moments, undo: undo)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

/// The latest moments under the double tap's setting, on any day.
struct RecentMarkedMoments: View {
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var model = MarkedMomentsModel.shared
    @StateObject private var undo = ForgeUndoQueue()
    @State private var moments: [MarkedMoments.Line] = []
    @State private var askingToClear = false

    private var shown: [MarkedMoments.Line] { moments.filter { !model.hidden.contains($0.ts) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !shown.isEmpty {
                HStack {
                    Text("Recent moments").strandOverline()
                    Spacer()
                    Button("Clear") { askingToClear = true }
                        .buttonStyle(.plain).font(StrandFont.caption).foregroundStyle(StrandPalette.accent)
                }
                MarkedMomentRows(moments: Array(shown.prefix(5)), undo: undo, namesDay: true)
            }
            ForgeUndoBar(queue: undo)
        }
        .task(id: "\(model.revision)|\(repo.loaded)") {
            moments = await model.lines(from: Date(timeIntervalSince1970: 0), to: Date(), limit: 10, repo: repo)
        }
        .onDisappear { undo.commitNow() }
        .alert("Delete all marked moments?", isPresented: $askingToClear) {
            Button("Delete all", role: .destructive) { Task { await model.deleteAll(repo: repo) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Their notes go with them. They also leave the timeline and the full day.")
        }
    }
}
