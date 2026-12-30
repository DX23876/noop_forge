import Foundation
import StrandAnalytics

/// The values the setup explains, each with the moment it first appears. The moments are the engines' own numbers and are
/// written down nowhere else.
///
/// Analysis migration required: no. Presentation only.
public enum SetupValue: String, CaseIterable, Sendable {
    case recovery, sleep, effort, coreBattery

    public enum Appears: Equatable, Sendable {
        /// From the first hours on.
        case today
        /// The morning after the first night.
        case firstNight
        /// After this many nights.
        case nights(Int)
    }

    public var appears: Appears {
        switch self {
        case .recovery: return .nights(Baselines.minNightsSeed)
        case .sleep: return .firstNight
        case .effort: return .today
        // It starts each morning from Recovery, so it cannot come earlier.
        case .coreBattery: return .nights(Baselines.minNightsSeed)
        }
    }

    /// Training Load is told together with the effort of the day it is made of, and needs this many days in a row.
    public static let trainingLoadDays = TrainingLoadEngine.Configuration.standard.minimumDays
}
