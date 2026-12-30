#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import WhoopStore

// MARK: - Cards of other pages on Today
//
// The wearer can put a card of Training, Nutrition, Sleep or Health on Today. It is the page's own view on the page's own
// read, never a copy, so the two can never say different things. A card reads only while it is placed: nobody pays for
// one they did not choose.

/// A card of another page, stored as the widget's `key`. Android's twin is `PageCard` (`ForgePageCards.kt`);
/// `Tools/test_today_tile_gallery.py` holds the two lists against each other.
enum ForgePageCard: String, CaseIterable, Identifiable {
    case enough = "training.enough", muscles = "training.muscles"
    case nutrients = "food.nutrients", fasting = "food.fasting"
    case balance = "sleep.balance", bedtime = "sleep.bedtime", freeDays = "sleep.freeDays"
    case week = "health.week"
    /// Offered only while their switch is on (`ExtraFeatures`); switched off they stay stored and are not drawn.
    case forgecore = "today.forgecore", sober = "today.sober"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .enough: return TrainingGuidanceText.enoughTitle
        case .muscles: return String(localized: "Muscles")
        case .nutrients: return String(localized: "Nutrients")
        case .fasting: return String(localized: "Fasting timer")
        case .balance: return String(localized: "Sleep balance")
        case .bedtime: return String(localized: "Steady bedtime")
        case .freeDays: return FreeDaySleepText.title
        case .week: return String(localized: "Trends")
        case .forgecore: return AppPages.title(.forgecore)
        case .sober: return AppPages.title(.sober)
        }
    }

    var gallerySubtitle: String {
        switch self {
        case .enough: return String(localized: "Wide · active minutes and strength days")
        case .muscles: return String(localized: "Wide · what each muscle has done")
        case .nutrients: return String(localized: "Wide · your pinned nutrients today")
        case .fasting: return String(localized: "Wide · start and end a fast")
        case .balance: return String(localized: "Wide · hours slept against your need")
        case .bedtime: return String(localized: "Wide · how steady your bedtime is")
        case .freeDays: return String(localized: "Wide · your nights before free days")
        case .week: return String(localized: "Wide · Charge, Effort and Rest as rings")
        case .forgecore: return String(localized: "Wide · how much is left of today")
        case .sober: return String(localized: "Wide · the days you count, without names while it is locked")
        }
    }

    /// Whether the matter behind the card is on for this wearer.
    func isOn(forgecore: Bool, sober: Bool) -> Bool {
        switch self {
        // It has its own place under the rings now; a card somebody placed among the tiles would say it twice.
        case .forgecore: return false
        case .sober: return PageReady.sober && sober
        default: return true
        }
    }
}

/// One of those cards as Today draws it. A key of a newer build draws nothing.
struct ForgePageCardView: View {
    let key: String?

    var body: some View {
        switch key.flatMap(ForgePageCard.init(rawValue:)) {
        case .enough: ForgeEnoughOnToday()
        case .muscles: ForgeMusclesOnToday()
        case .nutrients: ForgeNutrientsOnToday()
        case .fasting: FoodFastingCard(fasting: ForgeFastingModel.shared, undo: nil)
        case .balance: ForgeSleepBalanceOnToday()
        case .bedtime: ForgeBedtimeRegularityCard()
        case .freeDays: ForgeFreeDaySleepCard(placed: true)
        case .week: ForgeWeekInRingsCard()
        case .forgecore: ForgecoreOnToday()
        case .sober: ForgeSoberOnToday()
        case nil: EmptyView()
        }
    }
}

/// A card's place while its page's read is still out, or its one line while there is nothing to show yet.
private struct PageCardWaiting: View {
    let title: String
    /// nil while the read is out.
    let text: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
            if let text {
                Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForgeLinesLoading()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .accessibilityElement(children: .combine)
    }
}

/// The private counter. With the lock on it says "Your counter" and how long, never what: others look at Today too.
private struct ForgeSoberOnToday: View {
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var lock = PrivateLock.shared
    @StateObject private var model = SoberPageModel()

    var body: some View {
        let tile = SoberText.tile(model.counters.map(\.status), privacyLock: lock.locked.contains(.sober))
        ForgeWidgetCard(title: tile.title?.words ?? ForgePageCard.sober.title, symbol: "leaf", open: .page(.sober)) {
            switch model.state {
            case .loading: ForgeLinesLoading(lines: 1)
            case .failed: said(String(localized: "This could not be read."))
            case .ready:
                ForEach(tile.rows) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text.forgeFigure(row.figure.words, 26).foregroundStyle(ForgeColor.text)
                        if let name = row.name { said(name.words) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if let note = tile.note { said(note.words) }
            }
        }
        // The page writes without a counter of its own to follow, so the card reads whenever it comes back into sight.
        .onAppear { Task { await model.read(repo) } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in Task { await model.read(repo) } }
    }

    private func said(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// Training's "Enough this week?".
private struct ForgeEnoughOnToday: View {
    @WatchedRepository(.guidance) private var repo: Repository

    var body: some View {
        Group {
            if let shown = repo.trainingGuidance {
                if shown.thisWeek != nil {
                    ForgeEnoughWeekCard(guidance: shown)
                } else {
                    PageCardWaiting(title: ForgePageCard.enough.title,
                                    text: String(localized: "Workouts you record or import appear here."))
                }
            } else {
                PageCardWaiting(title: ForgePageCard.enough.title, text: nil)
            }
        }
        .taskEvenWhileEmpty { if repo.trainingGuidance == nil { await repo.refreshTrainingGuidance() } }
    }
}

/// Training's muscles, on the same 120 days of strength history the tab reads and keeps.
private struct ForgeMusclesOnToday: View {
    @WatchedRepository(.data(.strength)) private var repo: Repository
    @State private var history: ResolvedStrengthHistory? = ForgeLastValues.value(ForgeLastValues.dayKey("training.muscles"))

    var body: some View {
        Group {
            if let history {
                ForgeWidgetCard(title: ForgePageCard.muscles.title, symbol: "figure.strengthtraining.traditional",
                                tint: ForgeColor.trainingAccent, open: .page(.muscles), bodyOpens: false) {
                    MuscleAnalyticsSurface(history: history, compact: true, mode: .balance)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                PageCardWaiting(title: ForgePageCard.muscles.title, text: nil)
            }
        }
        .task(id: repo.reloadKey(.strength)) {
            let read = await repo.resolvedStrengthHistory(days: 120)
            guard !Task.isCancelled else { return }
            history = read
            ForgeLastValues.keep(read, ForgeLastValues.dayKey("training.muscles"))
        }
    }
}

/// Nutrition's pinned nutrients for today.
private struct ForgeNutrientsOnToday: View {
    @WatchedRepository(.refresh, .data(.food), .data(.profile)) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @State private var day: FoodNutrientReport.Report? = ForgeLastValues.value(ForgeLastValues.dayKey("food.nutrients"))
    @State private var logged = true
    @AppStorage(FoodTargets.Keys.pinned) private var pinnedRaw: String?

    var body: some View {
        ForgeWidgetCard(title: ForgePageCard.nutrients.title, symbol: "leaf.fill", tint: ForgeColor.food, open: .page(.nutrients)) {
            if !logged {
                Text("Nothing logged today").font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            } else if let day {
                ForEach(FoodTargets.pinned(from: pinnedRaw), id: \.self) { nutrient in
                    FoodPinnedRow(nutrient: nutrient, row: day.rows.first { $0.nutrient == nutrient })
                }
            } else {
                ForgeLinesLoading(lines: 3)
            }
        }
        .task(id: repo.reloadKey(.food, .profile)) { await load() }
    }

    private func load() async {
        guard let store = await repo.storeHandle() else { return }
        let today = Repository.logicalDayKey(Date())
        let entries = await FoodLog.named((try? await store.foodLogEntries(from: today, to: today)) ?? [])
        let goal = entries.isEmpty ? nil : await ForgeNutritionReading.load(repo: repo, profile: profile)?.goalKcal
        guard !Task.isCancelled else { return }
        logged = !entries.isEmpty
        let person = Repository.analyticsProfile(profile)
        let references = FoodReference.values(profileSex: person.sex, age: Int(person.age), weightKg: person.weightKg,
                                              heightCm: person.heightCm, energyKcal: goal)
        let report = FoodNutrientReport.report(entries: entries, from: today, to: today, references: references)
        day = report
        ForgeLastValues.keep(report, ForgeLastValues.dayKey("food.nutrients"))
    }
}

/// Sleep's balance: the one ledger of the shared sleep presentation, and the way to its page.
struct ForgeSleepBalanceCard: View {
    let model: SleepModel
    let presentation: SleepPresentation

    var body: some View {
        // The balance opens its own page: the running estimate over a chosen span and what it says.
        NavigationLink {
            ForgeSleepDebtView(groups: presentation.groups, habitualMidsleepSec: presentation.habitualMidsleepSec,
                               napMinByDay: model.napSleepMinByDay)
        } label: {
            SleepDebtLedgerCard(model: model, bare: true)
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "chevron.right")
                        .font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.tertiary)
                        .accessibilityHidden(true)
                }
                .forgeCard(radius: ForgeRadius.card, padding: 16)
                .contentShape(Rectangle())
        }
        .buttonStyle(LiquidPressStyle())
        .accessibilityHint(Text("Opens your sleep debt over time"))
    }
}

private struct ForgeSleepBalanceOnToday: View {
    @WatchedRepository(.sleepPages) private var repo: Repository
    @Environment(\.sleepPresentationStore) private var sceneSleepStore
    @State private var read: SleepPresentation?
    @State private var readDone = false

    private var sleepStore: SleepPresentationStore { sceneSleepStore ?? repo.sleepPresentation }

    var body: some View {
        Group {
            if let presentation = read ?? sleepStore.peekPresentation(repo: repo), let model = presentation.model {
                ForgeSleepBalanceCard(model: model, presentation: presentation)
            } else {
                PageCardWaiting(title: ForgePageCard.balance.title,
                                text: readDone && repo.loaded
                                    ? String(localized: "No nights with sleep data yet. Your ledger fills in as you wear the strap to bed.")
                                    : nil)
            }
        }
        .task(id: repo.refreshSeq) {
            let revision = SleepPresentationRevision(repo: repo)
            if let p = try? await sleepStore.presentation(repo: repo, revision: revision), !Task.isCancelled { read = p }
            readDone = true
        }
    }
}
#endif
