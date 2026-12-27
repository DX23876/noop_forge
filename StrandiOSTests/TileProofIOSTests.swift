#if os(iOS)
import SwiftUI
import StrandCore
import XCTest
@testable import NOOP_Staging

/// The owner's test on the iPhone's side (2026-12-27): every tile and card a page can hold, also the ones hidden by
/// default, opens the page of exactly its measure and stands in the gallery with its name and symbol. The lists are the
/// app's own, so a new tile fails here by name until it has a place. What a tile shows, and that its page shows the same,
/// is proven in the core (`TileProofTests`).
@MainActor
final class TileProofIOSTests: XCTestCase {
    /// The kinds that carry a key and are proven by that key's own list.
    private let keyed: Set<ForgeTodayWidget.Kind> = [.measure, .lumen, .page]

    /// Every card offer with nothing left out for this wearer.
    private var offers: [ForgeWidgetOffers.Offer] {
        ForgeWidgetOffers(themeSet: true, cycle: true, ageless: true, coach: true, foodLogged: true, forgecore: true, sober: true).groups.flatMap(\.offers)
    }

    /// A target that opens nothing by itself: the card is used where it stands, or opens its page with what it drew.
    private func opensItself(_ target: TileTarget?) -> Bool { target == .here || target == .sleepBalance }

    private func proveOpens(_ open: LumenOpen, _ target: TileTarget?, _ tile: String, line: UInt = #line) {
        XCTAssertNotNil(target, "\(tile) has no place in TileTargets", line: line)
        XCTAssertEqual(open == .nothing, opensItself(target), "\(tile) opens nothing", line: line)
        guard case .measure(let key)? = target else { return }
        guard case .tab(.metricSourced(let opened, let source)) = open else {
            return XCTFail("\(tile) does not open a measure's page", line: line)
        }
        XCTAssertEqual(opened, key, "\(tile) opens another measure's page", line: line)
        // The page of the tile's own reading, over all of its sources, and one the catalogue can name.
        XCTAssertNotNil(MetricCatalog.metric(key: key, source: source), "\(tile) opens a page without a measure", line: line)
        if TileMeasures.keys.contains(key) {
            XCTAssertTrue(TileMeasures.isTilePage(key: key, source: source), "the page of \(tile) reads one source, not the tile's", line: line)
        }
    }

    func testEveryCardLeadsToItsPage() {
        for kind in ForgeTodayWidget.Kind.allCases where !keyed.contains(kind) {
            proveOpens(.card(kind), TileTargets.cards[kind.rawValue], "the card \(kind.rawValue)")
            proveOpens(.card(kind, wide: true), TileTargets.wideCards[kind.rawValue] ?? TileTargets.cards[kind.rawValue],
                       "the wide card \(kind.rawValue)")
        }
        for card in ForgePageCard.allCases { proveOpens(.page(card), TileTargets.pageCards[card.rawValue], "the card \(card.rawValue)") }
        for piece in LumenPiece.allCases { proveOpens(.piece(piece), TileTargets.pieces[piece.rawValue], "the theme's \(piece.rawValue)") }
        for tile in ForgeVitalTile.allCases { proveOpens(.vital(tile), TileTargets.vitalTiles[tile.rawValue], "the Health tile \(tile.rawValue)") }
        for m in TileMeasures.keys { proveOpens(.measure(m), TileTargets.measure(m), "the measure \(m)") }
    }

    /// The table names no tile the app does not have, so a renamed one cannot leave its old line behind.
    func testTheTableNamesOnlyTilesThatExist() {
        XCTAssertEqual(Set(TileTargets.cards.keys), Set(ForgeTodayWidget.Kind.allCases.filter { !keyed.contains($0) }.map(\.rawValue)))
        XCTAssertTrue(Set(TileTargets.wideCards.keys).isSubset(of: TileTargets.cards.keys))
        XCTAssertEqual(Set(TileTargets.pageCards.keys), Set(ForgePageCard.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(TileTargets.pieces.keys), Set(LumenPiece.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(TileTargets.vitalTiles.keys), Set(ForgeVitalTile.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(TileTargets.dashboardCards.keys), Set(DashboardCard.allCases.map(\.rawValue)))
    }

    func testEveryPageOfTheTableIsOneTheIPhoneOpens() {
        for (tile, text) in TileTargets.all where text.hasPrefix("page:") {
            guard let id = AppPages.ID(rawValue: String(text.dropFirst(5))) else { XCTFail("\(tile) names no page: \(text)"); continue }
            XCTAssertNotEqual(LumenOpen(.page(id)), .nothing, "\(tile) leads to \(text), which the iPhone does not open")
        }
    }

    /// The classic Today's cards and Key Metrics, still reachable in the older designs.
    func testTheClassicTilesLeadToTheirMeasure() {
        for card in DashboardCard.allCases {
            if case .measure(let key)? = TileTargets.dashboardCards[card.rawValue] {
                XCTAssertEqual(card.detailRoute, .tileMeasure(key), "the card \(card.rawValue)")
            }
        }
        let pages: [DashboardCard: TabRoute] = [.stress: .stress, .sleep: .sleep, .calories: .energy, .hydration: .hydration,
                                                .coupled: .coupled, .weight: .weight, .coach: .coach]
        for (card, route) in pages { XCTAssertEqual(card.detailRoute, route, "the card \(card.rawValue)") }
        XCTAssertEqual(pages.count + TileTargets.dashboardCards.values.filter { if case .measure = $0 { return true } else { return false } }.count,
                       DashboardCard.allCases.count, "a card without a proven page")
        for metric in KeyMetric.allCases {
            let key = metric.tileKey
            let page: TabRoute = key == "weight" ? .weight : key == "active_kcal" ? .energy : .tileMeasure(key)
            XCTAssertEqual(TodayView.keyMetricRoute(metric), page, "the Key Metric \(metric.rawValue)")
        }
    }

    // MARK: The gallery

    func testEveryCardIsInTheGalleryWithNameAndSymbol() {
        let kinds = Set(offers.map(\.widget.kind))
        for kind in ForgeTodayWidget.Kind.allCases where kind != .measure {
            XCTAssertTrue(kinds.contains(kind), "the gallery does not offer the card \(kind.rawValue)")
        }
        let cards = Set(offers.filter { $0.widget.kind == .page }.compactMap(\.widget.key))
        XCTAssertEqual(cards, Set(ForgePageCard.allCases.map(\.rawValue)), "the gallery's page cards")
        let pieces = Set(offers.filter { $0.widget.kind == .lumen }.compactMap(\.widget.key))
        XCTAssertEqual(pieces, Set(LumenPiece.allCases.map(\.rawValue)), "the gallery's pieces of the theme")
        for offer in offers {
            XCTAssertFalse(offer.title.isEmpty, "\(offer.id) has no name in the gallery")
            XCTAssertFalse(offer.subtitle.isEmpty, "\(offer.id) says nothing in the gallery")
            XCTAssertNotNil(UIImage(systemName: offer.symbol), "\(offer.id) names a symbol that does not exist, \(offer.symbol)")
        }
        XCTAssertEqual(Set(offers.map(\.id)).count, offers.count, "a card is offered twice")
    }

    func testEveryMeasureIsInTheGalleryWithNameAndSymbol() {
        let offered = ForgeWidgetMeasures.sections.flatMap(\.measures)
        XCTAssertEqual(offered.map(\.key), TileMeasures.keys)
        for m in offered {
            guard let d = ForgeWidgetMeasures.descriptor(m.key, m.source) else { XCTFail("the measure \(m.key) has no name"); continue }
            XCTAssertFalse(d.title.isEmpty, m.key)
            XCTAssertNotNil(UIImage(systemName: d.icon), "\(m.key) names a symbol that does not exist, \(d.icon)")
        }
        for tile in ForgeVitalTile.allCases {
            XCTAssertNotNil(UIImage(systemName: tile.symbol), "the Health tile \(tile.rawValue) names a symbol that does not exist")
        }
    }
}
#endif
