import Foundation

/// The Lab Book's ratings on Android: `LabBookFormat.rating`, the one the iPhone's page draws, for each marker given.
enum CoreLabRatings {
    struct Output: Encodable {
        let ratings: [String: LabBookFormat.Rating]
        let note: String
    }

    /// `readings`: `[{key, takenAt, value?, unit, referenceText?}]` of any markers, in any order.
    static func run(_ args: [String: Any]) -> String {
        let readings = args["readings"] as? [[String: Any]] ?? []
        let ratings = Dictionary(grouping: readings) { $0["key"] as? String ?? "" }.compactMap { key, rows in
            LabBookFormat.rating(key: key, readings: rows.map { row in
                (takenAt: (row["takenAt"] as? NSNumber)?.intValue ?? 0, value: (row["value"] as? NSNumber)?.doubleValue,
                 unit: row["unit"] as? String ?? "", referenceText: row["referenceText"] as? String)
            }).map { (key, $0) }
        }
        return CoreRead.json(Output(ratings: Dictionary(uniqueKeysWithValues: ratings), note: LabBookFormat.ratingNote))
    }
}
