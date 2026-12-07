import SwiftUI
import StrandDesign
import StrandCore
import WhoopStore

/// The journal for one day (journal plan 2026-12-07, section 2): a large calm header with the day and a ring of
/// what is answered, the day check as five large faces per feeling, then every entry as a tile to tap, grouped by
/// category, "Mostly the same" folded at the bottom, and one large button for the two taps a normal day needs.
/// Shared by the iPhone and the Mac; every rule is the core's.
///
/// Analysis migration required: no.
struct JournalDayCard: View {
    @EnvironmentObject private var repo: Repository
    @ObservedObject var model: JournalBookModel
    /// 0 is today, 1 yesterday, up to `JournalBookModel.daysBack`.
    @Binding var dayOffset: Int
    /// Hide the day choice (the morning sheet always shows yesterday).
    var fixedDay = false
    /// The host's live "today", so a page left open over midnight re-reads.
    var dayAnchor: String = JournalBookModel.today
    /// A title in place of the day's name, for a host that asks a question ("How was yesterday?").
    var title: String?
    /// One short line under the title, in place of the date.
    var subtitle: String?

    @State private var editing: JournalBook.Row?
    @State private var showCatalog = false
    @State private var showTidyUp = false
    @State private var editingStack: JournalStack?
    @State private var showMostlySame = false
    @Environment(\.journalStyle) private var style

    private struct LoadKey: Equatable { let offset: Int; let anchor: String; let seq: Int }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let page = model.page {
                JournalCard(wash: StrandPalette.metricAmber) {
                    header(page)
                    if !fixedDay { dayChoice }
                }
                hintCard
                JournalCard { dayCheck(page) }
                if !model.stacks.isEmpty { JournalCard { stackRow } }
                ForEach(page.groups, id: \.category) { group in
                    JournalCard { groupSection(group, page: page) }
                }
                if !page.mostlySame.isEmpty { JournalCard { mostlySame(page) } }
                actions(page)
                footer
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 200)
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

    // MARK: - Header

    private func header(_ page: JournalBook.DayPage) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: title ?? Self.dayTitle(dayOffset))
                    .font(.system(.largeTitle, design: .rounded).weight(.light))
                    .foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: subtitle ?? Self.dateLine(page.day))
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            JournalProgressRing(answered: page.answered, asked: page.asked)
        }
    }

    static func dayTitle(_ offset: Int) -> String {
        switch offset {
        case 0: return String(localized: "Today")
        case 1: return String(localized: "Yesterday")
        default:
            let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            return date.formatted(.dateTime.weekday(.wide))
        }
    }

    static func dateLine(_ day: String) -> String {
        guard let date = StoreReader.localDay(fromKey: day) else { return day }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide))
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

    /// The days that can still be filled in, newest first, as quiet pills.
    private var dayChoice: some View {
        HStack(spacing: 8) {
            ForEach(Array(0...JournalBookModel.daysBack), id: \.self) { offset in
                let on = offset == dayOffset
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { dayOffset = offset }
                } label: {
                    Text(verbatim: Self.dayLabel(offset))
                        .font(StrandFont.subhead.weight(on ? .semibold : .regular))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 36)
                        .background(Capsule().fill(on ? StrandPalette.textPrimary : style.fill))
                        .foregroundStyle(on ? StrandPalette.surfaceBase : StrandPalette.textSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Journal day"))
    }

    // MARK: - Hints

    @ViewBuilder private var hintCard: some View {
        let lines = model.hints.compactMap(hintText)
        if !lines.isEmpty {
            JournalCard(wash: StrandPalette.metricAmber) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lightbulb.fill")
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(StrandPalette.metricAmber)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(lines, id: \.self) { line in
                        Text(verbatim: line)
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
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
        case .unchangedSeveral(let n):
            return String(localized: "\(n) entries have not changed for 30 days, so no difference can show for them yet.")
        }
    }

    // MARK: - Day check

    private func dayCheck(_ page: JournalBook.DayPage) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(page.dayCheck) { row in scaleRow(row, canEdit: page.canEdit) }
        }
    }

    private func scaleRow(_ row: JournalBook.Row, canEdit: Bool) -> some View {
        let entry = model.entries[row.id]
        let steps = entry?.steps ?? []
        let chosen = steps.first { $0.value == row.scale }
        let tint = JournalTint.scale(row.id)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                JournalOverline(text: entry?.name ?? row.id)
                Spacer()
                if let chosen {
                    Text(verbatim: chosen.word)
                        .font(StrandFont.subhead.weight(.semibold))
                        .foregroundStyle(tint)
                        .transition(.opacity)
                }
            }
            HStack(spacing: 8) {
                ForEach(steps, id: \.value) { step in
                    let on = row.scale == step.value
                    let dim = row.scale != nil && !on
                    Button {
                        Task {
                            if on { await model.clear(row.id) } else { await model.answer(row.id, yes: true, scale: step.value) }
                        }
                    } label: {
                        JournalScaleGlyph(scale: row.id, step: step.value,
                                          color: on ? StrandPalette.inkOnBright
                                              : (dim ? StrandPalette.textTertiary : StrandPalette.textPrimary))
                            .scaleEffect(on ? 1.08 : 1)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(
                                RoundedRectangle(cornerRadius: style.tileRadius, style: .continuous)
                                    .fill(on ? tint : style.fill)
                            )
                            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: on)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canEdit)
                    .accessibilityLabel(Text(verbatim: "\(entry?.name ?? row.id): \(step.word)"))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    // MARK: - Sets

    @ViewBuilder private var stackRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            JournalOverline(text: String(localized: "Your sets"), symbol: "square.stack.3d.up.fill", tint: StrandPalette.accent)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.stacks) { stack in
                        Button { Task { await model.apply(stack) } } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: stack.name)
                                    .font(StrandFont.body.weight(.semibold))
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Text("\(stack.items.count) entries")
                                    .font(StrandFont.footnote)
                                    .foregroundStyle(StrandPalette.textSecondary)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .frame(minHeight: 56)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(StrandPalette.accent.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Edit") { editingStack = stack }
                            Button("Delete", role: .destructive) { Task { await model.deleteStack(stack.id) } }
                        }
                        .accessibilityHint(Text("Logs every entry of this set now"))
                    }
                    Button(action: newStack) {
                        Label("New set", systemImage: "plus")
                            .font(StrandFont.body.weight(.medium))
                            .padding(.horizontal, 16)
                            .frame(minHeight: 56)
                            .background(RoundedRectangle(cornerRadius: style.tileRadius, style: .continuous).fill(style.fill))
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func newStack() {
        editingStack = JournalStack(name: "", items: [], sortIndex: model.stacks.count,
                                    updatedTs: Int(Date().timeIntervalSince1970))
    }

    // MARK: - Groups

    private func groupSection(_ group: JournalBook.Group, page: JournalBook.DayPage) -> some View {
        let tint = JournalTint.category(group.category)
        return VStack(alignment: .leading, spacing: 12) {
            JournalOverline(text: group.name, symbol: JournalTint.symbol(group.category), tint: tint)
            tiles(group.rows, tint: tint, page: page)
        }
    }

    private func tiles(_ rows: [JournalBook.Row], tint: Color, page: JournalBook.DayPage) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(rows) { row in
                JournalTile(row: row, entry: model.entries[row.id], tint: tint, canEdit: page.canEdit,
                            tap: { tap(row) },
                            answer: { yes in answer(row, yes: yes) },
                            clear: { Task { await model.clear(row.id) } },
                            open: { editing = row })
            }
        }
    }

    /// One tap does the same on every tile: a suggestion is confirmed, anything else goes open, yes, no and back
    /// to open. Amount, time and minutes are added through the tile's own plus, never by a tap that also answers.
    private func tap(_ row: JournalBook.Row) {
        if row.state == "suggested" {
            Task { await model.answer(row.id, yes: row.answer ?? true, amount: row.amount, unit: row.unit,
                                      minute: row.minuteOfDay, duration: row.durationMinutes,
                                      origin: row.basis == "yesterday" ? .yesterday : .data) }
            return
        }
        switch (row.state, row.answer) {
        case ("answered", true?): answer(row, yes: false)
        case ("answered", false?): Task { await model.clear(row.id) }
        default: answer(row, yes: true)
        }
    }

    private func answer(_ row: JournalBook.Row, yes: Bool) {
        Task {
            await model.answer(row.id, yes: yes, amount: yes ? row.amount : nil, unit: yes ? row.unit : nil,
                               minute: yes ? row.minuteOfDay : nil, duration: yes ? row.durationMinutes : nil,
                               origin: row.state == "suggested" ? .edited : .new)
        }
    }

    private func mostlySame(_ page: JournalBook.DayPage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { showMostlySame.toggle() }
            } label: {
                HStack(spacing: 8) {
                    JournalOverline(text: String(localized: "Mostly the same"), symbol: "equal.circle.fill",
                                    tint: StrandPalette.textSecondary)
                    Spacer()
                    Text(verbatim: "\(page.mostlySame.count)")
                        .font(StrandFont.subhead.monospacedDigit())
                        .foregroundStyle(StrandPalette.textTertiary)
                    Image(systemName: "chevron.down")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(StrandPalette.textTertiary)
                        .rotationEffect(.degrees(showMostlySame ? 180 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if showMostlySame {
                tiles(page.mostlySame, tint: StrandPalette.textSecondary, page: page)
                    .transition(.opacity)
            }
        }
    }

    // MARK: - Actions

    private func actions(_ page: JournalBook.DayPage) -> some View {
        let rows = page.groups.flatMap(\.rows) + page.mostlySame
        let suggested = rows.contains { $0.state == "suggested" }
        let open = rows.contains { $0.state == "open" }
        return VStack(spacing: 12) {
            if page.canEdit && suggested {
                Button { Task { await model.confirmAll() } } label: {
                    Label("Confirm all", systemImage: "checkmark")
                        .font(StrandFont.headline)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Capsule().fill(StrandPalette.accent))
                        .foregroundStyle(StrandPalette.forgeOnAccent)
                }
                .buttonStyle(.plain)
            }
            if page.canEdit && open {
                if suggested {
                    Button { Task { await model.restNo() } } label: {
                        Text("Everything else: no")
                            .font(StrandFont.subhead.weight(.medium))
                            .foregroundStyle(StrandPalette.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(Capsule().fill(style.card))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button { Task { await model.restNo() } } label: {
                        Text("Everything else: no")
                            .font(StrandFont.headline)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Capsule().fill(style.card))
                            .foregroundStyle(StrandPalette.textPrimary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if page.canEdit && !suggested && !open {
                Label("All answered", systemImage: "checkmark.seal.fill")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.chargeColor)
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            if !page.canEdit {
                Text("Days further back stay as they are.")
                    .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                    .frame(maxWidth: .infinity)
            }
        }
        .disabled(model.busy)
    }

    private var footer: some View {
        JournalFlowLayout(spacing: 8) {
            footerButton(String(localized: "What to ask"), symbol: "slider.horizontal.3") { showCatalog = true }
            if model.stacks.isEmpty {
                footerButton(String(localized: "New set"), symbol: "square.stack.3d.up", action: newStack)
            }
            if !model.unsorted.isEmpty {
                footerButton(String(localized: "Tidy up (\(model.unsorted.count))"), symbol: "wand.and.stars") { showTidyUp = true }
            }
        }
    }

    private func footerButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(verbatim: title) } icon: { Image(systemName: symbol) }
                .font(StrandFont.subhead.weight(.medium))
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Capsule().fill(style.card))
                .foregroundStyle(StrandPalette.textPrimary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Parts

/// A quiet section label with its symbol in the section's colour.
struct JournalOverline: View {
    let text: String
    var symbol: String?
    var tint: Color = StrandPalette.textSecondary

    var body: some View {
        HStack(spacing: 8) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(tint)
            }
            Text(verbatim: text.uppercased())
                .font(.system(.footnote, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(StrandPalette.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// How much of the day is answered, as a glowing ring in the journal's colour.
struct JournalProgressRing: View {
    let answered: Int
    let asked: Int

    private var fraction: Double { asked > 0 ? min(1, Double(answered) / Double(asked)) : 0 }
    private var done: Bool { asked > 0 && answered >= asked }

    var body: some View {
        ZStack {
            Circle().stroke(StrandPalette.surfaceInset, lineWidth: 7)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(AngularGradient(colors: [StrandPalette.metricAmber, StrandPalette.effortColor, StrandPalette.metricAmber],
                                        center: .center),
                        style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: StrandPalette.effortColor.opacity(0.55), radius: 8)
                .animation(.easeOut(duration: 0.5), value: fraction)
            if done {
                Image(systemName: "checkmark")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(StrandPalette.effortColor)
            } else {
                VStack(spacing: 0) {
                    Text(verbatim: "\(answered)")
                        .font(.system(.title3, design: .rounded, weight: .semibold).monospacedDigit())
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text(verbatim: "/" + String(asked))
                        .font(StrandFont.caption.monospacedDigit())
                        .foregroundStyle(StrandPalette.textTertiary)
                }
            }
        }
        .frame(width: 72, height: 72)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(answered) of \(asked) answered"))
    }
}

/// One entry as a tile, all of one size in a grid of two: its symbol on a square of the section's colour, its state
/// in the corner, its name and one short line for amount, time or where a prefill came from. One tap answers on
/// every tile; an entry that takes an amount, a time or minutes has its own plus for them.
struct JournalTile: View {
    let row: JournalBook.Row
    let entry: JournalBook.Entry?
    let tint: Color
    let canEdit: Bool
    let tap: () -> Void
    let answer: (Bool) -> Void
    let clear: () -> Void
    let open: () -> Void
    @Environment(\.journalStyle) private var style

    private var isYes: Bool { row.state == "answered" && row.answer == true }
    private var isNo: Bool { row.state == "answered" && row.answer == false }
    private var isSuggested: Bool { row.state == "suggested" }
    private var hasDetails: Bool { !(entry?.captures.isEmpty ?? true) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.tileRadius, style: .continuous)
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    icon
                    Spacer(minLength: 4)
                    badge
                }
                Spacer(minLength: 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: entry?.name ?? row.id)
                        .font(StrandFont.subhead.weight(.semibold))
                        .foregroundStyle(isNo ? StrandPalette.textTertiary : StrandPalette.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: detail ?? stateWord ?? " ")
                        .font(StrandFont.footnote)
                        .foregroundStyle(row.askStillTrue ? StrandPalette.accent
                                         : (isYes ? tint : StrandPalette.textSecondary))
                        .lineLimit(1)
                        .padding(.trailing, hasDetails && canEdit ? 30 : 0)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
            .background(shape.fill(isYes ? tint.opacity(0.18) : style.fill.opacity(isNo ? 0.5 : 1)))
            .overlay {
                if isYes {
                    shape.strokeBorder(tint.opacity(0.55), lineWidth: 1)
                } else if isSuggested {
                    shape.strokeBorder(tint.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                }
            }
            .contentShape(shape)
            .animation(.easeInOut(duration: 0.18), value: row.state)
            .animation(.easeInOut(duration: 0.18), value: row.answer)
        }
        .buttonStyle(.plain)
        .disabled(!canEdit)
        .overlay(alignment: .bottomTrailing) {
            if hasDetails && canEdit {
                Button(action: open) {
                    Image(systemName: "plus")
                        .font(.system(.footnote, weight: .bold))
                        .foregroundStyle(tint)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(tint.opacity(0.18)))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Details"))
            }
        }
        .contextMenu {
            if canEdit {
                Button { answer(true) } label: { Label("Yes", systemImage: "checkmark") }
                Button { answer(false) } label: { Label("No", systemImage: "xmark") }
                if row.state != "open" { Button(role: .destructive, action: clear) { Label("Clear", systemImage: "arrow.uturn.backward") } }
            }
            Button(action: open) { Label("Details", systemImage: "ellipsis.circle") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: [entry?.name ?? row.id, stateWord, detail].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(isYes ? .isSelected : [])
    }

    /// The entry's symbol on a square of its section's colour, grey once answered no.
    private var icon: some View {
        Image(systemName: entry?.symbol ?? "circle")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.white)
            .frame(width: 34, height: 34)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(isNo ? AnyShapeStyle(StrandPalette.textTertiary.opacity(0.35)) : AnyShapeStyle(tint.gradient))
            )
            .accessibilityHidden(true)
    }

    /// Yes as a filled check, no as a cross, open as an empty ring to tap, a suggestion as a dashed ring.
    @ViewBuilder private var badge: some View {
        if isYes {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 22))
                .foregroundStyle(tint)
        } else if isNo {
            Image(systemName: "xmark.circle")
                .font(.system(size: 22))
                .foregroundStyle(StrandPalette.textTertiary)
        } else if isSuggested {
            Circle().strokeBorder(tint, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .frame(width: 22, height: 22)
        } else {
            Circle().strokeBorder(StrandPalette.textTertiary.opacity(0.7), lineWidth: 1.5)
                .frame(width: 22, height: 22)
        }
    }

    private var stateWord: String? {
        if isYes { return String(localized: "Yes") }
        if isNo { return String(localized: "No") }
        if isSuggested { return String(localized: "Suggested") }
        return nil
    }

    /// Amount, time and where a prefill came from, in one short line.
    private var detail: String? {
        if row.askStillTrue { return String(localized: "Still true?") }
        if isNo { return String(localized: "No") }
        var parts: [String] = []
        if let amount = row.amount, row.answer != false {
            parts.append(JournalFormat.amount(amount, entry: entry, fallbackUnit: row.unit))
        }
        if row.count > 1 { parts.append(String(localized: "\(row.count) times")) }
        if let minute = row.minuteOfDay, row.answer != false { parts.append(JournalFormat.time(minute)) }
        if let minutes = row.durationMinutes, row.answer != false { parts.append(JournalFormat.minutes(minutes)) }
        if isSuggested {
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

/// The journal's colours: one per feeling and one per category, so each section has its own and a row never does.
enum JournalTint {
    static func scale(_ id: String) -> Color {
        switch id {
        case "mood": return StrandPalette.metricAmber
        case "tension": return StrandPalette.metricCyan
        case "energy": return StrandPalette.chargeColor
        default: return StrandPalette.accent
        }
    }

    static func category(_ category: String) -> Color {
        switch JournalBehaviourCategory(rawValue: category) {
        case .drinks: return StrandPalette.metricAmber
        case .food: return StrandPalette.effortColor
        case .supplements: return StrandPalette.metricCyan
        case .medication, .cycle: return StrandPalette.metricRose
        case .sleepEvening: return StrandPalette.restColor
        case .movement: return StrandPalette.chargeColor
        case .body: return StrandPalette.cardioColor
        case .mind: return StrandPalette.metricPurple
        case .life: return StrandPalette.stressColor
        case .other, nil: return StrandPalette.accent
        }
    }

    static func symbol(_ category: String) -> String {
        switch JournalBehaviourCategory(rawValue: category) {
        case .drinks: return "cup.and.saucer.fill"
        case .food: return "fork.knife"
        case .supplements: return "pills.fill"
        case .medication: return "cross.case.fill"
        case .sleepEvening: return "moon.fill"
        case .movement: return "figure.walk"
        case .body: return "heart.fill"
        case .mind: return "brain.head.profile"
        case .life: return "person.2.fill"
        case .cycle: return "drop.fill"
        case .other, nil: return "square.grid.2x2.fill"
        }
    }
}

/// Wraps tiles onto as many lines as they need; a tile wider than the line is offered the line's width.
struct JournalFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width { x = 0; y += row + spacing; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
        }
        return CGSize(width: width, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

/// The journal's figures in the reader's words.
enum JournalFormat {
    static func amount(_ value: Double, unit: String?) -> String {
        let number = value == value.rounded() ? String(Int(value)) : value.formatted(.number.precision(.fractionLength(0...1)))
        guard let unit, !unit.isEmpty else { return number }
        return "\(number) \(unit)"
    }

    /// An amount with its unit in the number the amount takes ("1 drink", "2 drinks").
    static func amount(_ value: Double, entry: JournalBook.Entry?, fallbackUnit: String? = nil) -> String {
        if let raw = entry?.unit, let unit = JournalUnit(rawValue: raw) {
            return amount(value, unit: JournalBehaviourNames.unitName(unit, count: value, languageTag: JournalLanguage.tag))
        }
        return amount(value, unit: entry?.unitName ?? fallbackUnit)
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
