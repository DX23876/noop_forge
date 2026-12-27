import Foundation
import StrandTraining

/// The wearer's unit for water on the wrist. It follows the body-weight unit the phone already sends ("kg" or "lb"),
/// which is the same setting the phone reads for water, so the two cannot disagree and an older phone needs nothing new.
extension Optional where Wrapped == WatchStateBundle {
    public var waterUnits: WaterUnits {
        (self?.profile?.weightUnit ?? "kg").lowercased().hasPrefix("lb") ? .imperial : .metric
    }
}

/// `WaterUnits` for the complications, which link this package but not StrandTraining.
public typealias WristWater = WaterUnits

extension WaterUnits.Figure {
    /// The number as the watch's own language writes it, without the unit.
    public var localized: String { number.formatted(.number.precision(.fractionLength(decimals))) }
}
