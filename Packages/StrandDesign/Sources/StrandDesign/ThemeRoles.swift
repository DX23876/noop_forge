import SwiftUI

// MARK: - How a theme draws the building blocks
//
// The optional groups `charts`, `sleepStages`, `rating`, `header` and `night` of a theme (`Themes/SCHEMA.md`): they say
// how a chart, a night's stages, a rating, the main figure and the top of the Sleep page are drawn, never where they
// stand or whether a number shows. Every default (`ThemeDefaults`, generated) is the drawing before these groups, and
// the shipped design never reads them.
//
// Analysis migration required: no. Themes change how the app looks, never a stored value.

private func held(_ v: Double, in r: ClosedRange<Double>) -> Double { min(max(v, r.lowerBound), r.upperBound) }

// MARK: Charts

/// The colour of a chart's main line.
public enum ThemeLineInk: String, Codable, Sendable, CaseIterable {
    /// The colour of what it shows.
    case data
    /// The main text colour; the newest point and the fill under the line keep the data colour.
    case neutral
}

/// How an estimated stretch differs from a measured one: always by its shape, so it shows without colour too.
public enum ThemeEstimateMark: String, Codable, Sendable, CaseIterable {
    case dashed, dotted
}

/// How every chart is drawn (`ChartLook` is the one place that reads it).
public struct ThemeCharts: Hashable, Codable, Sendable {
    public let line: ThemeLineInk
    public let lineWidth: Double
    /// Whether the newest reading has a dot of its own.
    public let endPoint: Bool
    /// The grid's line width; 0 draws no grid.
    public let gridWidth: Double
    /// How strongly the usual range stands behind a line.
    public let rangeOpacity: Double
    /// How strongly past days stand beside today.
    public let pastOpacity: Double
    /// The corners of bars; nil keeps each chart's own.
    public let barRadius: Double?
    public let estimated: ThemeEstimateMark

    public init(line: ThemeLineInk = ThemeDefaults.Charts.line, lineWidth: Double = ThemeDefaults.Charts.lineWidth,
                endPoint: Bool = ThemeDefaults.Charts.endPoint, gridWidth: Double = ThemeDefaults.Charts.gridWidth,
                rangeOpacity: Double = ThemeDefaults.Charts.rangeOpacity,
                pastOpacity: Double = ThemeDefaults.Charts.pastOpacity,
                barRadius: Double? = ThemeDefaults.Charts.barRadius,
                estimated: ThemeEstimateMark = ThemeDefaults.Charts.estimated) {
        self.line = line
        self.lineWidth = lineWidth
        self.endPoint = endPoint
        self.gridWidth = gridWidth
        self.rangeOpacity = rangeOpacity
        self.pastOpacity = pastOpacity
        self.barRadius = barRadius
        self.estimated = estimated
    }

    private enum CodingKeys: String, CodingKey {
        case line, lineWidth, endPoint, gridWidth, rangeOpacity, pastOpacity, barRadius, estimated
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ThemeDefaults.Charts.self
        self.init(line: try c.decodeIfPresent(ThemeLineInk.self, forKey: .line) ?? d.line,
                  lineWidth: try c.decodeIfPresent(Double.self, forKey: .lineWidth) ?? d.lineWidth,
                  endPoint: try c.decodeIfPresent(Bool.self, forKey: .endPoint) ?? d.endPoint,
                  gridWidth: try c.decodeIfPresent(Double.self, forKey: .gridWidth) ?? d.gridWidth,
                  rangeOpacity: try c.decodeIfPresent(Double.self, forKey: .rangeOpacity) ?? d.rangeOpacity,
                  pastOpacity: try c.decodeIfPresent(Double.self, forKey: .pastOpacity) ?? d.pastOpacity,
                  barRadius: try c.decodeIfPresent(Double.self, forKey: .barRadius) ?? d.barRadius,
                  estimated: try c.decodeIfPresent(ThemeEstimateMark.self, forKey: .estimated) ?? d.estimated)
    }

    public static let standard = ThemeCharts()

    /// The charts the new design draws with now; the standard ones in the shipped design.
    public static var active: ThemeCharts { NoopVisualStyle.skin == .forge ? ThemeStore.current.charts : .standard }

    func clamped() -> ThemeCharts {
        ThemeCharts(line: line, lineWidth: held(lineWidth, in: ThemeLimits.chartLineWidth), endPoint: endPoint,
                    gridWidth: held(gridWidth, in: ThemeLimits.chartGridWidth),
                    rangeOpacity: held(rangeOpacity, in: ThemeLimits.chartRangeOpacity),
                    pastOpacity: held(pastOpacity, in: ThemeLimits.chartPastOpacity),
                    barRadius: barRadius.map { held($0, in: ThemeLimits.chartBarRadius) }, estimated: estimated)
    }
}

// MARK: Sleep stages

/// The second mark that tells sleep stages apart without colour.
public enum ThemeStageMark: String, Codable, Sendable, CaseIterable {
    /// Colour alone (a chart with a lane per stage tells them apart by the lane).
    case plain
    /// Each stage at its own height, awake the tallest, deep the lowest.
    case height
    /// A pattern over each stage: awake crossed, REM slanted, light dotted, deep solid.
    case pattern
}

/// The four stage colours, always as a set.
public struct ThemeStageColors: Hashable, Codable, Sendable {
    public let awake, rem, light, deep: ThemeColorPair

    public init(awake: ThemeColorPair, rem: ThemeColorPair, light: ThemeColorPair, deep: ThemeColorPair) {
        self.awake = awake
        self.rem = rem
        self.light = light
        self.deep = deep
    }

    public subscript(stage: SleepStage) -> ThemeColorPair {
        switch stage {
        case .awake: return awake
        case .rem: return rem
        case .light: return light
        case .deep: return deep
        }
    }
}

/// How a night's stages are drawn. Nil colours keep the chart style's.
public struct ThemeSleepStages: Hashable, Codable, Sendable {
    public let colors: ThemeStageColors?
    public let mark: ThemeStageMark

    public init(colors: ThemeStageColors? = nil, mark: ThemeStageMark = ThemeDefaults.stageMark) {
        self.colors = colors
        self.mark = mark
    }

    private enum CodingKeys: String, CodingKey { case colors, mark }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(colors: try c.decodeIfPresent(ThemeStageColors.self, forKey: .colors),
                  mark: try c.decodeIfPresent(ThemeStageMark.self, forKey: .mark) ?? ThemeDefaults.stageMark)
    }

    public static let standard = ThemeSleepStages()

    public static var active: ThemeSleepStages {
        NoopVisualStyle.skin == .forge ? ThemeStore.current.sleepStages : .standard
    }

    /// The active theme's colour for `stage`, nil to keep the chart style's.
    static func activeColor(_ stage: SleepStage) -> Color? { active.colors?[stage].color }
}

public extension ThemeStageMark {
    /// How much of a strip's height `stage` fills.
    func share(of stage: SleepStage) -> CGFloat {
        guard self == .height else { return 1 }
        switch stage {
        case .awake: return 1
        case .rem: return 0.8
        case .light: return 0.6
        case .deep: return 0.4
        }
    }

    /// The lines over `stage` in a block of `size`, empty where the mark or the stage has none.
    func pattern(_ stage: SleepStage, in size: CGSize) -> Path {
        var path = Path()
        guard self == .pattern else { return path }
        let step: CGFloat = 5, h = size.height
        func slant(_ up: Bool) {
            for x in stride(from: -h, to: size.width, by: step) {
                path.move(to: CGPoint(x: x, y: up ? h : 0))
                path.addLine(to: CGPoint(x: x + h, y: up ? 0 : h))
            }
        }
        switch stage {
        case .awake:
            slant(true)
            slant(false)
        case .rem: slant(true)
        case .light:
            for x in stride(from: step / 2, to: size.width, by: step) {
                path.addEllipse(in: CGRect(x: x - 0.75, y: h / 2 - 0.75, width: 1.5, height: 1.5))
            }
        case .deep: break
        }
        return path
    }
}

/// One stage's block in a strip: its colour, at the height or under the pattern the active theme marks it with, or `mark`
/// for a picture of one kind.
public struct ThemeStageBlock: View {
    private let stage: SleepStage
    private let radius: CGFloat
    private let pictured: ThemeStageMark?

    public init(_ stage: SleepStage, radius: CGFloat = 3, mark: ThemeStageMark? = nil) {
        self.stage = stage
        self.radius = radius
        pictured = mark
    }

    public var body: some View {
        let mark = pictured ?? ThemeSleepStages.active.mark
        let shape = RoundedRectangle(cornerRadius: radius)
        if mark == .plain {
            shape.fill(StrandPalette.sleepStageColor(stage))
        } else {
            GeometryReader { geo in
                let size = CGSize(width: geo.size.width, height: geo.size.height * mark.share(of: stage))
                shape.fill(StrandPalette.sleepStageColor(stage))
                    .overlay { mark.pattern(stage, in: size).stroke(StrandPalette.surfaceRaised, lineWidth: 1).clipShape(shape) }
                    .frame(height: size.height)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }
}

// MARK: Rating

/// Five steps from low to high for any measured value. A step always comes with its place on the ladder
/// (`ThemeRatingStep.place`, 1 to 5): a second mark, so it is never told by colour alone.
public enum ThemeRatingStep: Int, CaseIterable, Sendable {
    case veryLow = 1, low, middle, high, veryHigh

    /// The step's place, 1 to 5, to draw or to say beside its colour.
    public var place: Int { rawValue }

    /// The step `value` falls in when `range` is cut into five equal parts; values outside take the end steps. Nil
    /// for a value or range that is not a number.
    public init?(_ value: Double, in range: ClosedRange<Double>) {
        let span = range.upperBound - range.lowerBound
        guard value.isFinite, span.isFinite, span > 0 else { return nil }
        self = Self.allCases[min(4, max(0, Int((value - range.lowerBound) / span * 5)))]
    }
}

/// The five steps' colours, apart from the colours of Charge, Effort and Rest: what they rate may be any of them.
public struct ThemeRating: Hashable, Codable, Sendable {
    public let veryLow, low, middle, high, veryHigh: ThemeColorPair

    public init(veryLow: ThemeColorPair, low: ThemeColorPair, middle: ThemeColorPair, high: ThemeColorPair,
                veryHigh: ThemeColorPair) {
        self.veryLow = veryLow
        self.low = low
        self.middle = middle
        self.high = high
        self.veryHigh = veryHigh
    }

    public subscript(step: ThemeRatingStep) -> ThemeColorPair {
        switch step {
        case .veryLow: return veryLow
        case .low: return low
        case .middle: return middle
        case .high: return high
        case .veryHigh: return veryHigh
        }
    }

    public static var active: ThemeRating {
        NoopVisualStyle.skin == .forge ? ThemeStore.current.rating : ThemeDefaults.rating
    }
}

// MARK: Header

/// What stands behind the main figure at the top of a page.
public enum ThemeHeaderSurface: String, Codable, Sendable, CaseIterable {
    /// The page itself.
    case plain
    /// The theme's card.
    case card
    /// A wash of the page's own colour.
    case tint
}

/// How wide a figure's digits are drawn. Only the system's face has widths; a theme's own family keeps its own.
public enum ThemeFigureWidth: String, Codable, Sendable, CaseIterable {
    case compressed, condensed, standard, expanded

    public var fontWidth: Font.Width {
        switch self {
        case .compressed: return .compressed
        case .condensed: return .condensed
        case .standard: return .standard
        case .expanded: return .expanded
        }
    }
}

/// How Today's header sets the three scores.
public enum ThemeHeaderScores: String, Codable, Sendable, CaseIterable {
    /// Three equal rings.
    case rings
    /// One large ring between two small ones.
    case large
    /// Three bars, each over the wearer's usual range.
    case bars
    /// Last night in a sentence, the three figures under it.
    case sentence
    /// One very large figure with the other two beside it, each over its usual range, free on the page.
    case figures

    /// The wearer's own choice, stored under this key on both phones and carried in the backup.
    public static let storageKey = "today.header"

    /// The wearer's choice, else what the active theme proposes. A choice therefore outlives a change of theme.
    public static func resolve(_ stored: String?, proposed: ThemeHeaderScores = ThemeHeader.active.scores) -> ThemeHeaderScores {
        stored.flatMap(ThemeHeaderScores.init(rawValue:)) ?? proposed
    }
}

/// The order the three scores stand in at the top of Today, the wearer's own (tester wish, 2026-12-27). With one large
/// ring the first is the large one and the other two stand left and right of it. Android: `TodayScoreOrder`;
/// `Tools/test_free_tab.py` holds the key and the default of the two against each other.
public enum TodayScoreOrder {
    /// Stored under this key on both phones and carried in the backup, as "effort,charge,rest".
    public static let storageKey = "today.scoreOrder"
    public static let standard: [OrganicScoreMetric] = [.charge, .effort, .rest]

    /// Every order there is, the standard one first.
    public static let all: [[OrganicScoreMetric]] = standard.flatMap { first in
        standard.filter { $0 != first }.flatMap { second in
            standard.filter { $0 != first && $0 != second }.map { [first, second, $0] }
        }
    }

    /// The stored order; anything that does not name each score once leaves the standard one.
    public static func resolve(_ stored: String?) -> [OrganicScoreMetric] {
        let named = (stored ?? "").split(separator: ",").compactMap { OrganicScoreMetric(rawValue: String($0)) }
        return all.contains(named) ? named : standard
    }

    public static func word(_ order: [OrganicScoreMetric]) -> String { order.map(\.rawValue).joined(separator: ",") }
}

/// The main figure at the top of a page. `StrandFont.heroNumber`, `StrandFont.display` and `themeHeaderSurface` read it.
public struct ThemeHeader: Hashable, Codable, Sendable {
    public let surface: ThemeHeaderSurface
    /// The main figure's weight; nil keeps the figure role's.
    public let figureWeight: ThemeFontWeight?
    public let figureWidth: ThemeFigureWidth
    /// How the theme proposes to set Today's scores, until the wearer chooses (`ThemeHeaderScores.resolve`).
    public let scores: ThemeHeaderScores

    public init(surface: ThemeHeaderSurface = ThemeDefaults.Header.surface,
                figureWeight: ThemeFontWeight? = ThemeDefaults.Header.figureWeight,
                figureWidth: ThemeFigureWidth = ThemeDefaults.Header.figureWidth,
                scores: ThemeHeaderScores = ThemeDefaults.Header.scores) {
        self.surface = surface
        self.figureWeight = figureWeight
        self.figureWidth = figureWidth
        self.scores = scores
    }

    private enum CodingKeys: String, CodingKey { case surface, figureWeight, figureWidth, scores }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ThemeDefaults.Header.self
        self.init(surface: try c.decodeIfPresent(ThemeHeaderSurface.self, forKey: .surface) ?? d.surface,
                  figureWeight: try c.decodeIfPresent(ThemeFontWeight.self, forKey: .figureWeight) ?? d.figureWeight,
                  figureWidth: try c.decodeIfPresent(ThemeFigureWidth.self, forKey: .figureWidth) ?? d.figureWidth,
                  scores: try c.decodeIfPresent(ThemeHeaderScores.self, forKey: .scores) ?? d.scores)
    }

    public static let standard = ThemeHeader()

    public static var active: ThemeHeader { NoopVisualStyle.skin == .forge ? ThemeStore.current.header : .standard }

    /// `font`, a main figure's, at the theme's weight and width; exactly `font` while the theme sets neither.
    public func figure(_ font: Font) -> Font {
        var drawn = font
        if let figureWeight { drawn = drawn.weight(figureWeight.fontWeight) }
        if figureWidth != .standard { drawn = drawn.width(figureWidth.fontWidth) }
        return drawn
    }
}

public extension View {
    /// The surface the active theme lays behind a page's main figure: nothing at all by default, else its card or a
    /// wash of `tint`, each with room around the figure.
    @ViewBuilder func themeHeaderSurface(tint: Color, padding: CGFloat = 16) -> some View {
        let shape = RoundedRectangle(cornerRadius: CGFloat(ThemeStore.current.radii.card), style: .continuous)
        switch ThemeHeader.active.surface {
        case .plain: self
        case .card: self.padding(padding).background { shape.fill(NoopVisualStyle.themed(\.surface)) }
        case .tint: self.padding(padding).background { shape.fill(tint.opacity(0.12)) }
        }
    }
}

// MARK: Night

/// How the top of the Sleep page is drawn.
public enum ThemeNightTop: String, Codable, Sendable, CaseIterable {
    /// Each phone's own drawing from before the key.
    case standard
    /// The page's ground and nothing else.
    case plain
    /// The night sky.
    case sky
    /// The theme's background scene; the sky under a theme without one (`drawn(sceneAvailable:)`).
    case scene

    /// What is drawn when a scene may be missing: a theme can name `scene` and no background scene.
    public func drawn(sceneAvailable: Bool) -> ThemeNightTop { self == .scene && !sceneAvailable ? .sky : self }
}

/// The night role: the top of the Sleep page.
public struct ThemeNight: Hashable, Codable, Sendable {
    public let top: ThemeNightTop

    public init(top: ThemeNightTop = ThemeDefaults.Night.top) { self.top = top }

    private enum CodingKeys: String, CodingKey { case top }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(top: try c.decodeIfPresent(ThemeNightTop.self, forKey: .top) ?? ThemeDefaults.Night.top)
    }

    public static let standard = ThemeNight()

    /// The top the new design draws now, with the sky already in place of a scene the theme does not have.
    public static var activeTop: ThemeNightTop {
        guard NoopVisualStyle.skin == .forge else { return .standard }
        return ThemeStore.current.night.top.drawn(sceneAvailable: ThemeBackdropKind.active.scene != nil)
    }
}

// MARK: Corner steps

/// The four named corners new code draws with; the fourteen older radii stay for the pages that name them. A theme
/// file may write these four alone (`radii.small`, `Themes/SCHEMA.md`).
public enum ThemeCorner: String, CaseIterable, Sendable {
    /// A mark, a badge, a chip.
    case small
    /// A field, a button, a block inside a card.
    case control
    case card
    /// A sheet, a dialog, a large picture.
    case sheet
}

public extension ThemeRadii {
    subscript(corner: ThemeCorner) -> Double {
        switch corner {
        case .small: return s
        case .control: return control
        case .card: return card
        case .sheet: return sheet
        }
    }
}
