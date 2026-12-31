#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics

/// Shared building blocks of the redesigned tabs: an inset group of rows, a row with an icon tile, a
/// metric tile with a small trend line, and a status badge. All colours come from `ForgeColor`.

/// A rounded group of rows (iOS inset-grouped look on a Forge card). Rows are separated with
/// `ForgeRowDivider`.
struct ForgeGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .forgeCard(radius: ForgeRadius.card, padding: 0)
    }
}

/// A photo at the head of a page, a card's width and corners, shown from its top. Decorative, so VoiceOver passes it by.
struct ForgePagePhoto: View {
    let name: String
    var height: CGFloat = 150

    var body: some View {
        GoalHeroImage(name: name)
            .frame(height: height)
            .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
    }
}

/// The inset hairline between two `ForgeRow`s, aligned with the row titles: 66 beside the tinted circle, 56 beside a
/// plain mark (16 of padding, its 28, 12 of gap), `menuInset` beside a menu tile.
struct ForgeRowDivider: View {
    var inset: CGFloat = 66

    /// Beside a menu row's tile: 16 of padding, the tile, 12 of gap.
    static let menuInset: CGFloat = 16 + MenuSymbolTile.rowSize + 12

    var body: some View {
        Rectangle().fill(ForgeColor.separator).frame(height: 0.5).padding(.leading, inset)
    }
}

/// The iOS Settings tile: a glyph on a rounded square of its colour, for Settings rows and page badges. Drawn by the
/// one menu tile (`MenuSymbolTile`), so these tiles and the menus' cannot drift apart; a quiet page shows the symbol
/// alone in its colour.
struct ForgeSymbolTile: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 34
    @Environment(\.forgeQuietSymbols) private var quiet

    var body: some View {
        if quiet {
            Image(systemName: symbol)
                .font(.system(size: size * 0.55, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size * 0.8)
                .accessibilityHidden(true)
        } else {
            MenuSymbolTile(symbol: symbol, tint: tint, size: size, followsColourSwitch: false)
        }
    }
}

/// One row: coloured icon tile, title with an optional subtitle, an optional value and a chevron.
struct ForgeRow: View {
    let systemImage: String
    let tint: Color
    let title: String
    var subtitle: String? = nil
    var value: String? = nil
    var unit: String? = nil
    /// The value is a word ("Allowed"), not a figure: small and grey on one line, so it never outweighs the name.
    var valueIsWord = false
    var showsChevron = true
    /// The denser iOS Settings look: smaller icon tile, regular-weight title.
    var compact = false
    /// The symbol alone in its colour, as the Health tab's focus tiles above it (owner, 2026-11-28).
    var plainMark = false
    /// A menu row (owner, 2026-12-18): the symbol on the shared menu tile in this hue, which also follows the "App
    /// icon colours" switch, in place of `tint`.
    var menuRole: AppleInspiredColorRole? = nil
    /// The plain mark's symbol and frame, grown with the text size beside them. Not private: a private stored
    /// property would make the memberwise initialiser every caller uses private too.
    @ScaledMetric(relativeTo: .callout) var plainMarkSize: CGFloat = 20
    @ScaledMetric(relativeTo: .callout) var plainMarkFrame: CGFloat = 28

    var body: some View {
        HStack(spacing: 12) {
            // One mark for list rows (design review 2026-11-28, "ein Symbol-Stil"): the symbol alone in its colour,
            // as the Health tab's focus tiles and Apple Health (owner 2026-11-28: white glyphs on coloured squares
            // in every row read as generated art). Settings rows keep the iOS Settings tile. The tinted circle is
            // gone; `plainMark` is now every list row's look and stays only so callers need not change.
            Group {
                if let menuRole {
                    MenuSymbolTile(symbol: systemImage, role: menuRole)
                } else if compact {
                    ForgeSymbolTile(symbol: systemImage, tint: tint, size: 28)
                } else {
                    Image(systemName: systemImage)
                        .font(.system(size: plainMarkSize, weight: .semibold))
                        .foregroundStyle(tint)
                        .frame(width: plainMarkFrame, height: plainMarkFrame)
                        .accessibilityHidden(true)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(.callout, weight: compact ? .regular : .semibold))
                    .foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle {
                    Text(subtitle).font(.system(compact ? .caption : .footnote)).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if let value, valueIsWord {
                Text(value).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .lineLimit(1).fixedSize()
            } else if let value {
                // One line, "1.7 L", as every other figure with a unit.
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text.forgeFigure(value, 19).foregroundStyle(ForgeColor.text)
                    if let unit {
                        Text(unit).font(ForgeFont.unit(figure: 19))
                            .foregroundStyle(ForgeColor.secondary.forgeUnit)
                    }
                }
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, compact ? 8 : 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A small status word in a capsule: in range (charge colour), off range (effort colour) or neutral.
struct ForgeBadge: View {
    enum Tone { case good, attention, neutral }
    let text: String
    let tone: Tone
    @Environment(\.forgeQuietSymbols) private var quiet

    var body: some View {
        // Off range takes the theme's warning chrome (`palette.status.warning`) where it has one.
        let color: Color = switch tone {
        case .good: ForgeColor.goodInk.legibleOnWash(ForgeOpacity.wash)
        case .attention: ThemePalette.warning(or: ForgeColor.effortInk).legibleOnWash(ForgeOpacity.wash)
        case .neutral: ForgeColor.secondary
        }
        let fill: Color = switch tone {
        case .good: ForgeColor.good.opacity(ForgeOpacity.wash)
        case .attention: ThemePalette.warning(or: ForgeColor.effort).opacity(ForgeOpacity.wash)
        case .neutral: ForgeColor.fill
        }
        // The verdict is never cut (review 2026-12-17: "Abseits der …" at the largest text size). It stays one capsule
        // while it fits and wraps onto more lines in a rounded box once it does not; the figure above it may shrink,
        // the verdict may not.
        ViewThatFits(in: .horizontal) {
            label(color).lineLimit(1).fixedSize()
                .padding(.horizontal, quiet ? 0 : 8).padding(.vertical, quiet ? 0 : 4)
                .background(Capsule().fill(quiet ? Color.clear : fill))
            label(color).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, quiet ? 0 : 8).padding(.vertical, quiet ? 0 : 4)
                .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(quiet ? Color.clear : fill))
        }
    }

    private func label(_ color: Color) -> some View {
        Text(text)
            .font(ForgeFont.text(.caption, .semibold))
            .foregroundStyle(color)
            .multilineTextAlignment(.leading)
    }
}

/// A metric tile for two-column grids: label, large value with unit, a trend line and a badge.
struct ForgeMetricTile: View {
    let label: String
    let value: String?
    let unit: String
    var trend: [Double]? = nil
    var tint: Color = ForgeColor.accent
    var badge: (text: String, tone: ForgeBadge.Tone)? = nil
    /// Day bars (Monday first) instead of a trend line; the last non-zero bar is drawn full strength.
    var bars: [Double]? = nil
    /// Small labels under the chart (weekday initials), as in the prototype's tiles.
    var axisLabels: [String]? = nil
    /// Three to a row the tile carries no badge, so it need not keep the room for one.
    var minHeight: CGFloat = 132
    /// A quiet line under the figure: which night it is from, or the last figure and its night under a dash.
    var note: String? = nil
    /// The tile's first read has not finished (W2-7): a quiet bar stands in the figure's place, not a dash.
    var loading = false

    var body: some View {
        let phase = LoadPhase.of(read: !loading, hasValue: value != nil)
        VStack(alignment: .leading, spacing: 6) {
            // Two lines before an ellipsis: a long German name ("Herzfrequenzvariabilität") read cut in a half-width
            // tile (design review 2026-11-28).
            Text(label).font(ForgeFont.text(.footnote, .medium)).foregroundStyle(ForgeColor.secondary)
                .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
            if phase == .loading {
                LoadingBar(width: 64, height: 24).padding(.vertical, 5)
                    .accessibilityElement()
                    .accessibilityLabel(Text("loading"))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text.forgeFigure(value ?? "–", 22).foregroundStyle(ForgeColor.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if value != nil, !unit.isEmpty {
                        Text(unit).font(ForgeFont.unit(figure: 22))
                            .foregroundStyle(ForgeColor.secondary.forgeUnit)
                    }
                }
            }
            if let note {
                Text(note).font(ForgeFont.text(.caption)).foregroundStyle(ForgeColor.tertiary)
                    .lineLimit(2).minimumScaleFactor(0.85).fixedSize(horizontal: false, vertical: true)
            }
            if let bars, bars.contains(where: { $0 > 0 }) {
                let top = max(bars.max() ?? 1, 1)
                let lastIndex = bars.lastIndex(where: { $0 > 0 })
                HStack(alignment: .bottom, spacing: 4) {
                    ForEach(Array(bars.enumerated()), id: \.offset) { i, v in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(tint.opacity(i == lastIndex ? 1 : 0.45))
                            .frame(height: max(3, 30 * v / top))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 30, alignment: .bottom)
                .accessibilityHidden(true)
            } else if value != nil, let trend, trend.count > 1 {
                // No curve under a missing value: "No data" over a drawn line says two things at once.
                Sparkline(values: TileTrendLine.eased(trend), gradient: Gradient(colors: [tint.opacity(0.3), tint]),
                          lineWidth: 1.75, showsArea: false)
                    .frame(height: 30)
                    .accessibilityHidden(true)
            } else {
                // Keeps a tile without a chart level with its neighbour, without growing past it.
                Color.clear.frame(height: 30)
            }
            if let axisLabels, value != nil, (bars != nil || (trend?.count ?? 0) > 1) {
                HStack(spacing: 0) {
                    ForEach(Array(axisLabels.enumerated()), id: \.offset) { _, label in
                        Text(label).font(ForgeFont.text(.caption2)).foregroundStyle(ForgeColor.tertiary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityHidden(true)
            }
            if let badge { ForgeBadge(text: badge.text, tone: badge.tone) }
        }
        .frame(maxWidth: .infinity, minHeight: max(0, minHeight - 32), alignment: .topLeading)
        .forgeCard(radius: ForgeRadius.card, padding: 16, wash: tint)
        .accessibilityElement(children: .combine)
    }
}

/// The hero of a tab under the large title: a small overline and one large answer.
struct ForgeTabHero<Accessory: View>: View {
    let overline: String
    let headline: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(overline).font(ForgeFont.text(.subheadline, .medium)).foregroundStyle(ForgeColor.secondary)
            Text(headline).font(ForgeFont.text(.title2, .bold)).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            accessory()
        }
    }
}

extension ForgeTabHero where Accessory == EmptyView {
    init(overline: String, headline: String) {
        self.init(overline: overline, headline: headline, accessory: { EmptyView() })
    }
}
/// What a factor did to a score, said as what it means and not as a direction: a resting heart rate that fell and an
/// HRV that rose both "help", so an arrow up or down would contradict one of them.
struct ForgeDirection: View {
    let delta: Int

    var body: some View {
        let (icon, word, color): (String, String, Color) = delta > 0
            ? ("checkmark.circle.fill", String(localized: "helps"), ForgeColor.goodInk)
            : delta < 0 ? ("minus.circle.fill", String(localized: "holds back"), ForgeColor.effortInk)
                        : ("circle", String(localized: "neutral"), ForgeColor.secondary)
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(.footnote, weight: .semibold))
            Text(word).font(ForgeFont.overDate)
        }
        .foregroundStyle(color)
        .fixedSize()
    }
}

/// Heart-rate zones of a session as one bar over the full width, from the zone shares the session stored, and the zone
/// it stayed in longest in words. Five names never fitted under parts of such different widths, so the others are on the
/// workout's page and read out here.
struct ForgeZoneBar: View {
    let percents: [Double]
    let minutes: Double

    var body: some View {
        // A zone the session never reached has no part.
        let parts = percents.enumerated().filter { $0.element > 0 }.map { (zone: $0.offset + 1, share: $0.element) }
        VStack(alignment: .leading, spacing: 6) {
            ForgeShareRow(shares: parts.map(\.share), spacing: 3, minimum: 4) {
                ForEach(parts, id: \.zone) { part in
                    Capsule().fill(StrandPalette.hrZoneColor(part.zone)).frame(maxWidth: .infinity).frame(height: 7)
                }
            }
            if let longest = parts.max(by: { $0.share < $1.share }) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Circle().fill(StrandPalette.hrZoneColor(longest.zone)).frame(width: 7, height: 7)
                    Text("Longest zone: \(LiveHeartRateStyle.zoneName(longest.zone)), \(time(longest.share)) min")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Heart rate zones"))
        .accessibilityValue(Text(verbatim: parts.map {
            LiveHeartRateStyle.zoneName($0.zone) + " " + String(localized: "\(time($0.share)) min")
        }.joined(separator: ", ")))
    }

    /// The minutes of a share: shares are of the whole session, so time under the first zone stays out.
    private func time(_ share: Double) -> Int { Int((minutes * share / 100).rounded()) }
}

/// A night's stage shares as one strip in the stage colours (deep, light, REM, awake).
struct ForgeStageStrip: View {
    let deep: Double
    let rem: Double
    let light: Double
    let awake: Double

    var body: some View {
        // The stage colours of the Sleep page and of every legend beside a strip, as Android draws it. Tones of
        // Rest were tried here, but the legend under the Last night widget named the stages in their own colours,
        // so a dot and its bar disagreed (light was teal in the legend and pale violet in the bar).
        // `ThemeStageBlock` draws them, with the second mark a theme may ask for.
        let parts: [(Double, SleepStage)] = [(deep, .deep), (light, .light), (rem, .rem), (awake, .awake)]
        let total = max(parts.map(\.0).reduce(0, +), 1)
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    if part.0 > 0 {
                        ThemeStageBlock(part.1)
                            .frame(width: max(3, (geo.size.width - 6) * part.0 / total))
                    }
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
/// Charge, Effort and Rest of one day as three small concentric rings (outer to inner), each filled to
/// its stored value on the 0 to 100 axis.
struct ForgeMiniRings: View {
    let charge: Double?
    let effort: Double?
    let rest: Double?

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let line = side * 0.12
            ZStack {
                ring(charge, ForgeColor.charge, inset: line / 2, line: line)
                ring(effort, ForgeColor.effort, inset: line * 1.6, line: line)
                ring(rest, ForgeColor.rest, inset: line * 2.7, line: line)
            }
            .frame(width: side, height: side)
        }
        .accessibilityHidden(true)
    }

    private func ring(_ value: Double?, _ color: Color, inset: CGFloat, line: CGFloat) -> some View {
        // The theme's ring style; the standard one (Colorful) draws as before.
        let style = ThemeRingStyle.active
        return ZStack {
            Circle().stroke(style.track(color.opacity(0.2)), lineWidth: style.lineWidth(line))
            Circle().trim(from: 0, to: max(0, min(1, (value ?? 0) / 100)))
                .stroke(color, style: style.stroke(line))
                .rotationEffect(.degrees(-90))
        }
        .padding(inset)
    }
}

extension View {
    /// Runs a draw-in once the view is actually on screen. On a long tab the cards further down are built
    /// with the tab, so `onAppear` alone played their animation out of sight before anyone scrolled there.
    /// From iOS 18 the action waits until a third of the view is visible; iOS 17 keeps `onAppear`.
    @ViewBuilder func revealWhenVisible(_ action: @escaping () -> Void) -> some View {
        if #available(iOS 18.0, *) {
            onScrollVisibilityChange(threshold: 0.3) { visible in
                if visible { action() }
            }
        } else {
            onAppear(perform: action)
        }
    }
}

extension String {
    /// The text with a no-break space between a number and its percent sign ("about 10 % lighter"), so a line never
    /// breaks between the two in any font or language.
    var keepingPercentWithNumber: String {
        replacingOccurrences(of: "(\\d) +%", with: "$1\u{00A0}%", options: .regularExpression)
    }
}

extension View {
    /// Keeps every word of `text`, drawn in `font`, whole: the view is never laid out narrower than the widest word,
    /// so a narrow column cannot break a word in two ("measuremen / ts"). The view's own ideal width gives way to that
    /// floor, which lets a `ViewThatFits` choose a stacked layout when the words do not fit side by side.
    func keepingWordsWhole(_ text: String, font: Font) -> some View {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(words.enumerated()), id: \.offset) { _, word in Text(word).font(font).fixedSize() }
            }
            .frame(height: 0, alignment: .top)
            .hidden()
            .accessibilityHidden(true)
            self.frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .topLeading)
        }
    }
}
#endif

extension View {
    /// Tells a looping animation whether its view is in the scroll view's visible part. The page's scroll view does
    /// not build lazily, so a loop that does not ask keeps drawing frames far below the fold.
    func forgeTracksOnScreen(_ onScreen: Binding<Bool>) -> some View {
        onGeometryChange(for: Bool.self) { proxy in
            proxy.bounds(of: .scrollView)?.intersects(CGRect(origin: .zero, size: proxy.size)) ?? true
        } action: { onScreen.wrappedValue = $0 }
    }
}

extension View {
    /// On a scroll view whose content holds the living score rings: they rest while it moves (`ScoreRingHold`). Nothing
    /// before iOS 18, which cannot say whether a scroll view is moving.
    @ViewBuilder func holdsScoreRingsWhileScrolling() -> some View {
        if #available(iOS 18, *) {
            onScrollPhaseChange { _, phase in ScoreRingHold.shared.set(phase != .idle) }
                .onDisappear { ScoreRingHold.shared.set(false) }
        } else {
            self
        }
    }
}
