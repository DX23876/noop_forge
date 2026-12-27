#if os(iOS)
import SwiftUI
import StrandDesign

/// Settings › Today & Trends › Top of Today: how the three scores stand, each choice shown as the top of the wearer's own
/// Today. Until something is chosen the theme's proposal holds, and a change of theme leaves a choice alone.
struct TodayHeaderChoice: View {
    @EnvironmentObject private var repo: Repository
    @AppStorage(ThemeHeaderScores.storageKey) private var raw = ""
    @State private var facts = TodayPreviewFacts.current()

    var body: some View {
        SettingsListGroup(title: "Top of Today", info: Text("Every way shows the same three scores. Tap one on Today to open its page.")) {
            SettingsPreviewTiles(title: "Scores", options: ThemeHeaderScores.allCases.map { ($0, $0.label) },
                                 selection: Binding(get: { ThemeHeaderScores.resolve(raw) }, set: { raw = $0.rawValue }),
                                 columns: 2, height: Self.tileHeight) { kind in
                TodayPreviewTile(header: kind, pageHeight: Self.pageHeight, height: Self.tileHeight, facts: facts)
            }
        }
        .task { facts = await facts.withWords(repo: repo) }
    }

    /// The top of the page: its title, the scores and a row of tiles.
    private static let pageHeight: CGFloat = 400
    private static let tileHeight: CGFloat = 146
}

extension ThemeHeaderScores {
    var label: Text {
        switch self {
        case .rings: return Text("Rings")
        case .large: return Text("One large")
        case .bars: return Text("Bars")
        case .sentence: return Text("Sentence")
        }
    }
}
#endif
