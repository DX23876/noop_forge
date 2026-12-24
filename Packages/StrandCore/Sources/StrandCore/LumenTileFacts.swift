import Foundation

/// The two facts of the Lumen Today set's tiles that are more than a stored value: today's steps against the usual
/// day, and the body weight's change over thirty days. Shared so both phones derive them from the same rule; the
/// histories come from `StoreReader.tileHistory`, as the measure tiles read them.
///
/// Analysis migration required: no. Presentation of stored values, nothing is stored or rescored.
public enum LumenTileFacts {
    /// Today's steps and the usual day.
    public struct Steps: Codable, Equatable {
        /// The last day's figure while that day is still running (`today` or later), else nil.
        public var today: Double?
        /// The upper median of the up to fourteen days before it with any steps; nil below three such days.
        public var usual: Double?

        public init(today: Double?, usual: Double?) {
            self.today = today
            self.usual = usual
        }
    }

    /// `days` and `values` are one history in day order (yyyy-MM-dd); `today` is the running day's key.
    public static func steps(days: [String], values: [Double], today: String) -> Steps {
        let points = zip(days, values).map { (day: $0, value: $1) }
        guard let last = points.last, last.day >= today else { return Steps(today: nil, usual: nil) }
        let recent = points.filter { $0.day < last.day }.suffix(14).map(\.value).filter { $0 > 0 }.sorted()
        return Steps(today: last.value, usual: recent.count >= 3 ? recent[recent.count / 2] : nil)
    }

    /// The latest weight minus the last one weighed between `floor` and `monthAgo` (both inclusive, day keys), in
    /// the history's own unit; nil when no weigh-in falls in that span or it is not older than the latest.
    public static func weightChange(days: [String], values: [Double], monthAgo: String, floor: String) -> Double? {
        let points = zip(days, values).map { (day: $0, value: $1) }
        guard let latest = points.last,
              let then = points.last(where: { $0.day <= monthAgo && $0.day >= floor }),
              then.day < latest.day else { return nil }
        return latest.value - then.value
    }
}
