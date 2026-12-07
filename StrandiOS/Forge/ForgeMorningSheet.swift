#if os(iOS)
import SwiftUI
import StrandDesign
import WhoopStore

/// "Last night" as a sheet on the first open after waking, once per night: the night's span, how the wearer
/// slept in three steps, and the journal questions they chose for the morning, answered in place.
///
/// Everything it stores is journal data under the wake day, the day the journal page itself writes for today:
/// each answer through `Repository.saveJournalAnswer` / `clearJournalAnswer` (written on the tap, as on the
/// journal page), the sleep rating as the numeric journal entry `ratingQuestion` (1 rough, 2 okay, 3 rested).
/// Nothing new in the store. It does not open when the night is missing, older than `freshHours`, already shown,
/// or when the wearer turned it off (`enabledKey`, Settings › Journal).
enum ForgeMorningSheet {
    static let enabledKey = "forge.morningSheet.enabled"
    /// The local day of the last night the sheet opened for. Keyed on the day rather than the wake second: a later
    /// pass can move a night's end by minutes, and the sheet must not come back for the same morning.
    static let lastShownKey = "forge.morningSheet.lastNightDay"
    static let questionsKey = "forge.morningSheet.questions"
    /// The journal question the sleep rating is stored under.
    static let ratingQuestion = "How did you sleep?"
    /// A night that ended longer ago than this is no longer "last night" for the sheet.
    static let freshHours = 14.0
    /// The questions asked when the wearer has not chosen any: the starters about the evening before.
    static let defaultQuestions = ["Did you drink any alcohol?", "Did you take magnesium?",
                                   "Did you eat close to bedtime?", "Did you view a screen in bed?"]

    struct Night: Identifiable, Equatable {
        let start: Date
        let end: Date
        let asleepMinutes: Double
        var id: Int { Int(end.timeIntervalSince1970) }
        /// The local day the night ended on, which the once-per-night mark keys on.
        var day: String { Repository.localDayKey(end) }
    }

    /// The night to ask about now, or nil. Pure over its inputs so the gate can be tested.
    static func due(latest: Night?, now: Date, lastShownDay: String, enabled: Bool) -> Night? {
        guard enabled, let night = latest, night.asleepMinutes > 0 else { return nil }
        let age = now.timeIntervalSince(night.end)
        guard age >= 0, age <= freshHours * 3_600, night.day != lastShownDay else { return nil }
        guard Calendar.current.isDate(night.end, inSameDayAs: now) else { return nil }
        return night
    }

    static func chosenQuestions(_ raw: String) -> [String] {
        let list = raw.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        return list.isEmpty ? defaultQuestions : list
    }
}

/// Presents the sheet from the tab shell when a night is due.
struct ForgeMorningSheetHost: ViewModifier {
    @EnvironmentObject private var repo: Repository
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(ForgeMorningSheet.enabledKey) private var enabled = true
    @AppStorage(ForgeMorningSheet.lastShownKey) private var lastShownDay = ""
    @State private var presented: ForgeMorningSheet.Night?

    func body(content: Content) -> some View {
        content
            .task(id: repo.refreshSeq) { await check() }
            .onChangeCompat(of: scenePhase) { phase in
                if phase == .active { Task { await check() } }
            }
            .sheet(item: $presented) { night in
                ForgeMorningSheetView(night: night)
            }
    }

    private func check() async {
        guard presented == nil, NoopVisualStyle.skin == .forge else { return }
        // The journal's own morning sheet (`JournalMorning`, journal plan 2026-12-07) asks at the same moment;
        // while it is on, this one stays closed so a morning never opens two sheets. Which one stays is open
        // for the owner (merge of main into 13.1, 2026-12-07).
        guard !JournalMorning.isEnabled else { return }
        #if DEBUG
        let lookback = CommandLine.arguments.contains("--demo-morning-sheet") ? 30 : 2
        #else
        let lookback = 2
        #endif
        let latest = await ForgeRecentSleep.load(repo: repo, days: lookback).nights.max { $0.end < $1.end }
        let night = latest.map { ForgeMorningSheet.Night(start: $0.start, end: $0.end, asleepMinutes: $0.asleepMinutes) }
        #if DEBUG
        // `--demo-morning-sheet` opens it over the latest night whatever its age, for captures.
        if CommandLine.arguments.contains("--demo-morning-sheet"), let night {
            presented = night
            return
        }
        #endif
        guard let due = ForgeMorningSheet.due(latest: night, now: Date(), lastShownDay: lastShownDay,
                                              enabled: enabled) else { return }
        // Marked as shown when it opens: skipping counts as an answer, so it never comes back for that night.
        lastShownDay = due.day
        presented = due
    }
}

extension View {
    func forgeMorningSheetHost() -> some View { modifier(ForgeMorningSheetHost()) }
}

struct ForgeMorningSheetView: View {
    let night: ForgeMorningSheet.Night
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @StateObject private var catalog = JournalCatalogStore()
    @AppStorage(ForgeMorningSheet.questionsKey) private var questionsRaw = ""
    @State private var answers: [String: Bool] = [:]
    @State private var rating: Int?
    @State private var choosing = false

    private var day: String { Repository.localDayKey(night.end) }

    private static func clock(_ d: Date) -> String {
        d.formatted(.dateTime.hour().minute().locale(AppLanguage.activeLocale))
    }

    /// The shown catalog (starters, the wearer's own questions), yes/no only: a number has no place in a tap row.
    private var catalogItems: [JournalCatalogItem] {
        catalog.resolvedItems(imported: []).filter { !$0.hidden && !$0.kind.isNumeric }
    }

    private var chosenItems: [JournalCatalogItem] {
        let chosen = ForgeMorningSheet.chosenQuestions(questionsRaw)
        let byKey = Dictionary(catalogItems.map { ($0.canonical, $0) }, uniquingKeysWith: { a, _ in a })
        return chosen.compactMap { byKey[$0] }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                HStack {
                    Spacer()
                    Button("Skip") { dismiss() }
                        .font(.body).foregroundStyle(ForgeColor.secondary)
                }
                Text("Last night").font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(ForgeColor.text)
                span
                ratingCard
                if choosing { chooser } else {
                    ForEach(chosenItems, id: \.canonical) { row($0) }
                }
                Button {
                    withAnimation(.smooth) { choosing.toggle() }
                } label: {
                    Label(choosing ? "Done choosing" : "Choose questions", systemImage: "slider.horizontal.3")
                        .font(.body.weight(.medium)).foregroundStyle(ForgeColor.text)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 100)
        }
        .safeAreaInset(edge: .bottom) {
            Button { save() } label: {
                Text("Save").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
            }
            .buttonStyle(.borderedProminent)
            .tint(ForgeColor.restInk)
            .clipShape(Capsule())
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .background(ForgeBackground(tab: .sleep))
        .presentationDragIndicator(.visible)
        .task {
            answers = await repo.nativeJournalAnswers(day: day)
            rating = (await repo.nativeJournalNumeric(day: day))[ForgeMorningSheet.ratingQuestion].map { Int($0) }
        }
    }

    /// Fell asleep, slept for, woke: the night in one line over a bar from night to morning.
    private var span: some View {
        VStack(spacing: 14) {
            HStack {
                Label(Self.clock(night.start), systemImage: "moon.fill")
                    .foregroundStyle(StrandPalette.sleepLight)
                Spacer()
                Text(ForgeNightNeed.durationWords(Int(night.asleepMinutes.rounded())))
                    .font(.system(.title2, design: .rounded)).foregroundStyle(ForgeColor.text)
                Spacer()
                Label(Self.clock(night.end), systemImage: "sun.max.fill")
                    .labelStyle(TrailingIconLabel())
                    .foregroundStyle(StrandPalette.metricAmber)
            }
            .font(.system(.headline, design: .rounded))
            Capsule()
                .fill(LinearGradient(colors: [StrandPalette.sleepLight, StrandPalette.metricAmber],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(height: 6)
                .accessibilityHidden(true)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 18)
        .accessibilityElement(children: .combine)
    }

    private var ratingCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("How did you sleep?").font(.headline).foregroundStyle(ForgeColor.text)
            HStack(spacing: 10) {
                ratingButton(1, "Poorly", symbol: "face.dashed", tint: StrandPalette.metricAmber)
                ratingButton(2, "Okay", symbol: "circle.dotted", tint: StrandPalette.sleepLight)
                ratingButton(3, "Rested", symbol: "face.smiling", tint: StrandPalette.statusPositive)
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func ratingButton(_ value: Int, _ label: LocalizedStringKey, symbol: String, tint: Color) -> some View {
        let on = rating == value
        return Button { rating = on ? nil : value } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 30)).foregroundStyle(tint)
                Text(label).font(.subheadline.weight(.medium)).foregroundStyle(ForgeColor.text)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous)
                .fill(tint.opacity(on ? 0.28 : 0.08)))
            .overlay(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous)
                .strokeBorder(tint.opacity(on ? 0.8 : 0), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ item: JournalCatalogItem) -> some View {
        HStack(spacing: 12) {
            JournalGroupIcon(group: item.group, lit: answers[item.canonical] != false)
            Text(verbatim: item.display).font(.body.weight(.medium)).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            JournalAnswerButtons(answer: answers[item.canonical], tint: item.group.tint) { value in
                setAnswer(item.canonical, to: value)
            }
        }
        .frame(minHeight: 52)
        .forgeCard(radius: ForgeRadius.card, padding: 12)
    }

    /// Which questions the morning asks: every yes/no question of the journal, ticked on or off.
    private var chooser: some View {
        let chosen = Set(ForgeMorningSheet.chosenQuestions(questionsRaw))
        return VStack(spacing: 0) {
            ForEach(catalogItems, id: \.canonical) { item in
                Button {
                    var list = ForgeMorningSheet.chosenQuestions(questionsRaw)
                    if chosen.contains(item.canonical) { list.removeAll { $0 == item.canonical } }
                    else { list.append(item.canonical) }
                    questionsRaw = list.joined(separator: "\n")
                } label: {
                    HStack {
                        Text(verbatim: item.display).foregroundStyle(ForgeColor.text)
                        Spacer()
                        Image(systemName: chosen.contains(item.canonical) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(chosen.contains(item.canonical) ? ForgeColor.restInk : ForgeColor.tertiary)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen.contains(item.canonical) ? .isSelected : [])
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 14)
    }

    private func setAnswer(_ q: String, to value: Bool) {
        let selected = answers[q] == value
        let day = day
        if selected { answers[q] = nil } else { answers[q] = value }
        Task {
            if selected { await repo.clearJournalAnswer(day: day, question: q) }
            else { await repo.saveJournalAnswer(day: day, question: q, answeredYes: value) }
        }
    }

    private func save() {
        let day = day
        let rating = rating
        Task {
            if let rating {
                await repo.saveJournalNumeric(day: day, question: ForgeMorningSheet.ratingQuestion, value: Double(rating))
            } else {
                await repo.clearJournalAnswer(day: day, question: ForgeMorningSheet.ratingQuestion)
            }
        }
        dismiss()
    }
}

/// A label with its icon after the text, for the wake time at the right end of the span.
private struct TrailingIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) { configuration.title; configuration.icon }
    }
}
#endif
