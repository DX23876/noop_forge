#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign
import WhoopStore

/// What Today's header shows, whatever way the scores stand.
struct ForgeTodayHeroFacts: Equatable {
    var charge: Double?
    /// On the stored 0 to 100 axis.
    var effortStored: Double?
    var rest: Double?
    /// Today's own Charge, nil for a carried one: the only one that sets an Effort target.
    var ownCharge: Double?
    var effortTarget: ClosedRange<Double>?
    var effortScale: EffortScale = .hundred
    /// Whose night a carried figure is.
    var chargeNight: String?
    var restNight: String?
    /// The figures are read; before that they are loading, not empty.
    var read = false
    /// The usual ranges and the sentence, for the kinds that show them.
    var words: TodayHeaderText.Reading?

    /// Effort as the header prints it, on the wearer's scale.
    var effort: Double? { effortStored.map { UnitFormatter.effortValue($0, scale: effortScale) } }
}

/// The three scores at the top of Today in the wearer's way (`ThemeHeaderScores`): three rings, one large ring between
/// two small ones, bars over the usual range, or last night as a sentence. Every kind shows all three figures, each
/// opens its own page. The card around them and the line under them are the caller's.
struct ForgeTodayHero: View {
    let facts: ForgeTodayHeroFacts
    let kind: ThemeHeaderScores
    /// The measured width of the row, which the tips of the message card are placed by.
    @Binding var rowWidth: CGFloat
    /// Off for a small picture of the header, where nothing opens and the rings stand still.
    var opens = true
    /// A fixed kind of ring, for a picture of a theme that brings its own. Without one the wearer's setting holds.
    var ringStyle: ScoreRingStyle?

    @AppStorage(ScoreRingStyle.storageKey) private var ringStyleRaw = ScoreRingStyle.followsTheme
    @AppStorage(TodayScoreOrder.storageKey) private var orderRaw = ""
    @Environment(\.dynamicTypeSize) private var typeSize

    /// How much of the shared ring layout's size Today draws (owner, 2026-12-18).
    static let ringScale: CGFloat = 0.88
    /// The large ring's part of the row, and a small one's.
    private static let largeShare: CGFloat = 0.46
    private static let smallShare: CGFloat = 0.27

    var body: some View {
        // Worked out here, once per change of the page: the clock's closure runs 60 times a second.
        let faces = self.faces
        Group {
            switch kind {
            case .rings: rings(faces)
            case .large: large(faces)
            case .bars: bars(faces)
            case .sentence: sentence(faces)
            case .figures: figures(faces)
            }
        }
        .frame(maxWidth: .infinity)
        .background(GeometryReader { geo in
            Color.clear
                .onAppear { rowWidth = geo.size.width }
                .onChange(of: geo.size.width) { _, w in rowWidth = w }
        })
        .padding(.vertical, 4)
    }

    /// Where the scores stand across the header, as parts of the row, for a tip that points at one. Nil where they do
    /// not stand beside each other: a tip there would point at nothing.
    static func places(_ kind: ThemeHeaderScores, order: [OrganicScoreMetric]) -> [OrganicScoreMetric: CGFloat]? {
        let spots: [CGFloat]
        switch kind {
        case .rings, .sentence: spots = [1 / 6, 0.5, 5 / 6]
        // The first is the large one in the middle.
        case .large: spots = [0.5, smallShare / 2, 1 - smallShare / 2]
        case .bars, .figures: return nil
        }
        return Dictionary(uniqueKeysWithValues: zip(order, spots))
    }

    /// The usual ranges and the sentence over what Today already read.
    static func words(night: ForgeRecentSleep.Night?, ownCharge: Double?, days: [DailyMetric],
                      rest: [(day: String, value: Double)], today: String) -> TodayHeaderText.Reading {
        TodayHeaderText.read(asleepMinutes: night.map { Int($0.asleepMinutes.rounded()) },
                             wakeDay: night.map { Repository.localDayKey($0.end) },
                             charge: ownCharge, days: days, rest: rest, today: today)
    }

    // MARK: The kinds

    private func rings(_ faces: [Face]) -> some View {
        // A little smaller than the shared layout (owner, 2026-12-18): the rings lead, but leave the page room.
        let diameter = LiquidHeroRingLayout.diameter(rowWidth: rowWidth) * Self.ringScale
        let hit = LiquidHeroRingLayout.hitDiameter(rowWidth: rowWidth) * Self.ringScale
        return clock { frame in
            HStack(alignment: .top, spacing: 0) {
                ForEach(faces) { face in
                    ringCell(face, frame: frame, diameter: diameter, hit: hit).frame(maxWidth: .infinity)
                }
            }
        }
    }

    /// The first of the wearer's order is the large one, the other two stand left and right of it.
    private func large(_ faces: [Face]) -> some View {
        let width = rowWidth > 0 ? rowWidth : 340
        let big = min(200, width * Self.largeShare)
        let small = min(112, width * Self.smallShare)
        return clock { frame in
            HStack(alignment: .bottom, spacing: 0) {
                ringCell(faces[1], frame: frame, diameter: small, hit: small).frame(width: width * Self.smallShare)
                ringCell(faces[0], frame: frame, diameter: big, hit: big)
                    .frame(maxWidth: .infinity)
                    .accessibilitySortPriority(1)
                ringCell(faces[2], frame: frame, diameter: small, hit: small).frame(width: width * Self.smallShare)
            }
        }
    }

    @ViewBuilder private func clock<Content: View>(@ViewBuilder _ content: @escaping (OrganicScoreFrame) -> Content) -> some View {
        if opens {
            OrganicScoreHeroClock(dataReady: facts.read || facts.effort != nil, content: content)
        } else {
            content(.still)
        }
    }

    private func bars(_ faces: [Face]) -> some View {
        VStack(spacing: 14) {
            ForEach(faces) { face in link(face) { bar(face) } }
        }
        .padding(.horizontal, 10)
    }

    private func bar(_ face: Face) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                name(face)
                Spacer(minLength: 8)
                Text(verbatim: face.printed).font(ForgeFont.figure(24)).foregroundStyle(ForgeColor.text)
            }
            ForgeUsualBar(value: face.stored, usual: face.usual, tint: tint(face))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let band = face.band { Text(verbatim: band) }
                Spacer(minLength: 0)
                if let usual = face.usualText { Text(verbatim: usual).multilineTextAlignment(.trailing) }
            }
            .font(ForgeFont.caption)
            .foregroundStyle(ForgeColor.secondaryOnPicture)
        }
        .contentShape(Rectangle())
    }

    private func sentence(_ faces: [Face]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            sleepLink {
                Text(verbatim: facts.words?.sentences.joined(separator: " ") ?? "")
                    .font(ForgeFont.text(.title3, .medium))
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(2...20)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    // Two empty lines until the first read, so the header does not grow under the page.
                    .accessibilityHidden(facts.words == nil)
            }
            .padding(.horizontal, 10)
            let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                                                   : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
            row {
                ForEach(faces) { face in
                    link(face) {
                        VStack(spacing: 2) {
                            HStack(spacing: 6) {
                                Circle().fill(tint(face)).frame(width: 8, height: 8)
                                Text(verbatim: face.printed).font(ForgeFont.figure(24)).foregroundStyle(ForgeColor.text)
                            }
                            name(face)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                }
            }
        }
        .padding(.top, 4)
    }

    /// The first of the wearer's order very large on the left, the other two beside it, each with its usual range.
    private func figures(_ faces: [Face]) -> some View {
        let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                                               : AnyLayout(HStackLayout(alignment: .top, spacing: 24))
        return row {
            link(faces[0]) { figure(faces[0], size: 96) }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilitySortPriority(1)
            VStack(alignment: .leading, spacing: 18) {
                link(faces[1]) { figure(faces[1], size: 34) }
                link(faces[2]) { figure(faces[2], size: 34) }
            }
            .frame(width: typeSize.isAccessibilitySize ? nil : 130, alignment: .leading)
        }
        .padding(.horizontal, 6)
    }

    private func figure(_ face: Face, size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            name(face)
            Text(verbatim: face.printed).font(ForgeFont.figure(size)).foregroundStyle(ForgeColor.text)
                .lineLimit(1).minimumScaleFactor(0.6)
            ForgeUsualBar(value: face.stored, usual: face.usual, tint: tint(face))
            if let band = face.band {
                Text(verbatim: band).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondaryOnPicture)
            }
        }
        .contentShape(Rectangle())
    }

    // MARK: Parts

    private func ringCell(_ face: Face, frame: OrganicScoreFrame, diameter: CGFloat, hit: CGFloat) -> some View {
        link(face) {
            VStack(spacing: 2) {
                ScoreRing(model: face.model, tint: face.tint, score: face.score, decimals: face.decimals, frame: frame,
                          diameter: diameter, hitDiameter: hit, style: ringStyle, loading: face.loading)
                    .frame(width: hit, height: diameter)
                name(face).padding(.top, 8)
                if let band = face.band {
                    Text(verbatim: band)
                        .font(ForgeFont.caption)
                        .foregroundStyle(ForgeColor.secondaryOnPicture)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, NoopMetrics.space1)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
    }

    /// The score's name in sentence case, grey, with a chevron: quiet beside the figure, and it says that it opens a
    /// page. Tracked capitals went in the calm-chrome round (2026-12-14).
    private func name(_ face: Face) -> some View {
        HStack(spacing: 4) {
            Text(face.label).font(ForgeFont.text(.subheadline, .medium))
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
        }
        // Over the page's photo: the picture-safe grey (Forge round 2026-12-17).
        .foregroundStyle(ForgeColor.secondaryOnPicture)
        .lineLimit(1).minimumScaleFactor(0.8)
    }

    /// The colour of a figure outside a ring: the one the ring would be drawn in, in either ring style.
    private func tint(_ face: Face) -> Color {
        ForgeScoreTint.shown(face.metric, score: face.score, style: ringStyle ?? ScoreRingStyle.resolve(ringStyleRaw))
    }

    @ViewBuilder private func link<Content: View>(_ face: Face, @ViewBuilder _ content: () -> Content) -> some View {
        let shown = Group {
            if opens {
                switch face.metric {
                case .charge: NavigationLink(value: ForgeRoute.charge) { content() }
                // The Effort page gets today's own Charge only: a carried night sets no target there either.
                case .effort: NavigationLink(value: ForgeRoute.effort(stored: facts.effortStored, charge: facts.ownCharge)) { content() }
                case .rest: NavigationLink(value: restRoute) { content() }
                }
            } else {
                content()
            }
        }
        shown
            .buttonStyle(LiquidPressStyle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(face.label))
            .accessibilityValue(Text(face.spoken))
            .accessibilityHint(Text("Opens the trend and readings"))
            .accessibilityAddTraits(.isButton)
    }

    private var restRoute: ForgeRoute { ForgeRoute.rest(facts.rest, carriedCaption: facts.restNight) }

    @ViewBuilder private func sleepLink<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if opens {
            NavigationLink(value: restRoute) { content() }.buttonStyle(LiquidPressStyle())
        } else {
            content()
        }
    }

    // MARK: The figures

    /// One score as every kind shows it, apart from the frame a ring is drawn at.
    private struct Face: Identifiable {
        let metric: OrganicScoreMetric
        let label: String
        /// On the wearer's scale, and on the stored 0 to 100 axis.
        let score: Double?
        let stored: Double?
        let tint: Color
        let decimals: Int
        let model: OrganicScoreVisualModel
        let printed: String
        let spoken: String
        let band: String?
        let usual: TodayHeaderText.Usual?
        let usualText: String?
        /// Before the first read (`LoadPhase.loading`): the ring draws its quiet track, no dash (wave 3).
        let loading: Bool
        var id: String { label }
    }

    /// The three scores in the wearer's order.
    private var faces: [Face] { TodayScoreOrder.resolve(orderRaw).map(face) }

    private func face(_ metric: OrganicScoreMetric) -> Face {
        let whoop = facts.effortScale == .whoop
        // Charge takes the colour of its band, as Liquid Today and the widgets draw it: the colour says how recovered,
        // not only which score.
        switch metric {
        case .charge:
            return face(.charge, label: DomainTheme.charge.productName, score: facts.charge, stored: facts.charge,
                        band: facts.charge.map { ChargeBand.of(score: $0).word.lowercased(with: AppLanguage.activeLocale) },
                        night: facts.chargeNight, usual: facts.words?.charge)
        case .effort:
            return face(.effort, label: DomainTheme.effort.productName, score: facts.effort, stored: facts.effortStored,
                        maxValue: whoop ? 21 : 100, decimals: whoop ? 1 : 0,
                        band: facts.effortTarget.flatMap { target in
                            facts.effortStored.map { ForgeToday.effortWord($0, target: target) }
                        }, usual: facts.words?.effort)
        case .rest:
            return face(.rest, label: DomainTheme.rest.productName, score: facts.rest, stored: facts.rest,
                        band: facts.rest.map { ForgeToday.restWord($0).lowercased(with: AppLanguage.activeLocale) },
                        night: facts.restNight, usual: facts.words?.rest)
        }
    }

    private func face(_ metric: OrganicScoreMetric, label: String, score: Double?, stored: Double?, maxValue: Double = 100,
                      decimals: Int = 0, band: String? = nil, night: String? = nil,
                      usual: TodayHeaderText.Usual?) -> Face {
        func printed(_ stored: Double) -> String {
            metric == .effort ? ForgeToday.effortText(stored, scale: facts.effortScale) : String(Int(stored.rounded()))
        }
        let usualText = usual.map { String(localized: "usually \(printed($0.low)) to \(printed($0.high))") }
        // The figure, its band word ("27 percent, low") and, for a carried figure, whose night it is.
        let known = score != nil
        let parts = [spoken(score: score, maxValue: maxValue, decimals: decimals), known ? band : nil, known ? night : nil,
                     kind == .bars ? usualText : nil].compactMap { $0 }
        return Face(metric: metric, label: label, score: score, stored: stored,
                    tint: ForgeScoreTint.living(metric, score: score), decimals: decimals,
                    model: OrganicScoreVisualModel.resolve(metric: metric, value: score, scaleMaximum: maxValue),
                    printed: stored.map(printed) ?? "–", spoken: parts.joined(separator: ", "),
                    band: known ? band : nil, usual: usual, usualText: usualText,
                    loading: LoadPhase.of(read: facts.read, hasValue: known) == .loading)
    }

    private func spoken(score: Double?, maxValue: Double, decimals: Int) -> String {
        // Before the first read the scores are loading, not empty (item 5).
        guard let score else {
            return facts.read ? String(localized: "no data yet") : String(localized: "loading")
        }
        if maxValue == 100 {
            return String(localized: "\(Int(score.rounded())) percent")
        }
        let number = String(format: "%.\(decimals)f", locale: AppLanguage.activeLocale, score)
        return String(localized: "\(number) out of \(Int(maxValue))")
    }
}

/// A score from 0 to 100 as a bar, with the wearer's usual range as a line beneath it.
struct ForgeUsualBar: View {
    let value: Double?
    let usual: TodayHeaderText.Usual?
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            VStack(alignment: .leading, spacing: 3) {
                ZStack(alignment: .leading) {
                    Capsule().fill(ForgeColor.text.opacity(0.12))
                    if let value {
                        Capsule().fill(tint).frame(width: max(10, width * min(1, max(0, value / 100))))
                    }
                }
                .frame(height: 10)
                Capsule().fill(ForgeColor.secondaryOnPicture)
                    .frame(width: usual.map { max(6, width * ($0.high - $0.low) / 100) } ?? 0, height: 3)
                    .offset(x: usual.map { width * $0.low / 100 } ?? 0)
            }
        }
        .frame(height: 16)
    }
}
#endif
