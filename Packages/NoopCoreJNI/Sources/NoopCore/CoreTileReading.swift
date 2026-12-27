import Foundation
import StrandCore

/// What `read.tileHistory` answers: the history a tile draws and the reading it stands on, so Android neither picks
/// "the latest value" by itself nor words an empty tile in its own way (`TileReading`).
struct CoreTileReading: Encodable {
    struct Reading: Encodable {
        let state: String
        /// The figure the tile writes, nil where it has none.
        let value: Double?
        /// The newest stored day and its value, whatever the state.
        let day: String?
        let lastValue: Double?
        /// The date under an older figure, or why there is none; nil under a figure of today's.
        let line: String?
    }

    let days: [String]
    let values: [Double]
    let skinKind: String?
    /// Where each day's value comes from, for the night vitals (`NightVitals.Origin`); empty for every other measure.
    let origins: [String]
    let reading: Reading

    init(_ history: TileHistory, key: String, todayKey: String) {
        days = history.days
        values = history.values
        skinKind = history.skinKind?.rawValue
        origins = history.origins.map(\.rawValue)
        let shown = history.reading(key: key, todayKey: todayKey)
        reading = Reading(state: shown.state.rawValue, value: shown.value, day: shown.day, lastValue: shown.lastValue,
                          line: shown.line(key: key, todayKey: todayKey))
    }
}
