import Foundation

/// The light of a place that is painted from photographs: six pictures of one view, each at its own time of day, and
/// how far one has passed into the next. Both phones mix the two pictures it names.
///
/// Analysis migration required: no. The scene shows the time of day and changes no value.
public struct PhotoPlaceLight: Equatable, Sendable {
    /// The six pictures, by the names of their files.
    public enum Mood: String, CaseIterable, Codable, Sendable { case night, dawn, morning, noon, evening, dusk }

    public let from: Mood
    public let to: Mood
    /// 0 shows `from` alone, 1 `to` alone.
    public let mix: Double

    public init(from: Mood, to: Mood, mix: Double) { self.from = from; self.to = to; self.mix = mix }

    /// The picture that shows more of itself, for a phone that keeps the place still.
    public var still: Mood { mix < 0.5 ? from : to }

    /// Where each picture stands alone. Below zero the number is the sun's height under the horizon in degrees, above
    /// zero the share of the day in percent, counted from sunrise in the first half and to sunset in the second. So a
    /// short winter day has the same six lights as a long one.
    private static let rising: [(Double, Mood)] = [(-9, .night), (-3, .dawn), (4, .dawn), (16, .morning), (24, .morning), (40, .noon)]
    private static let setting: [(Double, Mood)] = [(-11, .night), (-6, .dusk), (-3, .dusk), (6, .evening), (20, .evening), (36, .noon)]

    public static func at(_ date: Date, sky: TarnSky = TarnSky()) -> PhotoPlaceLight { of(sky.state(date)) }

    static func of(_ s: TarnSkyState) -> PhotoPlaceLight {
        let first = s.dayPart < 0.5
        let share = first ? s.dayPart : 1 - s.dayPart
        // The sun's edge touches the horizon at -0.83 degrees; there both counts read zero.
        let x = share > 0 ? share * 100 : min(0, s.sunAlt * 180 / .pi + 0.83)
        let stops = first ? rising : setting
        guard let above = stops.firstIndex(where: { $0.0 > x }) else { return .init(from: .noon, to: .noon, mix: 0) }
        guard above > 0 else { return .init(from: .night, to: .night, mix: 0) }
        let a = stops[above - 1], b = stops[above]
        guard a.1 != b.1 else { return .init(from: a.1, to: a.1, mix: 0) }
        let t = (x - a.0) / (b.0 - a.0)
        return .init(from: a.1, to: b.1, mix: t * t * (3 - 2 * t))
    }
}
