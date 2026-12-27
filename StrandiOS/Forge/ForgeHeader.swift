#if os(iOS)
import SwiftUI
import StrandDesign

// The tabs' header (usability round, 2026-12-26): one component, with what it says (`ForgeHeaderContent`) apart from how
// it is drawn (`ForgeLargeHeader`), so a theme can draw the same content its own way. Android's twin is `ForgeTabHeader`.

/// What a tab's header says and does. The buttons are the same on every tab: the bell while something is new, search,
/// plus and the person; the coach stands in the second row under its name.
struct ForgeHeaderContent {
    let title: LocalizedStringKey
    /// The date of the second row; nil where the page names it itself (Nutrition's day row on an earlier day).
    var date: String? = ForgeHeaderContent.dateLine()
    /// Today's header: the date opens other days, the wearer's status stands beside it, and the bell can appear.
    var isToday = false
    let page: CoachEntryPage.Kind
    /// The day the page shows, `yyyy-MM-dd`, for the coach.
    var day: String? = nil
    let onProfile: () -> Void

    /// The logical day, as the pages' values: past midnight the evening's day is still today (#144).
    static func dateLine(_ day: Date = Repository.logicalDay(Date())) -> String {
        day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale))
    }
}

/// How a tab's header is drawn: the title with the buttons, then a quiet line with the date, the status, the strap's
/// battery in words and the coach.
struct ForgeLargeHeader: View {
    let content: ForgeHeaderContent

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 0) {
                Text(content.title)
                    .font(ForgeFont.headerTitle)
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(1)
                    // The buttons keep their size at large text; the title gives way instead of being cut.
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                    .legibleOnPhoto()
                Spacer(minLength: 8)
                ForgeTabActions(showsBell: content.isToday)
                // A person, not a gear (owner, 2026-12-26): the page behind it is about the wearer, and the gear stands
                // on that page.
                Button(action: content.onProfile) { ForgeHeaderIcon(symbol: "person") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("You"))
                    .accessibilityHint(Text("Your strap, your data, goals and settings"))
            }
            secondRow.padding(.top, -6)
        }
        .padding(.leading, ForgeSpacing.gutter)
        .padding(.trailing, ForgeSpacing.headerTrailing)
    }

    /// One line; at a text size where it does not fit, the coach takes a line of its own instead of anything being cut.
    private var secondRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { facts(runtime: true); Spacer(minLength: 8); coach }
            HStack(spacing: 8) { facts(runtime: false); Spacer(minLength: 8); coach }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) { facts(runtime: false); Spacer(minLength: 0) }
                coach
            }
            VStack(alignment: .leading, spacing: 0) { facts(runtime: false); coach }
        }
        .frame(minHeight: 36)
    }

    @ViewBuilder private func facts(runtime: Bool) -> some View {
        if let date = content.date {
            if content.isToday {
                ForgeTodayDate(text: date).fixedSize().legibleOnPhoto()
            } else {
                Text(verbatim: date)
                    .font(ForgeFont.roundedText(.footnote, .medium))
                    .foregroundStyle(ForgeColor.text.opacity(0.75))
                    .fixedSize()
                    .legibleOnPhoto()
            }
        }
        if content.isToday { ForgeStatusChip().fixedSize() }
        ForgeHeaderBattery(showsRuntime: runtime, alone: content.date == nil).fixedSize().legibleOnPhoto()
    }

    private var coach: some View {
        // The coach ends on the cards' edge, as the circles above it.
        ForgeCoachButton(page: content.page, day: content.day).fixedSize()
            .padding(.trailing, (44 - ForgeHeaderIcon.circle) / 2)
    }
}

/// The strap in a few quiet words (owner, 2026-12-26), in place of the ring that stood in the header: the battery's level
/// with its bolt while it charges, what is left in days or hours, and whether data is being fetched or when it last was. A
/// low battery takes the warning colour, but nothing is said by colour alone. A tap opens the strap's page. Nothing for a
/// device whose charge the app does not know.
struct ForgeHeaderBattery: View {
    var showsRuntime = true
    /// Nothing stands beside it: a strap without a link is then said in words, not by its symbol alone.
    var alone = false
    @WatchedStrap(.battery, .link, .sync) private var live: LiveState

    var body: some View {
        let state = DashboardBatteryButton.state(live)
        if state != .notActiveDevice {
            NavigationLink(value: MoreDestination.settingsPage(.strap)) {
                HStack(spacing: 4) {
                    Image(systemName: symbol(state)).font(.system(.caption2, weight: .semibold))
                    if let text = text(state) {
                        Text(verbatim: text).font(ForgeFont.roundedText(.footnote, .medium)).monospacedDigit().lineLimit(1)
                    }
                }
                .foregroundStyle(warns(state) ? StrandPalette.statusWarningForeground : ForgeColor.text.opacity(0.75))
                .frame(minHeight: 36)
                .contentShape(Rectangle())
                .tapArea(4)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: [DashboardBatteryButton.accessibilityText(live), sync].compactMap { $0 }.joined(separator: ". ")))
            .accessibilityAddTraits(.isButton)
        }
    }

    private func symbol(_ state: StrapBatteryDisplayState) -> String {
        switch state {
        case .offline, .notActiveDevice: return "antenna.radiowaves.left.and.right.slash"
        case .pending(let charging): return charging ? "bolt.fill" : "ellipsis"
        case .charge(let pct, let charging, _):
            if charging { return "bolt.fill" }
            return pct <= 20 ? "battery.25percent" : pct <= 60 ? "battery.50percent" : "battery.100percent"
        }
    }

    private func text(_ state: StrapBatteryDisplayState) -> String? {
        var parts: [String?] = []
        if case .charge(let pct, let charging, _) = state {
            parts.append(StrapBatteryCopy.percentText(pct))
            if showsRuntime {
                parts.append(StrapBatteryCopy.runtimeBadge(hoursRemaining: live.batteryEstimate?.hoursRemaining, charging: charging))
            }
        }
        parts.append(sync)
        let said = parts.compactMap { $0 }
        if said.isEmpty { return alone && state == .offline ? String(localized: "Not connected") : nil }
        return said.joined(separator: " · ")
    }

    /// Whether the strap's data is being fetched right now, else when it last was.
    private var sync: String? {
        if live.backfilling { return String(localized: "Fetching data") }
        return live.lastSyncedAt.map { String(localized: "Synced \(StrapBatteryCopy.shortAgo($0)) ago") }
    }

    /// Charging needs no warning colour; an offline strap is said by its symbol.
    private func warns(_ state: StrapBatteryDisplayState) -> Bool {
        guard case .charge(_, false, _) = state else { return false }
        return state.needsAttention(hoursRemaining: live.batteryEstimate?.hoursRemaining)
    }
}

/// The buttons every tab's header carries: the bell on Today while something is new, search and the plus. One view, so
/// the five headers cannot drift apart.
struct ForgeTabActions: View {
    var showsBell = false
    @Environment(\.forgeOpenLog) private var openLog

    var body: some View {
        if showsBell { ForgeBellButton() }
        ForgeSearchButton()
        if let openLog {
            Button {
                HelpTour.mark(.logEntry, coachAvailable: CoachFeaturePrefs.isEnabled)
                openLog()
            } label: {
                ForgeHeaderIcon(symbol: "plus", prominent: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Add entry"))
        }
    }
}

/// The bar over a page that stands in the tab of the wearer's choice (`AppTabs`): the same search, plus and person as every
/// other tab's header. The page below keeps its own title, as it has it when it is opened from somewhere else.
struct ForgeFreeTabBar: ViewModifier {
    let onProfile: () -> Void
    @Environment(\.forgeOpenLog) private var openLog

    func body(content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink(value: ForgeRoute.search) { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel(Text("Search"))
                    if let openLog {
                        Button {
                            HelpTour.mark(.logEntry, coachAvailable: CoachFeaturePrefs.isEnabled)
                            openLog()
                        } label: { Image(systemName: "plus") }
                            .accessibilityLabel(Text("Add entry"))
                    }
                    Button(action: onProfile) { Image(systemName: "person") }
                        .accessibilityLabel(Text("You"))
                        .accessibilityHint(Text("Your strap, your data, goals and settings"))
                }
            }
    }
}

/// The round control of a page header (owner 2026-11-28: one style for all of them): a symbol on the glass circle the
/// other controls use, or on the accent for the one control that leads (the coach).
/// 34 points with a 15-point symbol, inside a 44-point target.
/// Something new behind it (the bell with unread notifications) shows as a small dot on the circle: the calm-chrome round
/// (owner 2026-12-14) took away the amber fill, the glow and the pulse it had before.
struct ForgeHeaderIcon: View {
    /// Every round control of a header is this wide, the strap's ring too.
    static let circle: CGFloat = 34

    let symbol: String
    var prominent = false
    /// Marks the control while there is something new behind it.
    var glowing = false

    var body: some View {
        // Smaller and all the same glass (owner, 2026-12-18): the filled blue plus was the loudest thing in the
        // header. The prominent one keeps its place by its glyph's colour.
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(prominent ? ForgeColor.accent : ForgeColor.text)
            .frame(width: Self.circle, height: Self.circle)
            .modifier(ForgeHeaderGlass(enabled: true))
            .overlay(alignment: .topTrailing) {
                if glowing {
                    Circle().fill(Self.glow)
                        .frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(ForgeColor.canvas, lineWidth: 1.5))
                        .offset(x: 1, y: -1)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    /// The colour of the new-items dot: the theme's warning chrome (`palette.status.warning`), else the amber.
    static var glow: Color { ThemePalette.warning(or: StrandPalette.metricAmber) }
}

private struct ForgeHeaderGlass: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.forgeGlassCapsule() } else { content }
    }
}
#endif
