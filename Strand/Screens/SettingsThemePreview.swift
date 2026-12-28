#if os(iOS)
import SwiftUI
import UIKit
import StrandCore
import StrandDesign
import WhoopStore

/// The pages the theme editor's preview can show: Today with its three rings, Sleep and Training, each with its own
/// page glow and area colour.
enum ThemePreviewKind: String, CaseIterable, Identifiable {
    case today, sleep, training

    var id: String { rawValue }

    /// The tab the page belongs to, for its glow, its tint and the chosen tab in the bar.
    var tab: ForgeTab {
        switch self {
        case .today: return .today
        case .sleep: return .sleep
        case .training: return .training
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .today: return "Today"
        case .sleep: return "Sleep"
        case .training: return "Training"
        }
    }
}

/// What a preview of Today shows: the wearer's own figures as Today last read them, sample figures for a wearer who has
/// none yet. Nothing is read for it.
@MainActor
struct TodayPreviewFacts: Equatable {
    var hero: ForgeTodayHeroFacts
    var hrv: [Double]
    var restingHr: [Double]

    static func current(now: Date = Date()) -> TodayPreviewFacts {
        let today = Repository.logicalDayKey(now)
        let sample = Self.sample
        let week = ForgeLastValues.days.filter { $0.day <= today }.suffix(7)
        let hrv = week.compactMap(\.avgHrv), restingHr = week.compactMap { $0.restingHr.map(Double.init) }
        var facts = TodayPreviewFacts(hero: sample.hero, hrv: hrv.isEmpty ? sample.hrv : hrv,
                                      restingHr: restingHr.isEmpty ? sample.restingHr : restingHr)
        guard let read = ForgeTodayMemory.snapshot(day: today) ?? ForgeTodayRingsCache.load(day: today),
              read.charge.pct != nil || read.rest != nil else { return facts }
        facts.hero = ForgeTodayHeroFacts(charge: read.charge.pct, effortStored: read.effortStored, rest: read.rest,
                                         ownCharge: read.ownCharge, effortScale: sample.hero.effortScale, read: true,
                                         words: read.header)
        return facts
    }

    static var sample: TodayPreviewFacts {
        let words = TodayHeaderText.Reading(
            sentences: [String(localized: "You slept \(MomentumBuilder.durationText(462)), \(MomentumBuilder.durationText(9)) longer than usual.")],
            charge: .init(low: 48, high: 76), effort: .init(low: 30, high: 62), rest: .init(low: 70, high: 88))
        return TodayPreviewFacts(hero: ForgeTodayHeroFacts(charge: 72, effortStored: 46, rest: 84, ownCharge: 72,
                                                           effortScale: UnitPrefs.currentEffortScale(), read: true, words: words),
                                 hrv: [52, 55, 53, 58, 57, 60, 62], restingHr: [58, 57, 58, 56, 55, 55, 54])
    }

    /// With the ranges and the sentence of the wearer's own nights, for the pictures of the kinds that show them.
    func withWords(repo: Repository, now: Date = Date()) async -> TodayPreviewFacts {
        guard hero.words == nil else { return self }
        let today = Repository.logicalDayKey(now)
        let rest = await repo.exploreSeries(key: "sleep_performance", source: Repository.whoopSource,
                                            days: TodaySnapshot.restSeriesDays)
        let nights = await ForgeRecentSleep.load(repo: repo, days: 4).nights
        var facts = self
        facts.hero.words = ForgeTodayHero.words(night: nights.max { $0.end < $1.end }, ownCharge: hero.ownCharge,
                                                days: repo.days, rest: rest, today: today)
        return facts
    }
}

/// A small Today in the app's own look, for the tiles of a choice: the page drawn once into a picture and kept, so the
/// tiles scroll as pictures and coming back shows them at once.
struct TodayPreviewTile: View {
    var theme: Theme?
    var dark: Bool?
    var header: ThemeHeaderScores?
    /// How much of the page shows, from the top; the whole page has its tab bar.
    var pageHeight = ThemePreviewPage.size.height
    var height = TodayPreviewTile.standardHeight
    let facts: TodayPreviewFacts

    /// A whole page three to a row on a phone.
    static let standardHeight: CGFloat = 170

    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(ThemeHeaderScores.storageKey) private var headerRaw = ""
    @AppStorage(ScoreRingStyle.storageKey) private var ringRaw = ScoreRingStyle.followsTheme
    @AppStorage(TodayScoreOrder.storageKey) private var orderRaw = ""
    @State private var picture: UIImage?

    private struct Input: Hashable {
        let theme: Theme
        let dark: Bool
        let header: ThemeHeaderScores
        let ring: String
        let order: String
        let facts: String
        let size: String
    }

    /// The last pictures drawn. An own theme is keyed by its whole content, so an edited one is drawn again.
    @MainActor private static var kept: [Input: UIImage] = [:]

    var body: some View {
        let theme = self.theme ?? ThemeStore.current.theme
        let isDark = dark ?? { switch theme.scheme { case .dark: true; case .light: false; case .system: colorScheme == .dark } }()
        let kind = header ?? ThemeHeaderScores.resolve(headerRaw, proposed: (theme.header ?? .standard).scores)
        let shrink = height / pageHeight
        let input = Input(theme: theme, dark: isDark, header: kind, ring: ringRaw, order: orderRaw,
                          facts: String(describing: facts), size: "\(pageHeight)|\(height)|\(displayScale)")
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        ZStack {
            Color(hex: isDark ? theme.colors.canvas.dark : theme.colors.canvas.light)
            if let shown = picture ?? Self.kept[input] {
                Image(uiImage: shown).resizable().interpolation(.high)
            }
        }
        .frame(width: ThemePreviewPage.size.width * shrink, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(StrandPalette.hairline, lineWidth: 1))
        .task(id: input) {
            if let kept = Self.kept[input] { picture = kept; return }
            // One after another, each in its own turn of the main thread: opening the page never waits for them.
            await Task.yield()
            guard !Task.isCancelled else { return }
            let style = ScoreRingStyle(rawValue: ringRaw) ?? theme.ring.style ?? ScoreRingStyle.defaultStyle
            let drawn = ThemePreviewPage.picture(of: theme, dark: isDark, kind: .today, scale: displayScale * shrink,
                                                 facts: facts, header: kind, ringStyle: style, height: pageHeight)
            if Self.kept.count > 40 { Self.kept.removeAll() }
            Self.kept[input] = drawn
            picture = drawn
        }
        .accessibilityHidden(true)
    }
}

/// The editor's and the importer's live preview: a phone page of the app drawn by the app's own views (the score
/// rings through `ScoreRing`, the rings' card `ForgeHeroChamber`, `.forgeCard()`, `ForgeSectionTitle`,
/// `ForgeTodayTile` with its line, `NoopButton`, the page glow) with fixed sample values, shrunk to `height`.
///
/// The page is drawn once per change into a picture (`ImageRenderer`) while the store draws `theme`
/// (`ThemeStore.drawingPreview`): every token those views read is then the draft's, and the app keeps its own theme.
/// A still picture costs nothing between changes, needs no frame clock and shows the rings settled
/// (`drawsStill`). The tab bar is drawn from the theme's tab-bar tokens, since the app's is the system's bar.
struct ThemeDraftPreview: View {
    let theme: Theme
    let dark: Bool
    var kind: ThemePreviewKind = .today
    /// The preview's height on screen; the width follows the page's shape.
    var height: CGFloat = 300

    @Environment(\.displayScale) private var displayScale
    @State private var picture: UIImage?

    /// What a picture is drawn from: a new one is drawn when any of it changes.
    private struct Input: Equatable {
        let theme: Theme
        let dark: Bool
        let kind: ThemePreviewKind
        let height: CGFloat
        let scale: CGFloat
    }

    var body: some View {
        let size = ThemePreviewPage.size
        let shrink = height / size.height
        let shape = RoundedRectangle(cornerRadius: ThemePreviewPage.screenCorner * shrink, style: .continuous)
        ZStack {
            Color(hex: dark ? theme.colors.canvas.dark : theme.colors.canvas.light)
            if let picture {
                Image(uiImage: picture).resizable().interpolation(.high)
            }
        }
        .frame(width: size.width * shrink, height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(StrandPalette.hairline, lineWidth: 1))
        .task(id: Input(theme: theme, dark: dark, kind: kind, height: height, scale: displayScale)) {
            // A slider dragged across its range draws only where it rests.
            if picture != nil { try? await Task.sleep(nanoseconds: 70_000_000) }
            guard !Task.isCancelled else { return }
            picture = ThemePreviewPage.picture(of: theme, dark: dark, kind: kind, scale: displayScale * shrink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Preview of the theme"))
    }
}

/// One page of the app with sample values, drawn by the app's own views from the tokens of the theme drawn now.
struct ThemePreviewPage: View {
    let kind: ThemePreviewKind
    var facts: TodayPreviewFacts
    var headerKind: ThemeHeaderScores
    var ringStyle: ScoreRingStyle?
    /// How much of the page is drawn, from the top.
    var height = ThemePreviewPage.size.height

    /// The page's size in points, an ordinary phone's.
    static let size = CGSize(width: 390, height: 700)
    /// The phone screen's corner.
    static let screenCorner: CGFloat = 44
    /// The status bar's room above the header, and the home indicator's below the tab bar.
    private static let topInset: CGFloat = 50
    private static let bottomInset: CGFloat = 20

    /// The page as a picture `scale` times its size in points, drawn with `theme` as the store's theme.
    @MainActor
    static func picture(of theme: Theme, dark: Bool, kind: ThemePreviewKind, scale: CGFloat, facts: TodayPreviewFacts? = nil,
                        header: ThemeHeaderScores? = nil, ringStyle: ScoreRingStyle? = nil,
                        height: CGFloat = size.height) -> UIImage? {
        let facts = facts ?? .current()
        return ThemeStore.drawingPreview(of: theme) {
            let page = ThemePreviewPage(kind: kind, facts: facts, headerKind: header ?? (theme.header ?? .standard).scores,
                                        ringStyle: ringStyle ?? theme.ring.style, height: height)
                .frame(width: size.width, height: height)
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.locale, AppLanguage.activeLocale)
                .environment(\.dynamicTypeSize, .large)
                .environment(\.drawsStill, true)
                .environment(\.forgeTab, kind.tab)
            let renderer = ImageRenderer(content: page)
            renderer.scale = max(1, scale)
            renderer.isOpaque = true
            return renderer.uiImage
        }
    }

    private var theme: ResolvedTheme { ThemeStore.current }

    var body: some View {
        ZStack(alignment: .top) {
            background
            VStack(alignment: .leading, spacing: kind == .today ? ForgeSpacing.cardGapDetail : ForgeSpacing.cardGapTab) {
                header
                content
            }
            .padding(.horizontal, kind == .today ? ForgeSpacing.gutterToday : ForgeSpacing.gutter)
            .padding(.top, Self.topInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            if height >= Self.size.height {
                ThemePreviewTabBar(selected: kind.tab, bottomInset: Self.bottomInset)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .frame(width: Self.size.width, height: height, alignment: .top)
        .clipped()
    }

    // MARK: Parts

    /// The page backdrop as `ForgeBackground` draws it without a photo or sky: the canvas, the theme's atmosphere and
    /// its glow for this page's tab.
    private var background: some View {
        ZStack(alignment: .top) {
            ForgeColor.canvas
            if theme.theme.drawsAtmosphere { ForgeEmberAtmosphere() }
            if let glow = theme.theme.pageGlow {
                ForgePageGlow(glow: glow, tab: kind.tab, onFlatCanvas: !theme.theme.drawsAtmosphere)
            }
        }
    }

    /// A tab's header row as `ForgeLargeHeader` lays it out: the title in the header face and the person.
    private var header: some View {
        HStack(alignment: .center, spacing: 0) {
            Text(kind.title)
                .font(ForgeFont.headerTitle)
                .foregroundStyle(ForgeColor.text)
                .lineLimit(1)
            Spacer(minLength: 8)
            ForgeHeaderIcon(symbol: "person")
        }
        .padding(.trailing, ForgeSpacing.headerTrailing - ForgeSpacing.gutter)
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .today: today
        case .sleep: sleep
        case .training: training
        }
    }

    private var today: some View {
        VStack(alignment: .leading, spacing: ForgeSpacing.cardGapDetail) {
            ForgeTodayHero(facts: facts.hero, kind: headerKind,
                           rowWidth: .constant(Self.size.width - 2 * ForgeSpacing.gutterToday - 16), opens: false,
                           ringStyle: ringStyle)
                .padding(.vertical, 10)   // with the header's own 4, Today's 14
                .padding(.horizontal, 8)
                .modifier(ForgeHeroChamber())
            tiles(ForgeTodayTile(label: String(localized: "HRV"), symbol: "waveform.path.ecg",
                                 value: facts.hrv.last.map { String(Int($0.rounded())) } ?? "–", unit: "ms",
                                 tint: StrandPalette.metricPurple, trend: facts.hrv),
                  ForgeTodayTile(label: String(localized: "Resting heart rate"), symbol: "heart.fill",
                                 value: facts.restingHr.last.map { String(Int($0.rounded())) } ?? "–",
                                 unit: "bpm", tint: StrandPalette.liquidHeart, trend: facts.restingHr))
            textCard(title: "Charge", line: "Ready for a hard day.", button: "Start workout")
        }
    }

    private var sleep: some View {
        VStack(alignment: .leading, spacing: ForgeSpacing.cardGapTab) {
            ringCard(.rest, score: 84, title: "Last night", line: "You slept well.")
            ForgeSectionTitle(title: "This week")
            tiles(ForgeTodayTile(label: String(localized: "Time asleep"), symbol: "bed.double.fill", value: "7:42",
                                 unit: "h", tint: ForgeColor.rest, trend: Self.trendUp),
                  ForgeTodayTile(label: String(localized: "HRV"), symbol: "waveform.path.ecg", value: "62", unit: "ms",
                                 tint: StrandPalette.metricPurple, trend: Self.trendDown))
            textCard(title: "Sleep need", line: "You slept well.", button: "Timeline")
        }
    }

    private var training: some View {
        VStack(alignment: .leading, spacing: ForgeSpacing.cardGapTab) {
            ringCard(.effort, score: 46, title: "Strain", line: "Ready for a hard day.")
            ForgeSectionTitle(title: "This week")
            tiles(ForgeTodayTile(label: String(localized: "Workouts"), symbol: "figure.run", value: "4", unit: "",
                                 tint: ForgeColor.trainingAccent, trend: Self.trendUp),
                  ForgeTodayTile(label: String(localized: "Steps"), symbol: "figure.walk",
                                 value: 8412.formatted(.number.locale(AppLanguage.activeLocale)), unit: "",
                                 tint: ForgeColor.effort, trend: Self.trendDown))
            textCard(title: "Strain", line: "Ready for a hard day.", button: "Start workout")
                .environment(\.appleInspiredControlColor, ForgeColor.trainingAccent)
        }
    }

    /// A tab's lead card: one score ring beside its title and a line.
    private func ringCard(_ metric: OrganicScoreMetric, score: Double, title: LocalizedStringKey,
                          line: LocalizedStringKey) -> some View {
        HStack(spacing: 14) {
            ScoreRing(model: OrganicScoreVisualModel.resolve(metric: metric, value: score),
                      tint: ForgeScoreTint.living(metric, score: score), score: score, decimals: 0,
                      frame: .still, diameter: 104, style: ThemeStore.current.ring.style)
                .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                Text(line).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            }
            Spacer(minLength: 0)
        }
        .forgeCard(radius: ForgeRadius.card, padding: ForgeSpacing.cardPadding)
    }

    /// Two tiles side by side, as Today's tile grid places them.
    private func tiles(_ first: ForgeTodayTile, _ second: ForgeTodayTile) -> some View {
        HStack(spacing: ForgeSpacing.cardGap) {
            first
            second
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A card with a title, a line of text, a quiet line and the main button.
    private func textCard(title: LocalizedStringKey, line: LocalizedStringKey, button: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
            Text(line).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            Text("You slept well.").font(ForgeFont.caption).foregroundStyle(ForgeColor.tertiary)
            NoopButton(button, systemImage: "play.fill") {}
                .padding(.top, 6)
        }
        .forgeCard(radius: ForgeRadius.card, padding: ForgeSpacing.cardPadding)
    }

    private static let trendUp: [Double] = [52, 55, 53, 58, 57, 60, 62]
    private static let trendDown: [Double] = [58, 57, 58, 56, 55, 55, 54]
}

/// The tab bar as the theme dresses the system's (`ForgeTabBarAppearance`): the canvas at the bar's fill, its
/// hairline, the labels in the caption face, the chosen tab in its tint (`ForgeColor.tabTint`).
struct ThemePreviewTabBar: View {
    let selected: ForgeTab
    let bottomInset: CGFloat
    /// The page in the free place, the wearer's own unless a preview shows another (`AppTabs`).
    var free: AppPages.ID = AppTabs.chosen(UserDefaults.standard.string(forKey: AppTabs.storageKey), coachOn: CoachFeaturePrefs.isEnabled)

    /// The tabs in the shell's order (`RootTabView`); `.nutrition` is the free place.
    private static let order: [ForgeTab] = [.today, .training, .nutrition, .sleep, .health]

    private func title(_ tab: ForgeTab) -> LocalizedStringKey {
        switch tab {
        case .today: return "Today"
        case .training: return "Training"
        case .nutrition: return free.tabTitle
        case .sleep: return "Sleep"
        case .health: return "Health"
        }
    }

    /// The shell's symbol; filled for the chosen tab as the system bar shows it, where a filled form exists.
    private func symbol(_ tab: ForgeTab) -> String {
        switch tab {
        case .today: return "sun.max"
        case .training: return "figure.run"
        case .nutrition: return free.symbol
        case .sleep: return "moon"
        case .health: return "heart"
        }
    }

    var body: some View {
        let bar = ThemeStore.current.resolvedTabBar
        let chrome = ThemeStore.current.resolvedChrome
        HStack(spacing: 0) {
            ForEach(Self.order, id: \.self) { tab in
                let chosen = tab == selected
                VStack(spacing: 3) {
                    Image(systemName: symbol(tab))
                        .symbolVariant(chosen ? .fill : .none)
                        .font(.system(size: 21, weight: .medium))
                        .frame(height: 26)
                    Text(title(tab))
                        .font(ThemeFonts.font(.caption, style: .caption2, defaultWeight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(chosen ? ForgeColor.tabTint(tab == .nutrition ? free.forgeTab : tab) : ForgeColor.secondary)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, bottomInset)
        .background(ForgeColor.canvas.opacity(bar.fillOpacity ?? 0.94))
        .overlay(alignment: .top) {
            Rectangle().fill(chrome.tabBarBorder.color.opacity(bar.strokeOpacity ?? 0.3)).frame(height: 0.5)
        }
    }
}
#endif
