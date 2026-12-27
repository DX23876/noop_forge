import Foundation
import StrandCore

/// Where every tile and card a wearer can place leads, once for both phones.
///
/// The iPhone opens from this table (`LumenOpen`); Android keeps the same places in `TileTargets.kt`, held against it by
/// `tile_targets.json`. A tile that is in a gallery and not in here fails the tests of both phones by name.
///
/// Why one table: every card named its page itself, and four of them named the wrong one (2026-12-27: the iPhone's
/// Daily rhythm opened Heart rhythm, Android's Calories the energy plan, its week plan the Training tab).
///
/// Analysis migration required: no. Presentation only.
enum TileTarget: Hashable, Sendable {
    /// A page of its own in the app's list of pages.
    case page(AppPages.ID)
    /// One measure's page, by its catalogue key.
    case measure(String)
    /// The Effort and the Rest page as the rings open them.
    case effort, rest
    /// The battery page of the strap.
    case battery
    /// The sleep balance over time.
    case sleepBalance
    /// The Sleep page.
    case sleep
    /// The session the card shows, else the list of workouts.
    case latestWorkout
    /// Today's session: the recorded workout, else the planned routine, else Training.
    case todaysSession
    /// The day read as one line, behind the classic Today's own card.
    case coupled
    /// The card is used where it stands and opens nothing.
    case here

    /// The target as the table the two phones share writes it.
    var text: String {
        switch self {
        case .page(let id): return "page:" + id.rawValue
        case .measure(let key): return "measure:" + key
        case .effort: return "effort"
        case .rest: return "rest"
        case .battery: return "battery"
        case .sleepBalance: return "sleepBalance"
        case .sleep: return "sleep"
        case .latestWorkout: return "latestWorkout"
        case .todaysSession: return "todaysSession"
        case .coupled: return "coupled"
        case .here: return "here"
        }
    }
}

enum TileTargets {
    /// Today's cards, by the kind they are stored as. Measures, theme pieces and page cards have their own tables.
    static let cards: [String: TileTarget] = [
        "trainingLoad": .page(.trainingLoad), "goals": .page(.goals), "energy": .page(.energyDay),
        "water": .page(.water), "liveHeart": .page(.live), "momentum": .page(.momentum), "lastNight": .rest,
        "weekPlan": .page(.weekPlan), "coachNote": .page(.coach), "ageless": .page(.ageless),
        "lastWorkout": .latestWorkout, "cycle": .page(.cycle), "tonight": .page(.alarms), "breathe": .page(.breathe),
        "nextSession": .page(.strength), "changes": .page(.trends), "whatWorks": .page(.whatWorks), "strap": .battery,
        "dietGoal": .page(.food), "nutrition": .page(.food), "dayHeart": .page(.heartDay), "sleepWeek": .rest,
    ]

    /// The cards whose form across the whole row shows something else than the tile.
    static let wideCards: [String: TileTarget] = ["liveHeart": .page(.heartDay)]

    /// Cards of other pages (`ForgePageCard`, `PageCard`).
    static let pageCards: [String: TileTarget] = [
        "training.enough": .here, "training.muscles": .page(.muscles), "food.nutrients": .page(.food),
        "food.fasting": .here, "sleep.balance": .sleepBalance, "sleep.bedtime": .here, "sleep.freeDays": .here,
        "health.week": .page(.trends), "today.forgecore": .page(.forgecore), "today.sober": .page(.sober),
    ]

    /// The pieces of a theme's own set (`LumenPiece`).
    static let pieces: [String: TileTarget] = [
        "tile.heart": .page(.live), "tile.effort": .effort, "tile.steps": .measure("steps"),
        "tile.calories": .page(.energyDay), "tile.stress": .page(.stress), "tile.bedtime": .page(.alarms),
        "tile.debt": .measure("sleep_debt_min"), "tile.workout": .page(.weekPlan), "tile.weight": .page(.weight),
        "tile.cycle": .page(.cycle), "tile.breathe": .page(.breathe), "tile.charge": .page(.charge),
        "tile.sleep": .rest, "tile.food": .page(.food), "tile.rhythm": .page(.dailyRhythm),
        "card.day": .page(.heartDay), "card.energy": .page(.energyDay), "card.session": .todaysSession,
        "card.lastNight": .rest, "card.coach": .page(.coach), "row.heart": .page(.heartDay),
        "row.vitals": .page(.vitals), "row.stress": .page(.stress), "row.rest": .rest,
        "card.bigHeart": .page(.live), "card.stress": .page(.stress), "card.orb": .page(.breathe),
    ]

    /// The Health tab's tiles (`ForgeVitalTile`, `VitalTilePrefs`).
    static let vitalTiles: [String: TileTarget] = [
        "hrv": .measure("hrv"), "rhr": .measure("rhr"), "spo2": .measure("spo2"), "resp": .measure("resp_rate"),
        "skin": .measure("skin_temp"), "ageless": .page(.ageless), "vo2max": .measure("vo2max"),
        "weight": .page(.weight), "stress": .page(.stress), "steps": .measure("steps"),
    ]

    /// The classic Today's cards (`DashboardCard`).
    static let dashboardCards: [String: TileTarget] = [
        "hrv": .measure("hrv"), "restingHr": .measure("rhr"), "respiratory": .measure("resp_rate"),
        "steps": .measure("steps"), "stepsAverage30": .measure("steps"), "stress": .page(.stress),
        "fitnessAge": .measure("fitness_age"), "vo2max": .measure("vo2max"), "vitality": .measure("vitality"),
        "bloodOxygen": .measure("spo2"), "skinTemp": .measure("skin_temp"), "sleep": .sleep,
        "calories": .page(.energyDay), "hydration": .page(.water), "coupled": .coupled, "weight": .page(.weight),
        "coach": .page(.coach),
    ]

    /// A measure's tile, by its catalogue key: its own page, or the page that is more than a trend of it.
    static func measure(_ key: String) -> TileTarget {
        switch key {
        case "weight": return .page(.weight)
        case "stress": return .page(.stress)
        case "mood": return .page(.mood)
        // The day's whole burn, which the tile and the Energy page state.
        case "energy_kcal": return .page(.energyDay)
        default: return .measure(key)
        }
    }

    /// Everything above as one list, for the file both phones are tested against.
    static var all: [String: String] {
        var out: [String: String] = [:]
        for (table, prefix) in [(cards, "card."), (wideCards, "cardWide."), (pageCards, "pageCard."), (pieces, "piece."),
                                (vitalTiles, "vital."), (dashboardCards, "dashboard.")] {
            for (id, target) in table { out[prefix + id] = target.text }
        }
        // Android's Calories tile states the day's whole burn, a measure the gallery's list does not name.
        for key in TileMeasures.all.map(\.key) + ["energy_kcal"] { out["measure." + key] = measure(key).text }
        return out
    }
}
