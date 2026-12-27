#if os(iOS)
import StrandAnalytics
import StrandCore
import SwiftUI

/// How the iPhone opens a tile's place (`TileTargets`). Every tile and card takes its page from here and none names one
/// itself, so what the table says is what a tap does.
extension LumenOpen {
    /// What only the card knows: today's rings and the session it shows.
    struct Shown {
        var rings = LumenTodayRings()
        var workout: (startTs: Int, sport: String)?
        var hasRoutine = false
    }

    init(_ target: TileTarget?, shown: Shown = Shown()) {
        switch target {
        case .page(.breathe)?: self = .breathe
        case .page(.coach)?: self = .coach
        case .page(let id)?:
            switch id.target {
            case .forge(let route)?: self = .forge(route)
            case .tab(let route)?: self = .tab(route)
            case .more(let destination)?: self = .more(destination)
            default: self = .nothing
            }
        case .measure(let key)?: self = .tab(.tileMeasure(key))
        case .effort?: self = .forge(.effort(stored: shown.rings.effortStored, charge: shown.rings.ownCharge))
        case .rest?: self = .forge(.rest(shown.rings.rest))
        case .battery?: self = .tab(.battery)
        case .sleep?: self = .tab(.sleep)
        case .coupled?: self = .tab(.coupled)
        case .latestWorkout?: self = shown.workout.map { .forge(.workout(startTs: $0.startTs, sport: $0.sport)) } ?? .forge(.workouts)
        case .todaysSession?:
            self = shown.workout.map { .forge(.workout(startTs: $0.startTs, sport: $0.sport)) }
                ?? (shown.hasRoutine ? .forge(.strength) : .more(.training))
        // The sleep balance hands its page the ledger it drew, so its card opens it itself.
        case .sleepBalance?, .here?, nil: self = .nothing
        }
    }

    static func card(_ kind: ForgeTodayWidget.Kind, wide: Bool = false, shown: Shown = Shown()) -> LumenOpen {
        LumenOpen((wide ? TileTargets.wideCards[kind.rawValue] : nil) ?? TileTargets.cards[kind.rawValue], shown: shown)
    }

    static func page(_ card: ForgePageCard) -> LumenOpen { LumenOpen(TileTargets.pageCards[card.rawValue]) }

    static func piece(_ piece: LumenPiece, shown: Shown = Shown()) -> LumenOpen {
        LumenOpen(TileTargets.pieces[piece.rawValue], shown: shown)
    }

    static func vital(_ tile: ForgeVitalTile) -> LumenOpen { LumenOpen(TileTargets.vitalTiles[tile.rawValue]) }

    static func measure(_ key: String) -> LumenOpen { LumenOpen(TileTargets.measure(key)) }
}
#endif
