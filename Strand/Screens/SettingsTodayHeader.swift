#if os(iOS)
import SwiftUI
import StrandDesign

/// Settings › Today & Trends › Top of Today: how the three scores stand, each choice shown as the top of the wearer's own
/// Today. Until something is chosen the theme's proposal holds, and a change of theme leaves a choice alone.
struct TodayHeaderChoice: View {
    @EnvironmentObject private var repo: Repository
    @AppStorage(ThemeHeaderScores.storageKey) private var raw = ""
    @AppStorage(TodayScoreOrder.storageKey) private var orderRaw = ""
    @State private var facts = TodayPreviewFacts.current()

    var body: some View {
        SettingsListGroup(title: "Top of Today", info: Text("Every way shows the same three scores. Tap one on Today to open its page.")) {
            SettingsPreviewTiles(title: "Scores", options: ThemeHeaderScores.allCases.map { ($0, $0.label) },
                                 selection: Binding(get: { ThemeHeaderScores.resolve(raw) }, set: { raw = $0.rawValue }),
                                 columns: 2, height: Self.tileHeight) { kind in
                TodayPreviewTile(header: kind, pageHeight: Self.pageHeight, height: Self.tileHeight, facts: facts)
            }
            SettingsPreviewTiles(title: "Order of the scores", info: Text("With one large ring, the first score is the large one."),
                                 options: TodayScoreOrder.all.map { (TodayScoreOrder.word($0), Text(verbatim: Self.names($0))) },
                                 selection: Binding(get: { TodayScoreOrder.word(TodayScoreOrder.resolve(orderRaw)) }, set: { orderRaw = $0 }),
                                 columns: 2, height: 40) { word in
                TodayScoreOrderPicture(order: TodayScoreOrder.resolve(word), kind: ThemeHeaderScores.resolve(raw), charge: facts.hero.charge)
            }
        }
        .task { facts = await facts.withWords(repo: repo) }
    }

    /// "Effort, Charge, Rest" in the app's language.
    private static func names(_ order: [OrganicScoreMetric]) -> String {
        order.map { metric in
            switch metric {
            case .charge: return DomainTheme.charge.productName
            case .effort: return DomainTheme.effort.productName
            case .rest: return DomainTheme.rest.productName
            }
        }.joined(separator: ", ")
    }

    /// The top of the page: its title, the scores and a row of tiles.
    private static let pageHeight: CGFloat = 400
    private static let tileHeight: CGFloat = 146
}

/// The three scores as small rings where they will stand, in the colours Today draws them in.
private struct TodayScoreOrderPicture: View {
    let order: [OrganicScoreMetric]
    let kind: ThemeHeaderScores
    let charge: Double?
    @AppStorage(ScoreRingStyle.storageKey) private var ringStyleRaw = ScoreRingStyle.followsTheme

    var body: some View {
        HStack(alignment: .bottom, spacing: NoopMetrics.space3) {
            if kind == .large {
                ring(order[1], 18)
                ring(order[0], 32)
                ring(order[2], 18)
            } else {
                ForEach(order, id: \.self) { ring($0, 24) }
            }
        }
    }

    private func ring(_ metric: OrganicScoreMetric, _ size: CGFloat) -> some View {
        Circle()
            .strokeBorder(ForgeScoreTint.shown(metric, score: metric == .charge ? charge : 80, style: ScoreRingStyle.resolve(ringStyleRaw)),
                          lineWidth: 4)
            .frame(width: size, height: size)
    }
}

extension ThemeHeaderScores {
    var label: Text {
        switch self {
        case .rings: return Text("Rings")
        case .large: return Text("One large")
        case .bars: return Text("Bars")
        case .sentence: return Text("Sentence")
        case .figures: return Text("Large figures")
        }
    }
}
#endif
