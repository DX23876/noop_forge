#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

// The two pages that are a list of pages (usability round, 2026-12-26): "History and comparison" behind Health's row
// and "Data" behind You's. Their rows, names and order are `AppPages.list`, which Android draws too.

/// Trends, the weekly report and every measure side by side. Before, these were six rows in Health's list.
struct ForgeHistoryPage: View {
    @WatchedRepository(.refresh) private var repo: Repository
    @AppStorage(RhythmAgeFeature.defaultsKey) private var rhythmAgeEnabled = false
    @State private var dailyRhythm = false

    var body: some View {
        ForgePageList(title: AppPages.title(.history), tab: .health,
                      groups: ForgeAllIn.groups(.history, AppPages.Switches(dailyRhythm: dailyRhythm)))
            .task(id: "\(repo.refreshSeq)|\(rhythmAgeEnabled)") {
                dailyRhythm = RhythmAgeFeature.isShown(repo: repo, enabled: rhythmAgeEnabled)
            }
    }
}

/// One page for everything about the stored data. What stood in four places (Settings › Data & Backup, Settings › Data
/// sources, You › Your data and the pages under them) opens from here; the old ways lead here.
struct ForgeDataPage: View {
    @FollowsSettings("backup.checks.failedAttempts") private var followed
    var body: some View {
        ForgePageList(title: AppPages.title(.data), tab: .today, groups: ForgeAllIn.groups(.data), head: {
            // Backups that keep failing are said where the wearer looks after their data, before the rows.
            if FolderBackup.isFailing {
                ForgeInlineWarning(text: "The last backups failed", detail: "Open Backup to see why.")
            }
        }, foot: AnyView(ForgePermissionsGroup()))
    }
}

/// A page of grouped rows under the detail header, for the pages whose content is a list of pages.
struct ForgePageList<Head: View>: View {
    let title: String
    let tab: ForgeTab
    let groups: [ForgeAllInGroup]
    @ViewBuilder var head: () -> Head
    var foot = AnyView(EmptyView())
    @State private var scrolledPast = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeSpacing.cardGapTab) {
                ForgeDetailHeader(overline: nil, title: title, scrolledPast: $scrolledPast)
                head()
                ForgeAllInGroups(groups: groups)
                foot
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: tab))
        .forgeDetailBar(title: title, showsTitle: scrolledPast)
    }
}

extension ForgePageList where Head == EmptyView {
    init(title: String, tab: ForgeTab, groups: [ForgeAllInGroup]) {
        self.init(title: title, tab: tab, groups: groups, head: { EmptyView() })
    }
}

/// One line that something needs a look, on a plain card.
struct ForgeInlineWarning: View {
    let text: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(StrandPalette.statusWarningForeground)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(text).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            Spacer(minLength: 0)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 12)
        .accessibilityElement(children: .combine)
    }
}

/// The live readings at the head of the heart rate page (usability round, 2026-12-26): the day and this moment in one
/// place. A small leaf, because it redraws with every beat.
struct ForgeLiveNowRow: View {
    @EnvironmentObject private var live: LiveState

    var body: some View {
        NavigationLink { MoreDestination.live.destination } label: {
            ForgeGroup {
                ForgeRow(systemImage: "waveform.path.ecg", tint: MenuTopic.heart.role.color, title: AppPages.title(.live),
                         subtitle: live.heartRate.map { "\($0) " + String(localized: "bpm") }, compact: true, menuRole: MenuTopic.heart.role)
            }
        }
        .buttonStyle(.plain)
    }
}
#endif
