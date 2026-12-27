#if os(iOS)
import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Reads the hours of past workouts a page is missing. The core names the addresses, and none without the wearer's yes; it keeps what
/// comes back and deletes it with a no (`PastWeather`). This only fetches.
///
/// Analysis migration required: no.
@MainActor
enum PastWeatherHours {
    /// A page reads itself again at most this often; the rest comes the next time.
    static let passes = 6

    /// True when an hour is new, so that the page reads itself again.
    static func fetch(_ needs: [HeatNeed], store: WhoopStore) async -> Bool {
        guard !needs.isEmpty, let requests = try? await PastWeather.due(needs, store: store, now: WaysClock.now), !requests.isEmpty else { return false }
        var bodies: [Data?] = []
        for request in requests {
            // Left meanwhile: an address that was not asked is no failed one, so nothing is kept about it.
            guard !Task.isCancelled else { break }
            bodies.append(await RaceWeatherClient.body(request.url.absoluteString))
        }
        guard !Task.isCancelled else { return false }
        return (try? await PastWeather.keep(bodies, for: requests, store: store, now: WaysClock.now)) ?? false
    }
}
#endif
