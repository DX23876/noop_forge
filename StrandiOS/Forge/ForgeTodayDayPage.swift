#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import WhoopStore

// Yesterday and the days before, from Today's header (tester report 2026-12-24: the date opened the timeline and nothing
// led to an earlier day). Android turns Today itself to the day (`ForgeToday.kt`); here a past day is a page of its own,
// with its three scores, what was measured and its workouts. Analysis migration required: no (stored values, read only).

private struct ForgeOpenKey: EnvironmentKey {
    static let defaultValue: ((any Hashable & Codable) -> Void)? = nil
}

extension EnvironmentValues {
    /// Pushes a page on the tab's stack (a `ForgeRoute`, `TabRoute` or `MoreDestination`), for an action that is not a
    /// link (a picked day, a swipe). A closure never compares equal, so only small views read it.
    var forgeOpen: ((any Hashable & Codable) -> Void)? {
        get { self[ForgeOpenKey.self] }
        set { self[ForgeOpenKey.self] = newValue }
    }
}

/// The calendar days beside a day key.
enum ForgeDayStep {
    static func shifted(_ day: String, by days: Int) -> String {
        guard let date = StoreReader.localDay(fromKey: day),
              let moved = Calendar.current.date(byAdding: .day, value: days, to: date) else { return day }
        return Repository.localDayKey(moved)
    }
}

/// Today's date in the header: the arrow or a swipe to the right goes to yesterday, a tap opens the calendar.
struct ForgeTodayDate: View {
    let text: String

    @EnvironmentObject private var repo: Repository
    @Environment(\.forgeOpen) private var open
    @State private var picking = false
    @State private var firstDay: String?

    var body: some View {
        let today = Repository.logicalDayKey(Date())
        let yesterday = ForgeDayStep.shifted(today, by: -1)
        HStack(spacing: 0) {
            NavigationLink(value: ForgeRoute.day(yesterday)) {
                Image(systemName: "chevron.left").font(.system(.footnote, weight: .semibold))
                    .frame(width: 32, height: 36, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: ScoreDayText.previous))
            Button { picking = true } label: {
                HStack(spacing: 4) {
                    Text(verbatim: text).font(ForgeFont.roundedText(.footnote, .medium)).lineLimit(1)
                    Image(systemName: "calendar").font(.system(.caption2, weight: .semibold)).accessibilityHidden(true)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: ScoreDayText.pick))
            .accessibilityValue(Text(verbatim: text))
        }
        .foregroundStyle(ForgeColor.text.opacity(0.75))
        // Beside the page's scroll, never instead of it: a drag up that starts on the date still scrolls Today.
        .simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { drag in
            guard !ChartReader.isHeld, drag.translation.width > 40, abs(drag.translation.height) < drag.translation.width else { return }
            open?(ForgeRoute.day(yesterday))
        })
        .task(id: picking) {
            guard picking, firstDay == nil else { return }
            firstDay = await repo.scoreDayNavigation(.charge, day: nil)?.firstDay
        }
        .sheet(isPresented: $picking) {
            ForgeDayPickerSheet(day: today, firstDay: firstDay ?? "2000-01-01") { day in
                if day < today { open?(ForgeRoute.day(day)) }
            }
        }
    }
}

/// The title over Today's timeline; "Show all" opens the whole day. Its own view, since `forgeOpen` never compares equal.
struct ForgeTimelineTitle: View {
    @Environment(\.forgeOpen) private var open

    var body: some View {
        ForgeSectionTitle(title: "Timeline", action: (label: "Show all", run: { open?(ForgeRoute.day(Repository.logicalDayKey(Date()))) }))
    }
}

/// One day, today included: the week to turn it, then the day along its line (`ForgeDayTrailView`), then its three scores
/// and what was measured. The rings stay on Today; the arrows, the week and a swipe turn the page in place.
struct ForgeTodayDayPage: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.forgeOpen) private var open
    @AppStorage(UnitPrefs.effortScaleKey) private var effortScaleRaw = EffortScale.hundred.rawValue
    @StateObject private var trail = ForgeDayTrailModel()
    @StateObject private var undo = ForgeUndoQueue()
    @ObservedObject private var moments = MarkedMomentsModel.shared
    @ObservedObject private var plans = CoachPlanStore.shared
    @State private var day: String
    @State private var read: DayRead?
    @State private var firstDay: String?
    @State private var scrolledPast = false
    @State private var logging: LogMoment?
    @State private var opened: DayPage.Entry?
    @State private var planning: ForgeDayPlanSheet.Target?
    /// Counts what was changed here, so the page reads again.
    @State private var changes = 0
    @State private var ticks = 0

    private struct LogMoment: Identifiable {
        let at: Date
        var id: Date { at }
    }

    private struct DayRead {
        let day: String
        let scores: [ScoreDay.Kind: ScoreDay]
        let steps: Double?
    }

    init(day: String) { _day = State(initialValue: day) }

    private var scale: EffortScale { UnitPrefs.resolveEffortScale(effortScaleRaw) }
    /// The day on screen once it is read; an arrow never leaves the last day's figures under the new date.
    private var shown: DayRead? { read?.day == day ? read : nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // The date is the page's headline; its name stands in the bar.
                ForgeScoreDayBar(control: control)
                    .frame(maxWidth: .infinity)
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < 0 } action: { scrolledPast = $0 }
                if !trail.week.isEmpty { ForgeDayWeek(days: trail.week, selected: day) { day = $0 } }
                if let line = trail.read, line.day == day {
                    ForgeDayTrailView(read: line, hidden: trail.hidden, onEntry: { entry in
                                          if let plan = line.plans[entry.id] { planning = .plan(plan) } else { opened = entry }
                                      }, onFree: { logging = LogMoment(at: $0) }, onPlan: { planning = .new($0) },
                                      onTick: { entry in Task { if await trail.tick(entry, repo: repo) { changes += 1; ticks += 1 } } })
                    if !line.comingUp.isEmpty { ForgeDayComingUp(plans: line.comingUp) { planning = .plan($0) } }
                } else {
                    LoadingBar(width: 240, height: 12)
                }
                if let shown {
                    let rows = measured(shown)
                    if !rows.isEmpty { card(rows) }
                }
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .forgeDemoScrollAnchor()
        .background(ForgeBackground(tab: .today))
        .forgeDetailBar(title: scrolledPast ? ForgeScoreDayBar.title(day) : String(localized: "Your day"), showsTitle: true)
        .forgeUndoBar(undo)
        .task(id: "\(day)|\(repo.refreshSeq)") { await load(day) }
        .task(id: "\(day)|\(repo.refreshSeq)|\(repo.hydrationSeq)|\(moments.revision)|\(plans.proposals.count)|\(changes)") {
            await trail.load(day, repo: repo, profile: profile, scale: scale)
            // Now moves on while the page is open.
            while day == Repository.logicalDayKey(Date()), !Task.isCancelled {
                try? await Task.sleep(for: .seconds(120))
                guard !Task.isCancelled else { return }
                await trail.load(day, repo: repo, profile: profile, scale: scale)
            }
        }
        .task(id: "\(day)|\(repo.refreshSeq)") { await trail.loadWeek(day, repo: repo, profile: profile) }
        .simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { drag in
            // Not from the edge, where the same movement goes back.
            guard drag.startLocation.x > 40, abs(drag.translation.width) > 70, abs(drag.translation.height) < abs(drag.translation.width) / 2 else { return }
            let next = ForgeDayStep.shifted(day, by: drag.translation.width > 0 ? -1 : 1)
            if next <= Repository.logicalDayKey(Date()) { day = next }
        })
        .sheet(item: $logging, onDismiss: { changes += 1 }) { moment in
            ForgeDayLogSheet(at: moment.at, earliest: Date(timeIntervalSince1970: TimeInterval(trail.read?.from ?? 0)))
        }
        .sheet(item: $opened) { entry in
            if let line = trail.read {
                ForgeDayEntrySheet(entry: entry, read: line, model: trail, undo: undo, onChanged: { changes += 1 },
                                   onOpen: route(entry, in: line).map { route in { open?(route) } })
            }
        }
        .sheet(item: $planning) { target in
            ForgeDayPlanSheet(target: target, onChanged: { changes += 1 }, onTraining: { open?(ForgeRoute.weekPlan) })
        }
        .strandHaptic(.selection, trigger: day)
        .strandHaptic(.success, trigger: ticks)
    }

    /// Every calendar day, not only the scored ones: a day without a night still has steps and workouts.
    private var control: ForgeScoreDayControl {
        let today = Repository.logicalDayKey(Date())
        let before = ForgeDayStep.shifted(day, by: -1)
        let navigation = ScoreDayNavigation(day: day, today: today,
                                            scored: [before, ForgeDayStep.shifted(day, by: 1)]
                                                .filter { key in firstDay.map { key >= $0 } ?? true },
                                            firstDay: firstDay)
        return ForgeScoreDayControl(title: ForgeScoreDayBar.title(day), day: day, navigation: navigation) { picked in
            day = min(picked, today)
        }
    }

    private func load(_ day: String) async {
        var scores: [ScoreDay.Kind: ScoreDay] = [:]
        for kind in ScoreDay.Kind.allCases { scores[kind] = await repo.scoreDay(kind, day: day) }
        let steps = await repo.steps(on: day)
        if firstDay == nil { firstDay = await repo.scoreDayNavigation(.charge, day: day)?.firstDay }
        guard !Task.isCancelled else { return }
        read = DayRead(day: day, scores: scores, steps: steps)
    }

    /// Where an entry has a page of its own.
    private func route(_ entry: DayPage.Entry, in line: ForgeDayTrailModel.Read) -> (any Hashable & Codable)? {
        switch entry.kind {
        case .workout: return entry.refs.first.flatMap { line.workouts[$0] }.map { ForgeRoute.workout(startTs: $0.startTs, sport: $0.sport) }
        case .night, .nap: return ForgeRoute.scoreDay(.rest, day: day)
        case .meal: return ForgeRoute.food
        case .planned: return ForgeRoute.weekPlan
        case .drinks: return TabRoute.hydration
        case .weight: return TabRoute.weight
        case .ecg: return MoreDestination.ecg
        case .caffeine, .fast, .moment, .bedtime, .plan: return nil
        }
    }

    // MARK: What was measured

    private struct Reading {
        let label: String
        let value: String
        var detail: String?
        /// The page behind it.
        var route: ForgeRoute?
    }

    private func measured(_ read: DayRead) -> [Reading] {
        let row = read.scores[.charge]?.row
        func number(_ v: Double, _ digits: Int) -> String {
            v.formatted(.number.precision(.fractionLength(digits)).locale(AppLanguage.activeLocale))
        }
        var rows: [Reading] = [ScoreDay.Kind.charge, .effort, .rest].compactMap { kind in
            guard let score = read.scores[kind]?.score else { return nil }
            let text = kind == .effort ? number(UnitFormatter.effortValue(score, scale: scale), scale == .whoop ? 1 : 0) : number(score, 0)
            return Reading(label: ForgeDayRing.name(kind), value: text, route: .scoreDay(kind, day: read.day))
        }
        // The line above says how long the night was; here only when no score stands for it.
        if read.scores[.rest]?.score == nil, let night = read.scores[.rest]?.night {
            func clock(_ ts: Int) -> String {
                Date(timeIntervalSince1970: TimeInterval(ts)).formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))
            }
            rows.append(Reading(label: String(localized: "Sleep"), value: DurationText.words(night.asleepMin),
                                detail: String(localized: "\(clock(night.onsetTs)) to \(clock(night.wakeTs))")))
        }
        if let v = row?.avgHrv { rows.append(Reading(label: String(localized: "Heart rate variability"), value: "\(number(v, 0)) ms")) }
        if let v = row?.restingHr { rows.append(Reading(label: String(localized: "Resting heart rate"), value: "\(v) bpm")) }
        if let v = row?.respRateBpm {
            rows.append(Reading(label: String(localized: "Breathing rate"),
                                value: "\(number(v, 1)) \(String(localized: "breaths/min"))"))
        }
        if let v = read.steps { rows.append(Reading(label: String(localized: "Steps"), value: number(v, 0))) }
        return rows
    }

    private func card(_ rows: [Reading]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { hairline }
                if let route = row.route {
                    NavigationLink(value: route) { line(row) }.buttonStyle(.plain)
                } else {
                    line(row)
                }
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func line(_ row: Reading) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: row.label).font(ForgeFont.text(.callout)).foregroundStyle(ForgeColor.secondary)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(verbatim: row.value).font(ForgeFont.figure(17)).foregroundStyle(ForgeColor.text)
                if let detail = row.detail {
                    Text(verbatim: detail).font(ForgeFont.text(.footnote)).foregroundStyle(ForgeColor.secondary)
                }
            }
            .multilineTextAlignment(.trailing)
            if row.route != nil {
                Image(systemName: "chevron.right").font(.system(.caption, weight: .semibold)).foregroundStyle(ForgeColor.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var hairline: some View { Rectangle().fill(ForgeColor.separator).frame(height: 0.5) }
}
#endif
