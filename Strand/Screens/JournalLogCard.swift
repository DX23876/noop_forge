import SwiftUI
import StrandDesign
import StrandCore

/// Native journal logging, yes/no chips and numeric fields for the merged behaviour catalog plus a
/// custom-question field, hosted at the top of Insights. Answers write under
/// `Repository.journalDeviceId` ("noop-journal"), NEVER the imported source, so a CSV re-import can't
/// clobber them and clearing is safe (imported rows are never touched). Tri-state: tapping the selected
/// chip again clears the answer. Day attribution follows the importer's wake-day convention, answers
/// describe the night and day leading into the selected morning, so logged days line up with imported
/// history.
///
/// v2 (#322): items sit under collapsible groups (Nutrition / Supplements / …); an item can be a
/// numeric value (with a unit) instead of a toggle; and custom items can be renamed / regrouped /
/// converted / reordered in edit mode. The stored KEY (`canonical`) never changes on a rename, so all
/// history, logged and imported, stays joined under the original question.
/// `.task(id:)` key for the card's day read: which pill is selected, plus the host's live "today", so a
/// midnight rollover under an open screen re-reads too.
private struct JournalDayKey: Equatable {
    let offset: Int
    let anchor: String
}

struct JournalLogCard: View {
    @EnvironmentObject var repo: Repository
    /// Only for the duplicate review, which is a Coach feature end to end. Injected at both app roots
    /// (`StrandApp` / `StrandiOSApp`), so this resolves wherever the card is hosted.
    @EnvironmentObject var coach: AICoachEngine
    /// The journal catalog is single-user state owned here (UserDefaults-backed), so hosting the card
    /// needs no app-level injection.
    @StateObject private var catalog = JournalCatalogStore()

    /// Distinct imported question strings (from InsightsView's load), adopted into the catalog so
    /// logged answers and imported history group under the same behaviour. Arrives late (it needs the
    /// host's history read) — until then the catalog's own starters and custom items carry the card.
    let importedQuestions: [String]
    /// #860 item 4: the host's live "today" key. The pills are relative to the current date, so when the
    /// calendar day rolls over under a screen that stayed open, this changes and the day below is re-read
    /// — otherwise yesterday's answers would sit under a pill that now says "Today".
    let dayAnchor: String
    @Binding var dayOffset: Int            // -1 = tomorrow, 0 = today, 1 = yesterday
    /// "The journal history changed" — the host refreshes its derived analysis when it suits it. NOT a
    /// request to reload this card: the answers below are this card's own.
    let onChanged: () -> Void

    init(importedQuestions: [String], dayAnchor: String, dayOffset: Binding<Int>,
         onChanged: @escaping () -> Void) {
        self.importedQuestions = importedQuestions
        self.dayAnchor = dayAnchor
        self._dayOffset = dayOffset
        self.onChanged = onChanged
    }

    /// The selected day's answers, owned HERE.
    ///
    /// They used to be `let`s from InsightsView's `@State`, which made every chip tap a state change on
    /// the host — and re-evaluating that host means its whole body: the experiment snapshot, the ranked
    /// effects, the correlations, every card on the screen. The card only ever needs one day of native
    /// rows, and both reads are single-day and index-backed (`journal` is keyed by
    /// (deviceId, day, question)), so it reads them itself. A tap now repaints this card and nothing
    /// else, and the card no longer waits for the host's full history load to render at all.
    @State private var answers: [String: Bool] = [:]
    @State private var numericAnswers: [String: Double] = [:]
    /// The day before the shown one, for "same as the day before".
    @State private var previousAnswers: [String: Bool] = [:]
    @State private var previousNumbers: [String: Double] = [:]
    /// Questions answered per day across the week strip, and every day with an answer for the run of days.
    @State private var weekAnswered: [String: Set<String>] = [:]
    @State private var answeredDays: Set<String> = []
    /// Finished groups the wearer opened again; a finished group otherwise folds to one line.
    @State private var unfolded: Set<JournalGroup> = []
    /// The last "same as the day before", for its undo notice.
    @State private var lastFill: FillUndo?

    private struct FillUndo: Equatable {
        let id = UUID()
        let day: String
        let questions: [String]
    }

    private var forge: Bool { NoopVisualStyle.skin == .forge }

    /// The resolved catalog, bucketed by group — memoized.
    ///
    /// `resolvedItems` merges the imported questions with the saved catalog and the starters and sorts
    /// the result; computing it in `body` meant redoing that merge on every chip tap, when its inputs
    /// (the imported set, the catalog itself, and edit mode) had not moved at all. Refreshed by
    /// `refreshGrouped()` exactly when one of them does.
    @State private var grouped: [JournalGroup: [JournalCatalogItem]] = [:]

    /// Merge candidates for the review sheet, and the per-wording answer counts behind them.
    @State private var duplicateCandidates: [JournalMerge.Candidate] = []
    @State private var duplicateCounts: [String: Int] = [:]
    @State private var showingDuplicates = false
    /// Where the review stands. The scan is one request to the user's own provider, so the sheet says
    /// which of these it is instead of leaving an empty list to be read as "nothing found".
    @State private var duplicateScan: DuplicateScanState = .idle
    /// The survivor the user picked per group, overriding the model's `KEEP`.
    @State private var duplicateTargets: [String: String] = [:]
    /// Pairs the user has waved away, newline-joined so the list stops proposing them every time.
    @AppStorage("journal.dismissedDuplicatePairs") private var dismissedPairsRaw = ""
    private var dismissedPairs: Set<String> {
        Set(dismissedPairsRaw.split(separator: "\n").map(String.init))
    }
    /// The catalog the last reply was bought for, and the reply itself. Re-opening an unchanged list
    /// re-derives the groups from this instead of spending a second request; the derivation is pure, so
    /// dismissals and answer counts still apply freshly.
    @AppStorage("journal.duplicateScanFingerprint") private var duplicateScanFingerprint = ""
    @AppStorage("journal.duplicateScanReply") private var duplicateScanReply = ""

    enum DuplicateScanState: Equatable {
        case idle
        case running
        case done
        /// The request produced no usable answer — no key, no network, or nothing parseable.
        case failed
    }

    @State private var customDraft = ""
    @State private var customIsNumeric = false
    @State private var customGroup: JournalGroup = .other
    /// Edit mode: swaps the answer controls for rename/group/convert/remove and reveals hidden items.
    @State private var editing = false
    /// Collapsed groups (persisted per group).
    /// New installs lead with Nutrition and keep the other categories one tap away. A saved empty value
    /// still means the user deliberately expanded everything.
    /// Analysis migration required: no. Journal answers and their attribution are unchanged.
    @AppStorage("journal.collapsedGroups") private var collapsedGroupsRaw = JournalGroup.displayOrder
        .dropFirst().map(\.rawValue).joined(separator: ",")
    /// The item being renamed (drives the rename sheet).
    @State private var renaming: JournalCatalogItem?
    @State private var renameDraft = ""

    private var dayKey: String { Self.dayKey(offset: dayOffset) }

    /// The day an offset names (-1 tomorrow, 0 today, 1 yesterday), the one formula the pills use.
    private static func dayKey(offset: Int) -> String {
        Repository.localDayKey(
            Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date())
    }

    /// The resolved catalog bucketed by group, each group ordered by sortIndex then display.
    ///
    /// One pass, not six: `resolvedItems` merges the imported questions with the saved catalog and the
    /// starters, and the old `items(in:)` re-ran that whole merge for every one of the six groups on
    /// every render. Same items, same order — see `JournalLogicTests`.
    static func itemsByGroup(_ resolved: [JournalCatalogItem]) -> [JournalGroup: [JournalCatalogItem]] {
        Dictionary(grouping: resolved, by: \.group)
            .mapValues { $0.sorted { ($0.sortIndex, $0.display) < ($1.sortIndex, $1.display) } }
    }

    private var collapsedGroups: Set<String> {
        Set(collapsedGroupsRaw.split(separator: ",").map(String.init))
    }

    private func toggleCollapsed(_ group: JournalGroup) {
        var set = collapsedGroups
        if set.contains(group.rawValue) { set.remove(group.rawValue) } else { set.insert(group.rawValue) }
        collapsedGroupsRaw = set.sorted().joined(separator: ",")
    }

    var body: some View {
        let collapsed = collapsedGroups
        return VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            if forge && !editing {
                forgeHead
            } else {
                classicHead
            }
            journalBody(collapsed: collapsed)
        }
        .overlay(alignment: .bottom) {
            if let lastFill {
                JournalUndoToast(label: String(localized: "Filled \(lastFill.questions.count) from the day before")) {
                    Task { await undoFill(lastFill) }
                }
                .padding(.bottom, NoopMetrics.gap)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $renaming) { item in renameSheet(item) }
        .sheet(isPresented: $showingDuplicates) { duplicatesSheet }
        // The selected day's answers, re-read on arrival, on a pill switch, and on a calendar-day
        // rollover. Two single-day queries — nothing here depends on the host's history load.
        .task(id: JournalDayKey(offset: dayOffset, anchor: dayAnchor)) { await loadDay() }
        // The catalog memo's inputs, and only those: the host's imported questions (they arrive after
        // its history read), edit mode (it reveals hidden items), and the catalog's own contents
        // (rename / regroup / retype / add / remove / restore all write `items`).
        .onAppear { refreshGrouped() }
        .onChangeCompat(of: importedQuestions) { _ in refreshGrouped() }
        .onChangeCompat(of: editing) { _ in refreshGrouped() }
        .onChangeCompat(of: catalog.items) { _ in refreshGrouped() }
    }

    /// The original head: section title, edit switch and the day pills.
    @ViewBuilder private var classicHead: some View {
            HStack(alignment: .center) {
                SectionHeader("Journal", overline: "Log")
                Spacer()
                if editing {
                    pillButton("Done", selected: true) { editing = false }
                } else {
                    pillButton("Edit", selected: false) { editing = true }
                }
            }
            // Day picker (#656): a bounded, scrollable range — Tomorrow back through the last 7 days — so
            // any recent day can be backfilled (was Yesterday/Today/Tomorrow only). Chronological
            // left→right; snaps to the selected day, so a deep-link from the Today journal widget lands on
            // that day's pill. Only when not editing.
            if !editing {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(Self.journalDayOffsets, id: \.self) { off in
                                dayPill(journalDayLabel(off), offset: off).id(off)
                            }
                            // End breathing room lets Today/Tomorrow align without ScrollView clamping
                            // the request back into a chopped historical pill at the leading edge.
                            Color.clear.frame(width: 200)
                        }
                        .padding(.horizontal, 1)   // don't clip the selected pill's ring
                    }
                    .scrollIndicators(.hidden)
                    // Defer the initial scroll a tick: scrollTo in onAppear can no-op before the pills lay
                    // out, which would leave the picker on the oldest day instead of the selected one.
                    .onAppear {
                        DispatchQueue.main.async {
                            proxy.scrollTo(journalLeadingOffset(for: dayOffset), anchor: .leading)
                        }
                    }
                    // onChangeCompat, not onChange: the zero/two-arg onChange is macOS 14+, and this card
                    // is shared with the macOS 13 target.
                    .onChangeCompat(of: dayOffset) { newValue in
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(journalLeadingOffset(for: newValue), anchor: .leading)
                        }
                    }
                }
            }
    }

    @ViewBuilder private func journalBody(collapsed: Set<String>) -> some View {
            NoopCard(cornerRadius: NoopMetrics.groupedRadius) {
                VStack(alignment: .leading, spacing: 10) {
                    if !forge || editing || dayOffset == -1 {
                    Text(editing
                         ? "Rename, regroup, or remove an item to tidy your list. Renaming keeps the original question behind the scenes, so a WHOOP import still lines up. Custom items are deleted; built-in ones are hidden and can be restored below."
                         : dayOffset == -1
                         ? "Logging ahead for tomorrow: today's activities inform tomorrow's recovery, just as yesterday's are reflected in today's. Tomorrow's answers line up with tomorrow's morning."
                         : "Answers are about the night and day leading into this morning, the same attribution a WHOOP export uses, so logged and imported days line up.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    if editing, duplicateReviewAvailable {
                        duplicatesRow
                    }

                    ForEach(JournalGroup.displayOrder, id: \.self) { group in
                        if forge && !editing {
                            forgeGroupBlock(group, items: grouped[group] ?? [])
                        } else {
                            groupBlock(group, items: grouped[group] ?? [],
                                       collapsed: collapsed.contains(group.rawValue))
                        }
                    }

                    Divider().overlay(StrandPalette.hairline)
                    addRow
                    if forge && !editing && dayOffset != -1 {
                        Text("Answers are about the night and day leading into this morning, the same attribution a WHOOP export uses, so logged and imported days line up.")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
    }

    private func refreshGrouped() {
        grouped = Self.itemsByGroup(catalog.resolvedItems(imported: importedQuestions,
                                                          includeHidden: editing))
    }

    // MARK: - Forge head

    /// The questions the page asks, in display order: every shown item of every group.
    private var shownItems: [JournalCatalogItem] {
        JournalGroup.displayOrder.flatMap { (grouped[$0] ?? []).filter { !$0.hidden } }
    }

    private func isAnswered(_ item: JournalCatalogItem) -> Bool {
        answers[item.canonical] != nil || numericAnswers[item.canonical] != nil
    }

    private var forgeHead: some View {
        let items = shownItems
        let left = items.filter { !isAnswered($0) }.count
        let run = JournalDayProgress.streak(answeredDays: answeredDays, today: Self.dayKey(offset: 0))
        let fill = JournalDayProgress.fillFromDayBefore(
            tracked: items.map(\.canonical), dayAnswers: answers, dayNumbers: numericAnswers,
            previousAnswers: previousAnswers, previousNumbers: previousNumbers)
        return VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            HStack(alignment: .center, spacing: NoopMetrics.gap) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: dayLine)
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                    Group {
                        if items.isEmpty { Text("Nothing tracked") }
                        else if left == 0 { Text("All done") }
                        else { Text("\(left) left") }
                    }
                    .font(StrandFont.heroNumber)
                    .foregroundStyle(StrandPalette.textPrimary)
                    if run >= 2 {
                        Label { Text("\(run) in a row") } icon: { Image(systemName: "flame.fill") }
                            .font(StrandFont.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(StrandPalette.effortColor)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(StrandPalette.effortColor.opacity(0.14), in: Capsule())
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 8) {
                    Button("Edit") { editing = true }
                        .font(StrandFont.footnote.weight(.semibold))
                        .foregroundStyle(StrandPalette.accent)
                        .buttonStyle(.plain)
                    if !items.isEmpty {
                        JournalDayRing(segments: items.map { item in
                            JournalDayRing.Segment(id: item.canonical,
                                                   tint: answers[item.canonical] == false ? StrandPalette.textTertiary : item.group.tint,
                                                   answered: isAnswered(item))
                        })
                    }
                }
            }
            JournalWeekStrip(days: weekDays(tracked: items.map(\.canonical)), selected: dayOffset) { pick in
                withAnimation(.easeOut(duration: 0.2)) { dayOffset = pick }
            }
            if fill.count > 0 {
                Button { Task { await applyFill(fill) } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.on.doc")
                        Text("Same as the day before")
                        Text(verbatim: "\(fill.count)")
                            .monospacedDigit()
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    .font(StrandFont.footnote.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .background(StrandPalette.surfaceInset, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .onChangeCompat(of: answers) { _ in noteShownDay() }
        .onChangeCompat(of: numericAnswers) { _ in noteShownDay() }
    }

    /// "Today, 6 December", "Yesterday, …", "Tomorrow, …" or the weekday for older days.
    private var dayLine: String {
        let date = Calendar.current.date(byAdding: .day, value: -dayOffset, to: Date()) ?? Date()
        let day = date.formatted(.dateTime.month(.wide).day())
        switch dayOffset {
        case -1: return String(localized: "Tomorrow, \(day)")
        case 0: return String(localized: "Today, \(day)")
        case 1: return String(localized: "Yesterday, \(day)")
        default: return "\(date.formatted(.dateTime.weekday(.wide))), \(day)"
        }
    }

    private func weekDays(tracked: [String]) -> [JournalWeekStrip.Day] {
        Self.journalDayOffsets.map { offset in
            let key = Self.dayKey(offset: offset)
            let date = Calendar.current.date(byAdding: .day, value: -offset, to: Date()) ?? Date()
            return JournalWeekStrip.Day(offset: offset, key: key, date: date,
                                        fraction: JournalDayProgress.fraction(answered: weekAnswered[key] ?? [],
                                                                              tracked: tracked))
        }
    }

    /// Keeps the strip and the run of days in step with a tap, without another read.
    private func noteShownDay() {
        let key = dayKey
        let done = Set(answers.keys).union(numericAnswers.keys)
        weekAnswered[key] = done
        if done.isEmpty { answeredDays.remove(key) } else { answeredDays.insert(key) }
    }

    /// Writes the day before's answers into every open question, then offers the way back.
    private func applyFill(_ fill: JournalDayProgress.Fill) async {
        let day = dayKey
        for (q, value) in fill.answers { answers[q] = value }
        for (q, value) in fill.numbers { numericAnswers[q] = value; answers[q] = true }
        for (q, value) in fill.answers { await repo.saveJournalAnswer(day: day, question: q, answeredYes: value) }
        for (q, value) in fill.numbers { await repo.saveJournalNumeric(day: day, question: q, value: value) }
        onChanged()
        let undo = FillUndo(day: day, questions: Array(fill.answers.keys) + Array(fill.numbers.keys))
        withAnimation(.easeOut(duration: 0.25)) { lastFill = undo }
        try? await Task.sleep(nanoseconds: 8_000_000_000)
        if lastFill == undo { withAnimation(.easeIn(duration: 0.2)) { lastFill = nil } }
    }

    private func undoFill(_ undo: FillUndo) async {
        withAnimation(.easeIn(duration: 0.2)) { lastFill = nil }
        if undo.day == dayKey {
            for q in undo.questions { answers[q] = nil; numericAnswers[q] = nil }
        }
        for q in undo.questions { await repo.clearJournalAnswer(day: undo.day, question: q) }
        onChanged()
    }

    // MARK: - Forge groups

    /// A group under its coloured symbol. Once every question in it is answered it folds to one line
    /// with the answers as icons, until it is opened again.
    @ViewBuilder private func forgeGroupBlock(_ group: JournalGroup, items all: [JournalCatalogItem]) -> some View {
        let items = all.filter { !$0.hidden }
        if !items.isEmpty {
            let finished = items.allSatisfy(isAnswered)
            if finished && !unfolded.contains(group) {
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { _ = unfolded.insert(group) }
                } label: {
                    HStack(spacing: 10) {
                        Text(group.title)
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                        Spacer(minLength: 0)
                        ForEach(items.prefix(5)) { item in
                            JournalGroupIcon(group: group, lit: answers[item.canonical] != false, size: 22)
                        }
                        if items.count > 5 {
                            Text(verbatim: "+" + String(items.count - 5))
                                .font(StrandFont.caption)
                                .foregroundStyle(StrandPalette.textTertiary)
                        }
                        Image(systemName: "checkmark")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(StrandPalette.surfaceBase)
                            .frame(width: 20, height: 20)
                            .background(StrandPalette.statusPositive, in: Circle())
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("\(group.title), all \(items.count) answered. Open."))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(group.title)
                            .font(StrandFont.subhead.weight(.semibold))
                            .foregroundStyle(StrandPalette.textPrimary)
                        Spacer(minLength: 0)
                        if finished {
                            Button {
                                withAnimation(.easeOut(duration: 0.2)) { _ = unfolded.remove(group) }
                            } label: {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(StrandPalette.textTertiary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Fold \(group.title)"))
                        }
                    }
                    ForEach(items) { item in forgeItemRow(item) }
                }
            }
        }
    }

    private func forgeItemRow(_ item: JournalCatalogItem) -> some View {
        HStack(spacing: 12) {
            JournalGroupIcon(group: item.group, lit: answers[item.canonical] != false)
            Text(verbatim: item.display)
                .font(StrandFont.body)
                .foregroundStyle(StrandPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if item.kind.isNumeric {
                numericField(item)
            } else {
                JournalAnswerButtons(answer: answers[item.canonical], tint: item.group.tint) { value in
                    setAnswer(item.canonical, to: value)
                }
            }
        }
        .frame(minHeight: 48)
    }

    // MARK: - Duplicate questions (WHOOP re-wordings)

    /// The review exists only with the Coach on and configured, because the Coach's cheap model IS the
    /// detection — see `JournalDuplicateReviewer`. Without it there is no row, no sheet and no greyed
    /// affordance: the edit menu looks exactly as it did before this feature, rather than advertising
    /// something the user cannot reach from here.
    private var duplicateReviewAvailable: Bool {
        CoachFeaturePrefs.isEnabled && coach.isConfigured
    }

    /// The row that opens the review. It can no longer promise a count — nothing has been compared
    /// yet — so it names the action, and tapping it is what authorises the one request.
    private var duplicatesRow: some View {
        Button { showingDuplicates = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.triangle.merge")
                    .font(StrandFont.body)
                    .appleInspiredMenuIcon("journal")
                VStack(alignment: .leading, spacing: 2) {
                    Text("Find duplicate questions")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text("A WHOOP export can carry several wordings for the same habit, which splits its history. Your coach model compares the wordings — no answers or dates are sent.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .buttonStyle(.plain)
    }

    /// Load the review: one request to the cheap model, or none at all when the catalog has not moved
    /// since the last one.
    ///
    /// `force` is the explicit re-scan, the only path that spends a second request on an unchanged
    /// list — the user asking again is the one reason to distrust the cached answer.
    private func loadDuplicates(force: Bool = false) async {
        guard duplicateReviewAvailable else { duplicateCandidates = []; return }
        let counts = await repo.journalQuestionCounts()
        let list = AICoachEngine.journalQuestionList(
            catalog.resolvedItems(imported: importedQuestions).map(\.canonical))
        duplicateCounts = counts

        let fingerprint = AICoachEngine.journalCatalogFingerprint(list)
        // With fewer than two visible questions there is nothing to compare. This is a successful
        // local result, not a provider failure, and must never spend an API request.
        if list.count < 2 {
            duplicateCandidates = []
            duplicateTargets = [:]
            duplicateScanReply = ""
            duplicateScanFingerprint = fingerprint
            duplicateScan = .done
            return
        }
        if !force, fingerprint == duplicateScanFingerprint {
            if applyDuplicateReply(duplicateScanReply, list: list, counts: counts) { return }
            // A development build may have cached an answer before invalid replies were distinguished.
            // Forget it and make one clean request rather than pinning the review to a false empty state.
            duplicateScanFingerprint = ""
            duplicateScanReply = ""
        }

        duplicateCandidates = []
        duplicateScan = .running
        guard let reply = await coach.journalDuplicateReply(for: list) else {
            duplicateScan = .failed
            return
        }
        guard applyDuplicateReply(reply, list: list, counts: counts) else { return }
        duplicateScanReply = reply
        duplicateScanFingerprint = fingerprint
    }

    /// Derive the groups from a reply — the pure half, so it also runs on the cached reply and picks up
    /// dismissals and answer counts as they are now.
    @discardableResult
    private func applyDuplicateReply(_ reply: String, list: [String], counts: [String: Int]) -> Bool {
        switch AICoachEngine.journalDuplicateReview(from: reply,
                                                    questions: list,
                                                    counts: counts,
                                                    dismissed: dismissedPairs) {
        case let .candidates(candidates):
            duplicateCandidates = candidates
        case .noDuplicates:
            duplicateCandidates = []
        case .invalid:
            duplicateCandidates = []
            duplicateScan = .failed
            return false
        }
        duplicateTargets = duplicateTargets.filter { id, _ in
            duplicateCandidates.contains { $0.id == id }
        }
        duplicateScan = .done
        return true
    }

    /// The survivor for a group: the user's pick if they made one, otherwise the model's `KEEP`.
    private func target(for candidate: JournalMerge.Candidate) -> String {
        duplicateTargets[candidate.id].flatMap { candidate.questions.contains($0) ? $0 : nil }
            ?? candidate.suggestedTarget
    }

    private func applyMerge(_ candidate: JournalMerge.Candidate, target: String) {
        for question in candidate.questions where question != target {
            catalog.merge(question, into: target)
        }
        // Settled — drop the group locally. Acting on a group CHANGES the catalog, so re-running the
        // scan here would miss the cache and buy a second reply to answer what the user just answered.
        duplicateCandidates.removeAll { $0.id == candidate.id }
        duplicateTargets[candidate.id] = nil
        finishDuplicateAction()
    }

    /// What every catalog change here shares: the shown day re-reads through the new catalog, the
    /// answer counts catch up, and the host re-ranks its analysis on the changed history. No new
    /// request — the groups were adjusted in place above.
    private func finishDuplicateAction() {
        repo.journalAliasesChanged()
        refreshGrouped()
        Task {
            await loadDay()
            duplicateCounts = await repo.journalQuestionCounts()
            onChanged()
        }
    }

    private var duplicatesSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
                    Text("Your coach model read the question wordings and grouped the ones it takes for the same habit. Merging joins their history so an effect is ranked on all of it, and never deletes an answer — separate them again at any time. Check each group before merging.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(duplicateCandidates) { candidate in
                        candidateCard(candidate)
                    }

                    switch duplicateScan {
                    case .running:
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Comparing your questions…")
                                .font(StrandFont.subhead)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    case .failed:
                        // Named, not silent: an empty list here would read as "nothing found", which is
                        // the one thing this state does NOT mean.
                        Text("The coach model could not be reached, so nothing was compared. Check the connection or your provider in Coach settings, then try again.")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    case .done where duplicateCandidates.isEmpty:
                        Text("Nothing left to review.")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                    case .idle, .done:
                        EmptyView()
                    }
                }
                .padding(NoopMetrics.space4)
            }
            .navigationTitle("Duplicate questions")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { showingDuplicates = false }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Check again") { Task { await loadDuplicates(force: true) } }
                        .disabled(duplicateScan == .running)
                }
            }
            .task { await loadDuplicates() }
        }
    }

    private func candidateCard(_ candidate: JournalMerge.Candidate) -> some View {
        let kept = target(for: candidate)
        return NoopCard(cornerRadius: NoopMetrics.groupedRadius) {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(candidate.questions, id: \.self) { question in
                    candidateRow(question, in: candidate, kept: kept)
                }
                // Which history moves is named, not implied — and it is now a choice, so say that too.
                Text("Keeps: \(kept). Tap another wording to keep that one instead.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button("Merge") { applyMerge(candidate, target: kept) }
                        .buttonStyle(.noopProminent)
                    Button("Not the same") { dismiss(candidate) }
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    /// One wording in a group: tap to make it the survivor. Removing or hiding questions remains in
    /// the ordinary edit controls, separate from the focused merge / reject decision here.
    private func candidateRow(_ question: String,
                              in candidate: JournalMerge.Candidate,
                              kept: String) -> some View {
        let isKept = question == kept
        return Button {
            duplicateTargets[candidate.id] = question
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: isKept ? "largecircle.fill.circle" : "circle")
                    .font(StrandFont.footnote)
                    .foregroundStyle(isKept ? StrandPalette.accent : StrandPalette.textTertiary)
                Text(verbatim: question)      // data, not a UI literal
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text("\(duplicateCounts[question] ?? 0)")
                    .font(StrandFont.number(13))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .accessibilityLabel("\(duplicateCounts[question] ?? 0) answers")
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isKept ? [.isSelected] : [])
    }

    /// Undo one merge. The rows were never touched, so this is the same three steps as a merge — the
    /// question simply reads as itself again.
    private func unmerge(_ alias: String) {
        catalog.unmerge(alias)
        finishDuplicateAction()
    }

    private func dismiss(_ candidate: JournalMerge.Candidate) {
        var pairs = dismissedPairs
        for (i, a) in candidate.questions.enumerated() {
            for b in candidate.questions.dropFirst(i + 1) { pairs.insert(JournalMerge.pairKey(a, b)) }
        }
        dismissedPairsRaw = pairs.sorted().joined(separator: "\n")
        // Gone from view now, and gone from the next derivation too: the dismissal is applied to the
        // cached reply, so re-opening does not put the same rejected group back.
        duplicateCandidates.removeAll { $0.id == candidate.id }
        duplicateTargets[candidate.id] = nil
    }

    // MARK: - The selected day

    private func loadDay() async {
        let key = dayKey
        let a = await repo.nativeJournalAnswers(day: key)
        let n = await repo.nativeJournalNumeric(day: key)
        // The day may have moved on while those were in flight (a fast pill tap); only the read that
        // still matches the shown day may paint.
        guard key == dayKey else { return }
        answers = a
        numericAnswers = n
        guard forge else { return }
        // The Forge head's extra reads: the day before (for the copy), the strip's week and the run of
        // days. All native-only and index-backed; none waits on the host's history.
        let before = JournalDayProgress.shift(key, by: -1) ?? key
        let pa = await repo.nativeJournalAnswers(day: before)
        let pn = await repo.nativeJournalNumeric(day: before)
        let today = Self.dayKey(offset: 0)
        let week = await repo.nativeJournalAnsweredByDay(from: Self.dayKey(offset: 6), to: Self.dayKey(offset: -1))
        let runFrom = JournalDayProgress.shift(today, by: -400) ?? today
        let days = await repo.nativeJournalDays(from: runFrom, to: today)
        guard key == dayKey else { return }
        previousAnswers = pa
        previousNumbers = pn
        weekAnswered = week
        answeredDays = days
    }

    // MARK: - Group block

    @ViewBuilder private func groupBlock(_ group: JournalGroup,
                                         items groupItems: [JournalCatalogItem],
                                         collapsed: Bool) -> some View {
        // Empty groups hidden outside edit mode; in edit mode all six show so items can be moved in.
        if !groupItems.isEmpty || editing {
            VStack(alignment: .leading, spacing: 8) {
                Button { toggleCollapsed(group) } label: {
                    HStack(spacing: 6) {
                        Text(group.title.uppercased())
                            .font(StrandFont.overline)
                            .tracking(StrandFont.overlineTracking)
                            .foregroundStyle(StrandPalette.textTertiary)
                        Text("\(groupItems.count)")
                            .font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textTertiary)
                        Spacer()
                        Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(group.title), \(groupItems.count) items, \(collapsed ? "collapsed" : "expanded")")

                if !collapsed {
                    ForEach(groupItems) { item in itemRow(item) }
                }
            }
        }
    }

    // MARK: - Item row

    @ViewBuilder private func itemRow(_ item: JournalCatalogItem) -> some View {
        HStack {
            Text(verbatim: item.display)   // display = rename ?? canonical; data, not a UI literal
                .font(StrandFont.body)
                .foregroundStyle(item.hidden ? StrandPalette.textTertiary : StrandPalette.textPrimary)
            Spacer()
            if editing {
                editControls(item)
            } else if item.kind.isNumeric {
                numericField(item)
            } else {
                answerPill("Yes", q: item.canonical, value: true)
                answerPill("No", q: item.canonical, value: false)
            }
        }
    }

    // MARK: - Numeric field

    private func numericField(_ item: JournalCatalogItem) -> some View {
        let current = numericAnswers[item.canonical]
        return HStack(spacing: 6) {
            stepperButton("minus", q: item.canonical, current: current)
            NumericLogField(
                value: current,
                placeholder: "—",
                onCommit: { v in commitNumeric(item.canonical, value: v) })
            .frame(width: 64)
            if let unit = item.kind.unitLabel, !unit.isEmpty {
                Text(verbatim: unit)
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
            }
            stepperButton("plus", q: item.canonical, current: current)
            if current != nil {
                Button {
                    let day = dayKey
                    numericAnswers[item.canonical] = nil
                    answers[item.canonical] = nil     // a numeric log also carries answeredYes
                    Task { await repo.clearJournalAnswer(day: day, question: item.canonical); onChanged() }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear \(item.display)")
            }
        }
    }

    private func stepperButton(_ symbol: String, q: String, current: Double?) -> some View {
        Button {
            let base = current ?? 0
            let next = max(0, symbol == "plus" ? base + 1 : base - 1)
            commitNumeric(q, value: next)
        } label: {
            Image(systemName: "\(symbol).circle")
                .font(StrandFont.body)
                .foregroundStyle(StrandPalette.textSecondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol == "plus" ? "Increase" : "Decrease")
    }

    private func commitNumeric(_ q: String, value: Double) {
        let day = dayKey
        numericAnswers[q] = value
        answers[q] = true            // #322: a numeric log stores answeredYes = true alongside the value
        Task {
            await repo.saveJournalNumeric(day: day, question: q, value: value)
            onChanged()
        }
    }

    // MARK: - Edit-mode controls

    private func editControls(_ item: JournalCatalogItem) -> some View {
        HStack(spacing: 10) {
            if item.hidden {
                pillButton("Restore", selected: false) { catalog.restore(item.canonical) }
            } else {
                Menu {
                    Button("Rename…") { startRename(item) }
                    Menu("Group") {
                        ForEach(JournalGroup.displayOrder, id: \.self) { g in
                            Button(g.title) { catalog.setGroup(item.canonical, to: g) }
                        }
                    }
                    if item.kind.isNumeric {
                        Button("Change to Yes/No") { catalog.setKind(item.canonical, to: .bool) }
                    } else {
                        Button("Change to Number") { catalog.setKind(item.canonical, to: .numeric(unitLabel: nil)) }
                    }
                    // Every merge is undoable from the question it was merged into, and the wordings
                    // are named verbatim so it is obvious which history comes back out.
                    if !item.aliases.isEmpty {
                        Menu("Separate") {
                            ForEach(item.aliases, id: \.self) { alias in
                                Button { unmerge(alias) } label: { Text(verbatim: alias) }
                            }
                        }
                    }
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(StrandFont.body)
                        .foregroundStyle(StrandPalette.textSecondary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel("Edit \(item.display)")

                removeButton(item)
            }
        }
    }

    /// Edit-mode control: delete a custom question / hide a built-in one. Tinted red to read as removal.
    private func removeButton(_ item: JournalCatalogItem) -> some View {
        Button { catalog.remove(item.canonical) } label: {
            Image(systemName: "minus.circle.fill")
                .font(StrandFont.body)
                .foregroundStyle(StrandPalette.statusCritical)
        }
        .buttonStyle(.plain)
        .help(item.custom ? "Delete this custom item" : "Hide this item")
        .accessibilityLabel(item.custom ? "Delete \(item.display)" : "Hide \(item.display)")
    }

    // MARK: - Rename sheet

    private func startRename(_ item: JournalCatalogItem) {
        renameDraft = item.displayName ?? item.canonical
        renaming = item
    }

    private func renameSheet(_ item: JournalCatalogItem) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.gap) {
            Text("Rename item").font(StrandFont.headline)
            TextField("Display name", text: $renameDraft)
                .textFieldStyle(.roundedBorder)
            Text("History stays under the original question so WHOOP imports still line up.")
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Cancel") { renaming = nil }
                    .buttonStyle(.bordered)
                Spacer()
                Button("Save") {
                    catalog.rename(item.canonical, to: renameDraft)
                    renaming = nil
                }
                .buttonStyle(.noopProminent)
            }
        }
        .padding(NoopMetrics.space4)
        .frame(minWidth: 320)
    }

    // MARK: - Add row

    private var addRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Add a custom item…", text: $customDraft)
                    .textFieldStyle(.roundedBorder)
                pillButton(customIsNumeric ? "Number" : "Yes/No", selected: customIsNumeric) {
                    customIsNumeric.toggle()
                }
                Button("Add") {
                    let t = customDraft.trimmingCharacters(in: .whitespaces)
                    guard !t.isEmpty else { return }
                    catalog.addCustom(t,
                                      kind: customIsNumeric ? .numeric(unitLabel: nil) : .bool,
                                      group: customGroup)
                    customDraft = ""
                }
                .buttonStyle(.bordered)
                .disabled(customDraft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Picker("Group", selection: $customGroup) {
                ForEach(JournalGroup.displayOrder, id: \.self) { g in
                    Text(g.title).tag(g)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .accessibilityLabel("New item group")
        }
    }

    // MARK: - Controls

    private func dayPill(_ label: LocalizedStringKey, offset: Int) -> some View {
        // The host observes `dayOffset` and re-reads that day's answers itself, so this does NOT call
        // `onChanged` — that callback means "an answer was written", and firing it here would also
        // schedule the host's derived reload for a switch that changes no history at all.
        pillButton(label, selected: dayOffset == offset) { dayOffset = offset }
    }

    /// The bounded day-picker range (#656): Tomorrow (-1) plus today and the 6 prior days, chronological
    /// oldest → newest left-to-right. Bounded on purpose — journal answers feed the correlation engine, so
    /// unbounded backfill of stale days would distort it (matches WHOOP's limited retroactive window).
    private static let journalDayOffsets: [Int] = Array((-1...6).reversed())

    /// Short pill label for a day-picker offset (daysBack; -1 = Tomorrow). "%lld days ago" is a String
    /// Catalog key, so 2–6 stay localized just like the twin "%lld nights ago" (#527/#656).
    private func journalDayLabel(_ offset: Int) -> LocalizedStringKey {
        switch offset {
        case -1: return "Tomorrow"
        case 0: return "Today"
        case 1: return "Yesterday"
        default: return "\(offset) days ago"
        }
    }

    /// Keep the selected day plus its nearest neighbours fully visible. Centring the selected pill
    /// placed a chopped historical label against the leading edge on every normal-width iPhone.
    /// Presentation-only scroll alignment; it does not change journal answers or derived analysis.
    /// Analysis migration required: no.
    private func journalLeadingOffset(for selected: Int) -> Int {
        min(6, max(1, selected + 1))
    }

    private func answerPill(_ label: LocalizedStringKey, q: String, value: Bool) -> some View {
        let selected = answers[q] == value
        return pillButton(label, selected: selected) { setAnswer(q, to: value) }
    }

    /// One yes or no. Tapping the answer already given clears it.
    private func setAnswer(_ q: String, to value: Bool) {
            let selected = answers[q] == value
            // Paint first, write second: the state this chip draws from is right here, so the tap can
            // never look ignored while the write is in flight.
            let day = dayKey
            if selected { answers[q] = nil } else { answers[q] = value }
            Task {
                // Tri-state: re-tapping the filled chip clears the answer (natural-key delete,
                // scoped to "noop-journal", imported rows can never be removed this way).
                if selected {
                    await repo.clearJournalAnswer(day: day, question: q)
                } else {
                    await repo.saveJournalAnswer(day: day, question: q, answeredYes: value)
                }
                onChanged()
            }
    }

    private func pillButton(_ label: LocalizedStringKey, selected: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(StrandFont.footnote)
                .foregroundStyle(selected ? StrandPalette.surfaceBase : StrandPalette.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(selected ? StrandPalette.restColor : StrandPalette.surfaceInset,
                            in: Capsule())
                .overlay(Capsule().stroke(selected ? StrandPalette.restColor : StrandPalette.hairline,
                                          lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// A compact numeric log field: shows the current value or a ghost placeholder, commits a Double on
/// return / focus-out. Kept small so the numeric row reads like the yes/no pills.
private struct NumericLogField: View {
    let value: Double?
    let placeholder: String
    let onCommit: (Double) -> Void

    @State private var text = ""

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.center)
            .font(StrandFont.number(15))
            .onAppear { text = value.map(Self.format) ?? "" }
            .onChangeCompat(of: value) { v in text = v.map(Self.format) ?? "" }
            .onSubmit { commit() }
        #if os(iOS)
            .keyboardType(.decimalPad)
        #endif
    }

    private func commit() {
        let cleaned = text.replacingOccurrences(of: ",", with: ".")
        if let v = Double(cleaned) { onCommit(v) }
    }

    private static func format(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}
