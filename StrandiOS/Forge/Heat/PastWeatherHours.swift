#if os(iOS)
import Foundation

/// The hours of past workouts this phone fetched from Open-Meteo and keeps. Package W3 fills it: fetching, keeping, handing
/// them to the core as `HeatHour`s, always behind `PastWeather.gate`.
enum PastWeatherHours {
    /// After a no nothing fetched stays on the phone (`PastWeatherConsent`).
    static func deleteAll() {}
}
#endif
