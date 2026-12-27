import Foundation
import StrandCore

extension PageReady {
    /// The map and the routes.
    static let ways = true
    /// The places no picture may show.
    static let privatePlaces = true
    /// New routes from a loaded region: offered nowhere while there is no map data to load.
    static let newRoutes = RouteRegionHost.list != nil
}
