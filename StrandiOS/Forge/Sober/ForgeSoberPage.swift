#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore

/// The sober counter: what somebody leaves out or has less of, the days it holds, what came up on the way and what
/// followed. Opens behind the lock (`ForgeSwitchedPage`). The coach never gets any of it, no notification speaks of it and
/// neither do the search, Siri or the watch.
///
/// The order is the order of need: whoever opens this page in a bad moment finds "I have an urge" first. Nothing here is
/// good or bad: no red, no green, no praise.
///
/// Analysis migration required: no.
struct ForgeSoberPage: View {
    @FollowsSettings private var followed
    @EnvironmentObject private var repo: Repository
    @StateObject private var model = SoberPageModel()
    @State private var sheet: SoberSheet?
    @State private var problem: String?
    @State private var asksEnd = false
    @State private var asksDelete = false
    @State private var working = false

    var body: some View {
        ForgePlainPage(title: AppPages.title(.sober), tab: .health, refresh: { await model.read(repo) }) {
            switch model.state {
            case .loading: ForgeStateLine(.loading(lines: 3)).forgeCard(radius: ForgeRadius.card, padding: 16)
            case .failed: ForgeStateLine(.failed { Task { await model.read(repo) } }).forgeCard(radius: ForgeRadius.card, padding: 16)
            case .ready: if let counter = model.shown { counted(counter) } else { choices }
            }
            Text("Your coach never sees this page. A backup holds it, an export only if you say so.")
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .task { await model.read(repo) }
        .sheet(item: $sheet) { sheet in SoberSheetView(sheet: sheet, model: model).environmentObject(repo) }
    }

    // MARK: Nothing counted yet

    @ViewBuilder private var choices: some View {
        ForgePagePhoto(name: "msg_counter_boat")
        Text("Count the days without something, or have a little less of it. You choose what, and only you see it.")
            .font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
            .fixedSize(horizontal: false, vertical: true)
        SoberKindList(taken: []) { sheet = .start($0) }
    }

    // MARK: A counter

    @ViewBuilder private func counted(_ counter: SoberPageModel.Counter) -> some View {
        if model.counters.count > 1 {
            ForgeFlowLayout(spacing: 8) {
                ForEach(model.counters) { c in
                    ForgeChoiceChip(title: c.title, isOn: c.id == counter.id) { withAnimation(.snappy) { model.chosen = c.id } }
                }
            }
        }
        if let problem {
            Label { Text(verbatim: problem) } icon: { Image(systemName: "exclamationmark.triangle") }
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
        }
        head(counter)
        if let noted = model.noted, noted.counterId == counter.id { SoberNotedCard(noted: noted) { run { await model.undoRelapse(counter.id, repo) } } }
        SoberLookBackCards(counter: counter, nights: model.nights[counter.id])
        SoberHistoryCards(counter: counter) { sheet = .urge(counter.id, $0) } remove: { entry in run { await model.remove(counter.id, entry: entry, repo) } }
        actions(counter)
    }

    private func head(_ counter: SoberPageModel.Counter) -> some View {
        let s = counter.status
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: counter.title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                Text.forgeFigure(s.less.map { SoberText.week($0).words } ?? SoberText.counted(s).words, 38).foregroundStyle(ForgeColor.text)
                Text(verbatim: standing(s)).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if s.state == .counting { SoberPath(milestones: SoberCounter.path(s.milestones)) }
            if let facts = along(s) {
                Text(verbatim: facts).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if s.state == .counting {
                ForgeCardButtons(first: String(localized: "I have an urge"),
                                 second: s.goal == .less ? String(localized: "I had some") : String(localized: "It happened after all"),
                                 busy: working, onFirst: { sheet = .urge(counter.id, nil) },
                                 onSecond: { sheet = s.goal == .less ? .use(counter.id) : .relapse(counter.id) })
            } else {
                // An urge is worth a note whether or not the counter runs, but an ended one asks for nothing.
                ForgeCardButtons(first: String(localized: "Go on counting"), second: s.state == .paused ? String(localized: "I have an urge") : nil,
                                 busy: working, onFirst: { sheet = .resume(counter.id) }, onSecond: { sheet = .urge(counter.id, nil) })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    /// Since when it runs, or that it rests.
    private func standing(_ s: SoberCounter.Status) -> String {
        switch s.state {
        case .counting: return s.less.flatMap(SoberText.weekLeft)?.words ?? String(localized: "Since \(SoberFormat.moment(s.since))")
        case .paused: return String(localized: "Paused")
        case .ended: return String(localized: "Ended")
        }
    }

    /// The longest stretch, all days together, and what was not spent: only what there is.
    private func along(_ s: SoberCounter.Status) -> String? {
        var lines: [String] = []
        if s.goal == .none, s.relapses > 0 || s.longestDays > s.days {
            lines.append(s.isLongestNow ? String(localized: "Your longest so far.")
                         : String(localized: "Your longest: \(SoberText.length(days: s.longestDays).words)"))
            lines.append(String(localized: "All together: \(SoberText.length(days: s.totalDays).words)"))
        }
        if let money = s.saved?.money, money > 0 { lines.append(String(localized: "About \(SoberFormat.money(money, s.saved?.currency)) not spent")) }
        if let minutes = s.saved?.minutes, minutes > 0 {
            lines.append(String(localized: "About \(FastingTimer.durationText(seconds: Int(minutes * 60))) of time back"))
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    // MARK: What can be changed

    private func actions(_ counter: SoberPageModel.Counter) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ForgeGroup {
                if counter.status.state == .counting {
                    row("calendar", "Change the start") { sheet = .since(counter.id) }
                    ForgeRowDivider(inset: 56)
                }
                row("slider.horizontal.3", "Money, time and amounts") { sheet = .edit(counter.id) }
                if counter.status.state == .counting {
                    ForgeRowDivider(inset: 56)
                    row("pause", "Pause") { run { await model.pause(counter.id, repo) } }
                }
                if counter.status.state != .ended {
                    ForgeRowDivider(inset: 56)
                    row("flag", "End this counter") { asksEnd = true }
                }
                ForgeRowDivider(inset: 56)
                row("plus", "Count something else") { sheet = .choose }
                ForgeRowDivider(inset: 56)
                row("trash", "Delete this counter", tint: ForgeColor.destructive) { asksDelete = true }
            }
        }
        .alert("End this counter?", isPresented: $asksEnd) {
            Button("End") { run { await model.end(counter.id, repo) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Everything you logged stays here and you can go on later.") }
        .alert("Delete this counter?", isPresented: $asksDelete) {
            Button("Delete", role: .destructive) { run { await model.delete(counter.id, repo) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Its days, urges and notes are gone for good. This cannot be undone.") }
    }

    private func row(_ symbol: String, _ title: LocalizedStringKey, tint: Color = ForgeColor.text, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(ForgeFont.rowLabel).foregroundStyle(tint).frame(width: 28).accessibilityHidden(true)
                Text(title).font(ForgeFont.rowLabel).foregroundStyle(tint).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(working)
    }

    private func run(_ work: @escaping () async -> SoberPageModel.Outcome) {
        guard !working else { return }
        working = true
        Task {
            problem = await work().text
            working = false
        }
    }
}

/// The way so far as stones on a line: the ones behind are filled, the next ones are outlined with their name.
struct SoberPath: View {
    let milestones: [SoberCounter.Milestone]
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if size.isAccessibilitySize {
            // Five names side by side do not fit any more; the next one is the one that matters.
            if let next { Text("Next: \(SoberText.milestone(next).words)").font(ForgeFont.body).foregroundStyle(ForgeColor.text) }
        } else {
            HStack(alignment: .top, spacing: 0) {
                ForEach(milestones) { m in
                    let behind = m.reached && m.inThisStretch
                    VStack(spacing: 6) {
                        ZStack {
                            HStack(spacing: 0) {
                                line(m.id == milestones.first?.id ? .clear : behind ? ForgeColor.accent : ForgeColor.separator)
                                line(m.id == milestones.last?.id ? .clear : behind && m.id != lastBehind?.id ? ForgeColor.accent : ForgeColor.separator)
                            }
                            Circle().fill(behind ? ForgeColor.accent : ForgeColor.fill).frame(width: 14, height: 14)
                                .overlay(Circle().strokeBorder(behind ? ForgeColor.accent : ForgeColor.tertiary, lineWidth: 1.5))
                        }
                        Text(verbatim: SoberText.milestone(m).words)
                            .font(ForgeFont.axis).foregroundStyle(m.id == next?.id ? ForgeColor.text : ForgeColor.secondary)
                            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(next.map { Text("Next: \(SoberText.milestone($0).words)") } ?? Text(verbatim: ""))
        }
    }

    private var next: SoberCounter.Milestone? { milestones.first { !($0.reached && $0.inThisStretch) } }
    private var lastBehind: SoberCounter.Milestone? { milestones.last { $0.reached && $0.inThisStretch } }
    private func line(_ color: Color) -> some View { Rectangle().fill(color).frame(height: 2) }
}

/// Said right after a relapse: the core's sentence, the way back, and for alcohol the notice once more.
private struct SoberNotedCard: View {
    let noted: SoberPageModel.Noted
    let undo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: noted.text).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            if let notice = noted.notice { SoberNoticeText(notice: notice) }
            Button(action: undo) {
                Text("Undo").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}

/// A notice inside a card, word for word from the core, with its source.
struct SoberNoticeText: View {
    let notice: SoberSafety.Notice

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: notice.title.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            ForEach(notice.body, id: \.id) { line in
                Text(verbatim: line.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(notice.sources, id: \.url) { source in
                if let url = URL(string: source.url) { ForgeSourceLine(name: source.name, url: url) }
            }
        }
    }
}

/// What can be counted. One that runs already is left out; an own name can be added as often as wanted.
struct SoberKindList: View {
    let taken: Set<SoberKind>
    let choose: (SoberKind) -> Void

    var body: some View {
        ForgeGroup {
            let kinds = SoberKind.allCases.filter { $0 == .custom || !taken.contains($0) }
            ForEach(kinds, id: \.self) { kind in
                Button { choose(kind) } label: {
                    HStack(spacing: 12) {
                        Text(verbatim: kind == .custom ? String(localized: "Something else") : SoberText.name(kind).words)
                            .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if kind != kinds.last { ForgeRowDivider(inset: 16) }
            }
        }
    }
}

/// Dates and money as this phone writes them.
enum SoberFormat {
    static func date(_ ts: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(ts)) }

    static func moment(_ ts: Int) -> String { day(ts, .wide) + ", " + AppClock.hourMinuteFormatter().string(from: date(ts)) }

    static func day(_ ts: Int, _ month: Date.FormatStyle.Symbol.Month = .abbreviated) -> String {
        let date = date(ts)
        let day = Date.FormatStyle.dateTime.day().month(month)
        let sameYear = Calendar.current.isDate(date, equalTo: Date(), toGranularity: .year)
        return date.formatted((sameYear ? day : day.year()).locale(AppLanguage.activeLocale))
    }

    static func hour(_ hour: Int) -> String {
        guard let date = Calendar.current.date(bySettingHour: hour % 24, minute: 0, second: 0, of: Date()) else { return "" }
        return AppClock.hourMinuteFormatter().string(from: date)
    }

    static func money(_ amount: Double, _ currency: String?) -> String {
        amount.formatted(.currency(code: currency ?? here).precision(.fractionLength(0)).locale(AppLanguage.activeLocale))
    }

    /// The currency of the phone's region, for an amount the wearer is about to enter.
    static var here: String { Locale.current.currency?.identifier ?? "EUR" }
}
#endif
