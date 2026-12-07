import SwiftUI
import StrandDesign
import StrandCore
import WhoopStore

/// The journal for one day (journal plan 2026-12-07, section 2): the day check first, then the entries by
/// category with exactly the control each needs, "Mostly the same" at the bottom, and the two taps a normal day
/// needs: confirm what is prefilled, the rest is no. Shared by the iPhone and the Mac; every rule is the core's.
///
/// Analysis migration required: no.
struct JournalDayCard: View {
    @EnvironmentObject private var repo: Repository
    @ObservedObject var model: JournalBookModel
    /// 0 is today, 1 yesterday, up to `JournalBookModel.daysBack`.
    @Binding var dayOffset: Int
    /// Hide the day pills (the morning sheet always shows yesterday).
    var fixedDay = false
    /// The host's live "today", so a page left open over midnight re-reads.
    var dayAnchor: String = JournalBookModel.today

    @State private var editing: JournalBook.Row?
    @State private var showCatalog = false
    @State private var showTidyUp = false
    @State private var editingStack: JournalStack?
    @State private var showMostlySame = false

    private struct LoadKey: Equatable { let offset: Int; let anchor: String; let seq: Int }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !fixedDay { dayPills }
            if let page = model.page {
                hintLines
                dayCheck(page)
                stackRow
                ForEach(page.groups, id: \.category) { group in groupCard(group, page: page) }
                if !page.mostlySame.isEmpty { mostlySame(page) }
                actions(page)
                footer
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .task(id: LoadKey(offset: dayOffset, anchor: dayAnchor, seq: repo.refreshSeq)) {
            await model.load(repo: repo, day: JournalBookModel.day(offset: dayOffset))
        }
        .sheet(item: $editing) { row in
            JournalEntryEditor(model: model, row: row)
                .environmentObject(repo)
        }
        .sheet(isPresented: $showCatalog) { JournalCatalogSheet(model: model).environmentObject(repo) }
        .sheet(isPresented: $showTidyUp) { JournalTidyUpSheet(model: model).environmentObject(repo) }
        .sheet(item: $editingStack) { stack in JournalStackEditor(model: model, stack: stack) }
    }

    // MARK: - Day

    private var dayPills: some View {
        SegmentedPillControl(Array(0...JournalBookModel.daysBack), selection: $dayOffset, adaptsToAvailableWidth: true) {
            Self.dayLabel($0)
        }
        .accessibilityLabel(Text("Journal day"))
    }

    static func dayLabel(_ offset: Int) -> String {
        switch offset {
        case 0: return String(localized: "Today")
        case 1: return String(localized: "Yesterday")
        default:
            let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            return date.formatted(.dateTime.weekday(.abbreviated))
        }
    }

    // MARK: - Hints

    @ViewBuilder private var hintLines: some View {
        let lines = model.hints.compactMap(hintText)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(lines, id: \.self) { line in
                    Label { Text(verbatim: line) } icon: { Image(systemName: "lightbulb") }
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func hintText(_ hint: JournalInsights.Hint) -> String? {
        let name: (String) -> String = { model.entries[$0]?.name ?? JournalAnswers.label(forStored: $0, languageTag: JournalLanguage.tag) }
        switch hint {
        case .welcomeBack: return String(localized: "Good to have you back.")
        case .manyQuestions(let n):
            return String(localized: "\(n) questions a day is a lot. Turn off what you do not need to know about.")
        case .weekdayPattern(let id):
            return String(localized: "\(name(id)) falls mostly on the same weekdays, so the weekday may be what shows.")
        case .mostlyCarried(let id):
            return String(localized: "\(name(id)) is mostly confirmed from the day before. Check it still holds.")
        case .unchanged(let id):
            return String(localized: "\(name(id)) has not changed for 30 days, so no difference can show yet.")
        }
    }

    // MARK: - Day check

    private func dayCheck(_ page: JournalBook.DayPage) -> some View {
        NoopCard(padding: 16) {
            VStack(alignment: .leading, spacing: 16) {
                Text("How was your day?").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                ForEach(page.dayCheck) { row in scaleRow(row) }
            }
        }
    }

    private func scaleRow(_ row: JournalBook.Row) -> some View {
        let entry = model.entries[row.id]
        let steps = entry?.steps ?? []
        let chosen = steps.first { $0.value == row.scale }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: entry?.name ?? row.id).font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
                Spacer()
                if let chosen {
                    Text(verbatim: chosen.word).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                }
            }
            HStack(spacing: 8) {
                ForEach(steps, id: \.value) { step in
                    let on = row.scale == step.value
                    Button {
                        Task {
                            if on { await model.clear(row.id) } else { await model.answer(row.id, yes: true, scale: step.value) }
                        }
                    } label: {
                        Text(verbatim: step.emoji)
                            .font(.system(size: 26))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: 12)
                                .fill(on ? StrandPalette.accent.opacity(0.18) : StrandPalette.surfaceInset))
                            .opacity(row.scale == nil || on ? 1 : 0.45)
                    }
                    .buttonStyle(.plain)
                    .disabled(!(model.page?.canEdit ?? false))
                    .accessibilityLabel(Text(verbatim: "\(entry?.name ?? row.id): \(step.word)"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    // MARK: - Stacks

    @ViewBuilder private var stackRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.stacks) { stack in
                    Button { Task { await model.apply(stack) } } label: {
                        Label { Text(verbatim: stack.name) } icon: { Image(systemName: "square.stack.3d.up.fill") }
                            .font(StrandFont.subhead.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Capsule().fill(StrandPalette.accent.opacity(0.14)))
                            .foregroundStyle(StrandPalette.accent)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Edit") { editingStack = stack }
                        Button("Delete", role: .destructive) { Task { await model.deleteStack(stack.id) } }
                    }
                    .accessibilityHint(Text("Logs every entry of this set now"))
                }
                Button {
                    editingStack = JournalStack(name: "", items: [], sortIndex: model.stacks.count,
                                                updatedTs: Int(Date().timeIntervalSince1970))
                } label: {
                    Label("New set", systemImage: "plus")
                        .font(StrandFont.subhead)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Capsule().fill(StrandPalette.surfaceInset))
                        .foregroundStyle(StrandPalette.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Groups

    private func groupCard(_ group: JournalBook.Group, page: JournalBook.DayPage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: group.name).strandOverline()
            rowsCard(group.rows, page: page)
        }
    }

    private func rowsCard(_ rows: [JournalBook.Row], page: JournalBook.DayPage) -> some View {
            NoopCard(padding: 12) {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { Divider().overlay(StrandPalette.hairline) }
                        JournalRowView(row: row, entry: model.entries[row.id], canEdit: page.canEdit,
                                       answer: { yes in Task { await model.answer(row.id, yes: yes, amount: yes ? row.amount : nil,
                                                                                    unit: yes ? row.unit : nil,
                                                                                    minute: yes ? row.minuteOfDay : nil,
                                                                                    duration: yes ? row.durationMinutes : nil,
                                                                                    origin: row.state == "suggested" ? .edited : .new) } },
                                       confirm: { Task { await model.answer(row.id, yes: row.answer ?? true, amount: row.amount,
                                                                             unit: row.unit, minute: row.minuteOfDay,
                                                                             duration: row.durationMinutes,
                                                                             origin: row.basis == "yesterday" ? .yesterday : .data) } },
                                       clear: { Task { await model.clear(row.id) } },
                                       open: { editing = row })
                    }
                }
            }
    }

    private func mostlySame(_ page: JournalBook.DayPage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showMostlySame.toggle() }
            } label: {
                HStack {
                    Text("Mostly the same").strandOverline()
                    Spacer()
                    Text(verbatim: "\(page.mostlySame.count)").font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                    Image(systemName: showMostlySame ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(StrandPalette.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showMostlySame {
                rowsCard(page.mostlySame, page: page)
            }
        }
    }

    // MARK: - Actions

    private func actions(_ page: JournalBook.DayPage) -> some View {
        let rows = page.groups.flatMap(\.rows) + page.mostlySame
        let suggested = rows.contains { $0.state == "suggested" }
        let open = rows.contains { $0.state == "open" }
        return VStack(alignment: .leading, spacing: 12) {
            if page.canEdit && (suggested || open) {
                HStack(spacing: 12) {
                    if suggested {
                        Button { Task { await model.confirmAll() } } label: {
                            Label("Confirm all", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    if open {
                        Button { Task { await model.restNo() } } label: {
                            Text("Rest: no").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .controlSize(.large)
                .disabled(model.busy)
            }
            if !page.canEdit {
                Text("Days further back stay as they are.")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
            }
            Text("\(page.answered) of \(page.asked) answered")
                .font(StrandFont.footnote.monospacedDigit()).foregroundStyle(StrandPalette.textTertiary)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Button { showCatalog = true } label: { Label("What to ask", systemImage: "list.bullet") }
            if !model.unsorted.isEmpty {
                Button { showTidyUp = true } label: { Label("Tidy up (\(model.unsorted.count))", systemImage: "wand.and.stars") }
            }
        }
        .buttonStyle(.bordered)
        .font(StrandFont.subhead)
    }
}

// MARK: - Row

/// One entry on the day page: its name, how a prefill was made, and the control it needs.
struct JournalRowView: View {
    let row: JournalBook.Row
    let entry: JournalBook.Entry?
    let canEdit: Bool
    let answer: (Bool) -> Void
    let confirm: () -> Void
    let clear: () -> Void
    let open: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    Image(systemName: entry?.symbol ?? "circle")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(StrandPalette.accent)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(StrandPalette.accent.opacity(0.12)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: entry?.name ?? row.id)
                            .font(StrandFont.subhead.weight(.medium))
                            .foregroundStyle(StrandPalette.textPrimary)
                        if let detail = detail {
                            Text(verbatim: detail).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                        }
                        if row.askStillTrue {
                            Text("Still true?").font(StrandFont.footnote.weight(.semibold)).foregroundStyle(StrandPalette.accent)
                        }
                    }
                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            controls
        }
        .padding(.vertical, 10)
        .opacity(row.state == "suggested" ? 0.75 : 1)
    }

    @ViewBuilder private var controls: some View {
        if row.state == "suggested" && canEdit {
            Button(action: confirm) {
                Image(systemName: "checkmark.circle").font(.system(size: 24))
            }
            .buttonStyle(.plain)
            .foregroundStyle(StrandPalette.accent)
            .accessibilityLabel(Text("Confirm"))
        }
        HStack(spacing: 6) {
            chip(String(localized: "Yes"), on: row.state == "answered" && row.answer == true) {
                row.state == "answered" && row.answer == true ? clear() : answer(true)
            }
            chip(String(localized: "No"), on: row.state == "answered" && row.answer == false) {
                row.state == "answered" && row.answer == false ? clear() : answer(false)
            }
        }
        .disabled(!canEdit)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(StrandFont.footnote.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(on ? StrandPalette.accent : StrandPalette.surfaceInset))
                .foregroundStyle(on ? Color.white : StrandPalette.textSecondary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Amount, time and where a prefill came from, in one short line.
    private var detail: String? {
        var parts: [String] = []
        if let amount = row.amount, row.answer != false {
            parts.append(JournalFormat.amount(amount, unit: entry?.unitName ?? row.unit))
        }
        if row.count > 1 { parts.append(String(localized: "\(row.count) times")) }
        if let minute = row.minuteOfDay, row.answer != false { parts.append(JournalFormat.time(minute)) }
        if let minutes = row.durationMinutes, row.answer != false { parts.append(JournalFormat.minutes(minutes)) }
        if row.state == "suggested" {
            switch row.basis {
            case "yesterday": parts.append(String(localized: "like yesterday"))
            case "measured": parts.append(String(localized: "from your data"))
            case "derived": parts.append(String(localized: "from the times"))
            default: break
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// The journal's figures in the reader's words.
enum JournalFormat {
    static func amount(_ value: Double, unit: String?) -> String {
        let number = value == value.rounded() ? String(Int(value)) : value.formatted(.number.precision(.fractionLength(0...1)))
        guard let unit, !unit.isEmpty else { return number }
        return "\(number) \(unit)"
    }

    static func time(_ minuteOfDay: Int) -> String {
        let m = ((minuteOfDay % 1440) + 1440) % 1440
        let date = Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func minutes(_ value: Double) -> String {
        String(localized: "\(Int(value.rounded())) min")
    }
}
