#if os(iOS)
import SwiftUI
import UIKit
import StrandCore
import StrandDesign

/// Pushes inside the "You" sheet that are neither a `MoreDestination` nor a Settings route.
enum ForgeYouRoute: Hashable {
    case settings
}

/// The page behind the header's person (usability round, 2026-12-26): the profile, journal and goals as the head, then
/// achievements, the strap, the stored data, what the app learned and help, as the rows both phones share
/// (`AppPages.list(.you)`). The gear at the top right opens Settings.
struct ForgeYouView: View {
    @EnvironmentObject private var profile: ProfileStore
    @WatchedRepository(.refresh) private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTab) private var tab
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = NoopVisualStyle.ForgeColorProfile.colorful.rawValue

    /// Nutrition leads the rows here while another page has its place in the tab bar.
    @AppStorage(AppTabs.storageKey) private var freeTabRaw = ""
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachOn = false
    /// Whether Extras has the cycle to offer.
    @AppStorage(AppModel.cycleAwarenessKey) private var cycleEnabled = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.space6) {
                VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                    head
                    ForgeYouGroundFacts()
                }
                LargeTextRow(spacing: NoopMetrics.space3, stackedSpacing: NoopMetrics.space3) {
                    ForgeYouFeatureTile(item: .journal)
                    ForgeYouFeatureTile(item: .goals)
                }
                ForgeFinishSetupLine()
                ForgeAllInGroups(groups: ForgeAllIn.groups(.you, AppPages.Switches(
                    beatToBeat: !repo.activeDeviceIsAppleWatch, nutritionTab: AppTabs.isTab(.food, stored: freeTabRaw, coachOn: coachOn),
                    cycleOffered: cycleEnabled || profile.cycleAwarenessApplies)))
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.top, NoopMetrics.space2)
            .padding(.bottom, NoopMetrics.space6)
        }
        .background(alignment: .top) {
            // A theme with a page glow (Lumen) gives every sheet one backdrop (`ForgeSheetBackdrop`); every other
            // theme keeps the tab's wash.
            if NoopVisualStyle.ForgeColorProfile.resolve(profileRaw).theme.pageGlow != nil {
                ForgeSheetBackdrop(tab: tab)
            } else {
                ZStack(alignment: .top) {
                    ForgeColor.canvas
                    LinearGradient(colors: [ForgeColor.wash(tab), ForgeColor.wash(tab).opacity(0)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 320)
                }
                .ignoresSafeArea()
            }
        }
        .settingsHeader("You") { dismiss() }
        .onAppear { FinishSetupProgress.shared.refresh() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: ForgeYouRoute.settings) { Image(systemName: "gearshape") }
                    .accessibilityLabel(Text("Settings"))
            }
        }
    }

    /// The photo large, so the page reads as the person's own; a tap opens the profile. Beside it the strap's
    /// ring, always here (unlike the tab headers, which show it only when it needs attention), the same ring
    /// with the same charging pulse as on Today, and a tap opens the battery page.
    private var head: some View {
        HStack(spacing: NoopMetrics.space4) {
            NavigationLink(value: MoreDestination.settingsPage(.profile)) {
                HStack(spacing: NoopMetrics.space4) {
                    ProfileAvatarView(imageData: profile.avatarImageData, size: 64, fallbackTint: ForgeColor.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                             ? String(localized: "Your profile") : profile.name)
                            .font(ForgeFont.text(.title3, .semibold)).foregroundStyle(ForgeColor.text)
                        ForgeYouStrapLine()
                    }
                    Spacer(minLength: NoopMetrics.space2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ForgeYouStrapRuntime()
            DashboardBatteryButton(size: 52, plainGround: true, showsPercent: false, percentInside: true)
                // A ring of fixed size: its symbol does not outgrow it.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .forgeGlassCapsule()
        }
    }
}

/// The strap's runtime left beside its ring ("~9 days left"), from the same estimate Today's battery row uses
/// (`StrapBatteryCopy.runtimeBadge`). Its own view, so the live state's once-a-second updates redraw this line and
/// not the whole page; empty while charging or before an estimate can be trusted (#713).
private struct ForgeYouStrapRuntime: View {
    @WatchedStrap(.battery) private var live: LiveState

    var body: some View {
        if let text = StrapBatteryCopy.runtimeBadge(hoursRemaining: live.batteryEstimate?.hoursRemaining,
                                                    charging: live.charging == true) {
            Text(text)
                .font(ForgeFont.text(.footnote, .medium)).monospacedDigit()
                .foregroundStyle(ForgeColor.secondary)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// The strap in words under the name: not connected, fetching its data, or when it last did. The header on the tabs only
/// marks a strap that needs the wearer and lights up while it fetches; here it is written out.
private struct ForgeYouStrapLine: View {
    @WatchedStrap(.battery, .link, .sync) private var live: LiveState

    var body: some View {
        if let text { Text(verbatim: text).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
    }

    private var text: String? {
        let state = DashboardBatteryButton.state(live)
        if state == .notActiveDevice { return nil }
        if live.backfilling { return SyncProgressWords.line(String(localized: "Fetching data"), live.historyCatchUp) }
        let synced = live.lastSyncedAt.map { String(localized: "Synced \(StrapBatteryCopy.shortAgo($0)) ago") }
        let offline = state == .offline ? String(localized: "Strap not connected") : nil
        let said = [offline, synced].compactMap { $0 }
        return said.isEmpty ? nil : said.joined(separator: " · ")
    }
}

/// Two quiet facts the app's sleep advice rests on, under the head: the sleep need and tonight's bedtime,
/// each with where it comes from. Both read the existing sources and compute nothing: the need is the one
/// the Sleep tab states (`WindDownNudge.sleepNeedMinutes`, kept in step with `SleepModel.currentNeedMin`),
/// and the bedtime is `ForgeToday.plannedBedtime`, the one function every screen that names a bedtime reads.
private struct ForgeYouGroundFacts: View {
    @FollowsSettings private var followed
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let now = Date()
        let needLearned = WindDownNudge.hasLearnedSleepNeed
        let bed = ForgeToday.plannedBedtime(now: now)
        LargeTextRow(spacing: NoopMetrics.space3, stackedSpacing: NoopMetrics.space3) {
            fact(symbol: "moon.zzz.fill", tint: ForgeColor.rest,
                 label: Text("Sleep need"),
                 value: Text(verbatim: ForgeSleepView.durationText(Double(WindDownNudge.sleepNeedMinutes))),
                 source: needLearned ? Text("from your nights") : Text("typical for adults"))
            NavigationLink(value: MoreDestination.alarms) {
                // The sleep need keeps Rest's colour; the bedtime takes the evening's orange, so the two differ. A
                // theme with plain symbols (Lumen) draws it in its accent, which differs from its Rest as well.
                fact(symbol: "bed.double.fill",
                     tint: ThemeControls.active.icons == .plain ? ForgeColor.accent : AppleInspiredColorRole.orange.color,
                     label: Text("Bedtime"),
                     value: bed.map { Text(verbatim: AppClock.hourMinute($0)) }
                        ?? Text("Not set yet"),
                     source: wakeSource(now: now))
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Opens alarms, where the wake time is set."))
        }
    }

    /// Where the bedtime comes from. Until a wake time is set it is counted back from the one Alarms starts with, and
    /// the line names that time: "Set your wake time" beside a bedtime left open what the bedtime rests on.
    private func wakeSource(now: Date) -> Text {
        guard !WindDownNudge.hasSetWakeTime, let wake = ForgeToday.plannedWake(now: now) else { return Text("from your wake time") }
        return Text("if you get up at \(AppClock.hourMinute(wake))")
    }

    private func fact(symbol: String, tint: Color, label: Text, value: Text, source: Text) -> some View {
        HStack(alignment: .center, spacing: NoopMetrics.space2) {
            Image(systemName: symbol)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(tint)
                // The circle keeps its size, so the symbol does too.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint.opacity(ForgeOpacity.wash)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                label
                    .font(ForgeFont.text(.caption))
                    .foregroundStyle(ForgeColor.secondary)
                    .lineLimit(typeSize.isLargeText ? nil : 2)
                value
                    .font(ForgeFont.rounded(17))
                    .monospacedDigit()
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(1)
                source
                    .font(ForgeFont.micro)
                    .foregroundStyle(ForgeColor.tertiary)
                    .lineLimit(typeSize.isLargeText ? nil : 2)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NoopMetrics.space3)
        .padding(.vertical, NoopMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ForgeCardSurface(radius: ForgeRadius.l, tone: StrandPalette.surfaceRaised))
        .contentShape(RoundedRectangle(cornerRadius: ForgeRadius.l, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// One of the two tiles on the "You" page: its words, its picture and where it leads.
enum ForgeYouItem: String, Identifiable, CaseIterable {
    case journal, goals

    var id: String { rawValue }

    var title: String {
        switch self {
        case .journal: String(localized: "Journal")
        case .goals: String(localized: "My goals")
        }
    }

    var subtitle: String {
        switch self {
        case .journal: String(localized: "Habits and experiments")
        case .goals: String(localized: "Week, month and long term")
        }
    }

    /// Each its topic's hue (menu colours, 2026-12-18): the journal brown, the goals yellow.
    var role: AppleInspiredColorRole {
        switch self {
        case .journal: MenuTopic.journal.role
        case .goals: MenuTopic.goals.role
        }
    }

    /// The illustration in the asset catalogue. Until it is there the tile shows `symbol` instead.
    var artName: String { "youArt_\(rawValue)" }

    var symbol: String {
        switch self {
        case .journal: "book.closed.fill"
        case .goals: "flag.fill"
        }
    }
}

/// A tile: the item's picture beside its name and one line of what it holds, as low as the rows below it.
struct ForgeYouFeatureTile: View {
    let item: ForgeYouItem
    @Environment(\.dynamicTypeSize) private var typeSize

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous) }

    var body: some View {
        // Each tile links with its route's own type: a value wrapped in `AnyHashable` reaches the path as
        // `AnyHashable`, which no `navigationDestination(for:)` matches, so the tap would open nothing.
        Group {
            switch item {
            case .journal: link(MoreDestination.insights)
            case .goals: link(TabRoute.goals)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(item.title))
        .accessibilityHint(Text(item.subtitle))
        .accessibilityAddTraits(.isButton)
    }

    private func link<Route: Hashable>(_ route: Route) -> some View {
        NavigationLink(value: route) {
            row
                .background {
                    // Neutral, the colour on the symbol only (calm-chrome round, 2026-12-14).
                    ForgeCardSurface(radius: ForgeRadius.card, tone: StrandPalette.surfaceRaised)
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private var row: some View {
        HStack(spacing: NoopMetrics.space3) {
            art(size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(ForgeFont.cardTitle)
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(typeSize.isLargeText ? nil : 1).minimumScaleFactor(0.8)
                Text(item.subtitle)
                    .font(StrandFont.caption)
                    .foregroundStyle(ForgeColor.secondary)
                    .lineLimit(typeSize.isLargeText ? 12 : 2, reservesSpace: !typeSize.isLargeText)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(NoopMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func art(size: CGFloat) -> some View {
        if UIImage(named: item.artName) != nil {
            Image(item.artName)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            // Stand-in until the illustration exists: the symbol on a larger menu tile in the item's colour.
            MenuSymbolTile(symbol: item.symbol, role: item.role, size: (size * 0.7).rounded())
        }
    }
}
#endif
