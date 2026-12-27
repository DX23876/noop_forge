import SwiftUI
import StrandDesign
import StrandCore

/// What was read from a lab report, before any of it is stored: the one review for a photo, a scan and a PDF, on the iPhone's page
/// (`ForgeLabReportPage`) and in the Mac's sheet. The rows, the reasons and every word come from the core (`LabReportSheet`).
///
/// Analysis migration required: no. Presentation only.
struct LabReportReviewView: View {
    @ObservedObject var model: LabReportModel
    let sheet: LabReportSheet.Sheet
    /// Opens the page that takes a value by hand.
    let onTypeIn: () -> Void
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
            ForEach(sheet.notes, id: \.self) { note in
                NoopCard {
                    Label { Text(verbatim: note).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle").foregroundStyle(StrandPalette.statusWarningForeground) }
                        .font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let problem = sheet.problem {
                NoopCard {
                    VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                        Text(verbatim: problem).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary).fixedSize(horizontal: false, vertical: true)
                        typeIn
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !sheet.values.isEmpty { dayCard }
            if !sheet.clear.isEmpty { group(sheet.words.clear, nil, sheet.clear) }
            if !sheet.check.isEmpty { group(sheet.words.check, sheet.words.checkHint, sheet.check) }
            if !sheet.left.isEmpty { leftOut }
            if !sheet.values.isEmpty { saveBlock }
        }
    }

    // MARK: The day

    private var dayCard: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                DatePicker(selection: Binding(get: { sheet.day.flatMap(Self.date) ?? Date() }, set: { choose(Repository.localDayKey($0)) }),
                           in: ...Date(), displayedComponents: .date) {
                    Text(verbatim: sheet.words.day).font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                }
                if sheet.day == nil {
                    Text(verbatim: sheet.words.needsDay).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
                    if !sheet.days.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: NoopMetrics.space2) { dayButtons }
                            VStack(alignment: .leading, spacing: NoopMetrics.space2) { dayButtons }
                        }
                    }
                    // The calendar shows today, which counts only once somebody says so.
                    Button { choose(Repository.localDayKey(Date())) } label: {
                        Text(verbatim: LabReportSheet.dayText(Repository.localDayKey(Date()))).font(StrandFont.footnote.weight(.semibold)).frame(minHeight: 44)
                    }
                    .buttonStyle(.plain).foregroundStyle(StrandPalette.accent)
                }
            }
        }
    }

    private var dayButtons: some View {
        ForEach(sheet.days) { day in
            Button { choose(day.day) } label: { Text(verbatim: day.title) }.buttonStyle(.noopSecondary)
        }
    }

    private func choose(_ day: String) { Task { await model.choose(day: day, repo: repo) } }
    private static func date(_ day: String) -> Date? { StoreReader.localDay(fromKey: day) }

    // MARK: The values

    private func group(_ title: String, _ hint: String?, _ values: [LabReportSheet.Value]) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            heading(title)
            if let hint { Text(verbatim: hint).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true) }
            NoopCard {
                VStack(spacing: NoopMetrics.space3) {
                    ForEach(Array(values.enumerated()), id: \.element.id) { index, value in
                        if index > 0 { Divider().overlay(StrandPalette.hairline) }
                        LabReportValueRow(value: value, words: sheet.words, isOn: model.ticked.contains(value.id),
                                          toggle: { if model.ticked.remove(value.id) == nil { model.ticked.insert(value.id) } },
                                          correct: { model.correct(value, typed: $0) })
                    }
                }
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(verbatim: title).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary).accessibilityAddTraits(.isHeader)
    }

    private var leftOut: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            heading(sheet.words.left)
            NoopCard {
                VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                    ForEach(Array(sheet.left.enumerated()), id: \.offset) { _, line in
                        VStack(alignment: .leading, spacing: 2) {
                            if let title = line.title { Text(verbatim: title).font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary) }
                            Text(verbatim: line.line).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                            Text(verbatim: line.reason).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                    }
                    if sheet.problem == nil { typeIn }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var typeIn: some View {
        Button(action: onTypeIn) { Text(verbatim: sheet.words.typeIn) }.buttonStyle(.noopSecondary)
    }

    private var saveBlock: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            if let message = model.message {
                Text(verbatim: message).font(StrandFont.footnote).foregroundStyle(StrandPalette.textPrimary).fixedSize(horizontal: false, vertical: true)
            }
            Button { Task { await model.save(repo: repo) } } label: { Text(verbatim: sheet.words.save).frame(maxWidth: .infinity) }
                .buttonStyle(.noopPrimary)
                .disabled(model.ticked.isEmpty || model.saving)
            Text(verbatim: sheet.words.noDiagnosis).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One value: the tick, what it is, the printed line, the range it will be compared with and what to check.
private struct LabReportValueRow: View {
    let value: LabReportSheet.Value
    let words: LabReportSheet.Words
    let isOn: Bool
    let toggle: () -> Void
    let correct: (String) -> Bool
    @State private var editing = false
    @State private var typed = ""
    @State private var refused = false

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            Button(action: toggle) {
                HStack(alignment: .top, spacing: NoopMetrics.space3) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(StrandFont.headline)
                        .foregroundStyle(isOn ? StrandPalette.accent : StrandPalette.textSecondary).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline) { name; Spacer(minLength: NoopMetrics.space2); number }
                            VStack(alignment: .leading, spacing: 2) { name; number }
                        }
                        detail(value.line)
                        if let day = value.dayText { detail(day) }
                        if let range = value.range { detail(range) }
                        if let note = value.note { detail(note, StrandPalette.textPrimary) }
                        ForEach(value.doubts, id: \.self) { detail($0, StrandPalette.textPrimary) }
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            if editing { editor } else {
                Button { typed = ""; refused = false; editing = true } label: {
                    Text(verbatim: words.change).font(StrandFont.footnote.weight(.semibold)).foregroundStyle(StrandPalette.accent).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var name: some View {
        Text(verbatim: value.title).font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary).multilineTextAlignment(.leading)
    }
    private var number: some View {
        Text(verbatim: value.text).font(StrandFont.number(17).monospacedDigit()).foregroundStyle(StrandPalette.textPrimary)
    }
    private func detail(_ text: String, _ colour: Color = StrandPalette.textSecondary) -> some View {
        Text(verbatim: text).font(StrandFont.footnote).foregroundStyle(colour).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            HStack(spacing: NoopMetrics.space2) {
                TextField(value.text, text: $typed)
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    .textFieldStyle(.plain).font(StrandFont.number(17))
                    .accessibilityLabel(Text(verbatim: "\(value.title), \(words.change)"))
                Text(verbatim: value.finding.unit).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                Button {
                    refused = !correct(typed)
                    if !refused { editing = false }
                } label: { Text(verbatim: words.done).font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.accent).frame(minWidth: 44, minHeight: 44) }
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, NoopMetrics.space3)
            .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: NoopMetrics.space3, style: .continuous))
            if refused { detail(words.noNumber, StrandPalette.statusWarningForeground) }
        }
    }
}
