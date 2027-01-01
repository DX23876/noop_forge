#if os(iOS)
import SwiftUI
import StrandDesign

// The tabs' header (usability round, 2026-12-26): one component, with what it says (`ForgeHeaderContent`) apart from how
// it is drawn (`ForgeLargeHeader`), so a theme can draw the same content its own way. Android's twin is `ForgeTabHeader`.

/// What a tab's header says and does. The buttons are the same on every tab: the bell while something is new, search,
/// plus, the coach and the person.
struct ForgeHeaderContent {
    let title: LocalizedStringKey
    /// The date under the title; nil where the page names it itself (Nutrition's day row on an earlier day).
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

/// How a tab's header is drawn (owner, 2026-12-30): one row. The title with the date under it, and on Today the wearer's
/// status beside the date, always there so it is not forgotten; then the round buttons, the coach among them. The strap
/// marks the person's button only when it needs the wearer (`ForgeStrapMark`), and its page has the battery in words.
struct ForgeLargeHeader: View {
    let content: ForgeHeaderContent
    @Environment(\.forgeBareTop) private var bareTop

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(content.title)
                    .font(ForgeFont.headerTitle)
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(1)
                    // The buttons keep their size at large text; the title gives way instead of being cut.
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                    .legibleOnPhoto()
                underTitle
            }
            Spacer(minLength: 8)
            ForgeTabActions(showsBell: content.isToday)
            ForgeCoachButton(page: content.page, day: content.day)
            // A person, not a gear (owner, 2026-12-26): the page behind it is about the wearer, and the gear stands on
            // that page.
            ForgePersonButton(onProfile: content.onProfile)
        }
        .padding(.leading, ForgeSpacing.gutter)
        .padding(.trailing, ForgeSpacing.headerTrailing)
        .padding(.top, bareTop)
        .padding(.bottom, 8)
    }

    /// One line; where it does not fit, the status keeps its symbol, and at the largest text it takes a line of its own.
    @ViewBuilder private var underTitle: some View {
        if content.isToday, let date = content.date {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { ForgeTodayDate(text: date).legibleOnPhoto(); ForgeStatusChip() }.fixedSize()
                HStack(spacing: 8) { ForgeTodayDate(text: date).legibleOnPhoto(); ForgeStatusChip(symbolOnly: true) }.fixedSize()
                VStack(alignment: .leading, spacing: 0) { ForgeTodayDate(text: date).legibleOnPhoto(); ForgeStatusChip() }
            }
        } else if let date = content.date {
            Text(verbatim: date)
                .font(ForgeFont.roundedText(.footnote, .medium))
                .foregroundStyle(ForgeColor.text.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .legibleOnPhoto()
        }
    }
}

/// The person at the end of every header, with the strap's mark on it.
private struct ForgePersonButton: View {
    let onProfile: () -> Void
    @WatchedStrap(.battery, .link) private var live: LiveState

    var body: some View {
        let mark = ForgeStrapMark.of(DashboardBatteryButton.state(live))
        Button(action: onProfile) {
            ForgeHeaderIcon(symbol: "person").overlay(alignment: .topTrailing) {
                if mark != nil {
                    // An exclamation mark, so the colour is not what says it.
                    Image(systemName: "exclamationmark").font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(ForgeColor.canvas)
                        .frame(width: 15, height: 15)
                        .background(Circle().fill(ForgeHeaderIcon.glow))
                        .overlay(Circle().strokeBorder(ForgeColor.canvas, lineWidth: 1.5))
                        .offset(x: 0, y: 3)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("You"))
        .accessibilityValue(Text(verbatim: mark == nil ? "" : DashboardBatteryButton.accessibilityText(live)))
        .accessibilityHint(Text("Your strap, your data, goals and settings"))
    }
}

/// Whether the strap needs the wearer: it is not connected, or its battery is low and it does not charge. Nothing for a
/// device whose charge the app does not know.
enum ForgeStrapMark {
    case offline, low

    static func of(_ state: StrapBatteryDisplayState) -> ForgeStrapMark? {
        switch state {
        case .offline: return .offline
        case .charge(let pct, let charging, _): return pct <= 20 && !charging ? .low : nil
        case .notActiveDevice, .pending: return nil
        }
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
    /// How wide the place of each is: five of them and the date share one row on the smallest phone.
    static let target: CGFloat = 40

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
            .frame(width: Self.target, height: 44)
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

/// The room a page keeps at the top where no clock stands above it. On an opened iPhone Duo the clock is at the side, and the titles touched the screen's edge.
private struct ForgeBareTopKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }

extension EnvironmentValues {
    var forgeBareTop: CGFloat {
        get { self[ForgeBareTopKey.self] }
        set { self[ForgeBareTopKey.self] = newValue }
    }
}

/// Measured once around all tabs, so opening and closing the phone moves every page alike.
struct ForgeMeasuresTop: ViewModifier {
    @State private var isBare = false

    func body(content: Content) -> some View {
        content
            .environment(\.forgeBareTop, isBare ? 16 : 0)
            .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.top < 8 } action: { isBare = $0 }
    }
}
