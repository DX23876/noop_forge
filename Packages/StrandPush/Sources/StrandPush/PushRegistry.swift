import Foundation

/// How a stream reaches the receiver: appended by insert position, or replaced day by day in a rolling window.
public enum PushDelivery: String, Sendable {
    case append
    case replaceWindow = "replace_window"
}

/// What a replace-window stream's window bounds select on.
public enum PushSelector: String, Sendable {
    case day
    case startTs
}

/// One stream of the closed registry. Database tables are never discovered reflectively: a column is sent only
/// when it is named here, and a stream only when the negotiated version carries it.
public struct PushStream: Hashable, Sendable, CustomStringConvertible {
    public let wireName: String
    public let delivery: PushDelivery
    /// The natural key without `deviceId`, in registry order.
    public let keyColumns: [String]
    /// The exported non-key members, in registry order.
    public let dataColumns: [String]
    /// Integer columns sent as JSON booleans.
    public let booleanColumns: Set<String>
    /// Replace-window streams only.
    public let selector: PushSelector?
    /// The protocol minor version that introduced the stream (`1.0`, `1.1`).
    public let since: PushVersion

    public var description: String { wireName }
    public var columns: [String] { keyColumns + dataColumns }
}

/// The protocol versions this sender can emit, newest first in `offered`.
public enum PushVersion: String, Sendable, CaseIterable, Comparable {
    case v1_0 = "1.0"
    /// Adds the `food` stream and the agent inbox (2026-12-16). Purely additive: a receiver that selects 1.0
    /// sees exactly the 1.0 registry.
    case v1_1 = "1.1"

    /// The sender's preference order, as `NOOP-Push-Accept-Version` lists it.
    public static let offered: [PushVersion] = [.v1_1, .v1_0]
    public static var acceptHeader: String { offered.map(\.rawValue).joined(separator: ",") }

    private var order: Int { self == .v1_0 ? 0 : 1 }
    public static func < (lhs: PushVersion, rhs: PushVersion) -> Bool { lhs.order < rhs.order }

    /// Every stream this version carries, append streams first, each group in registry order.
    public var streams: [PushStream] { PushStreams.all.filter { $0.since <= self } }

    public func stream(named name: String) -> PushStream? { streams.first { $0.wireName == name } }
}

public enum PushStreams {
    public static let hrSample = PushStream(wireName: "hrSample", delivery: .append, keyColumns: ["ts"],
                                            dataColumns: ["bpm"], booleanColumns: [], selector: nil, since: .v1_0)
    public static let rrInterval = PushStream(wireName: "rrInterval", delivery: .append, keyColumns: ["ts", "rrMs", "seq"],
                                              dataColumns: ["ord", "srcChannel", "tsSuspect"], booleanColumns: [],
                                              selector: nil, since: .v1_0)
    public static let event = PushStream(wireName: "event", delivery: .append, keyColumns: ["ts", "kind"],
                                         dataColumns: ["payloadJSON"], booleanColumns: [], selector: nil, since: .v1_0)
    public static let battery = PushStream(wireName: "battery", delivery: .append, keyColumns: ["ts"],
                                           dataColumns: ["soc", "mv", "charging"], booleanColumns: ["charging"],
                                           selector: nil, since: .v1_0)
    public static let spo2Sample = PushStream(wireName: "spo2Sample", delivery: .append, keyColumns: ["ts"],
                                              dataColumns: ["red", "ir"], booleanColumns: [], selector: nil, since: .v1_0)
    public static let skinTempSample = PushStream(wireName: "skinTempSample", delivery: .append, keyColumns: ["ts"],
                                                  dataColumns: ["raw", "aux1Raw", "aux2Raw"], booleanColumns: [],
                                                  selector: nil, since: .v1_0)
    public static let respSample = PushStream(wireName: "respSample", delivery: .append, keyColumns: ["ts"],
                                              dataColumns: ["raw"], booleanColumns: [], selector: nil, since: .v1_0)
    public static let gravitySample = PushStream(wireName: "gravitySample", delivery: .append, keyColumns: ["ts"],
                                                 dataColumns: ["x", "y", "z", "dynAccel"], booleanColumns: [],
                                                 selector: nil, since: .v1_0)
    public static let dailyMetric = PushStream(
        wireName: "dailyMetric", delivery: .replaceWindow, keyColumns: ["day"],
        dataColumns: ["totalSleepMin", "efficiency", "deepMin", "remMin", "lightMin", "disturbances",
                      "restingHr", "avgHrv", "recovery", "strain", "exerciseCount", "spo2Pct",
                      "skinTempDevC", "respRateBpm", "steps", "activeKcalEst", "spo2Red", "spo2Ir"],
        booleanColumns: [], selector: .day, since: .v1_0)
    public static let sleepSession = PushStream(
        wireName: "sleepSession", delivery: .replaceWindow, keyColumns: ["startTs"],
        dataColumns: ["endTs", "efficiency", "restingHr", "avgHrv", "stagesJSON", "userEdited",
                      "startTsAdjusted", "motionJSON", "sleepStateJSON", "stagingSparse"],
        booleanColumns: ["userEdited", "stagingSparse"], selector: .startTs, since: .v1_0)
    public static let workout = PushStream(
        wireName: "workout", delivery: .replaceWindow, keyColumns: ["startTs", "sport"],
        dataColumns: ["endTs", "source", "durationS", "energyKcal", "avgHr", "maxHr", "strain",
                      "distanceM", "zonesJSON", "notes", "routePolyline", "steps"],
        booleanColumns: [], selector: .startTs, since: .v1_0)
    public static let journal = PushStream(
        wireName: "journal", delivery: .replaceWindow, keyColumns: ["day", "question"],
        dataColumns: ["answeredYes", "notes", "numericValue"],
        booleanColumns: ["answeredYes"], selector: .day, since: .v1_0)
    /// What the wearer ate, entry by entry, with every nutrient (protocol 1.1, `docs/AGENT_BRIDGE.md`). The
    /// food log has no strap: its batches carry the scope `foodDeviceId`. `nutrients` and `per100g` are JSON
    /// objects of canonical nutrient keys whose suffix names the unit (`protein_g`, `iron_mg`, `iodine_ug`),
    /// `estimatedNutrients` the sorted keys that were estimated rather than stated by the source.
    /// `portionId` groups the ingredient entries of one logged portion of a cooked pot; null until the pot
    /// feature (agent bridge plan 1) stores it.
    public static let food = PushStream(
        wireName: "food", delivery: .replaceWindow, keyColumns: ["day", "id"],
        dataColumns: ["loggedAt", "meal", "name", "brand", "foodId", "grams", "portionLabel", "origin",
                      "recipeId", "portionId", "nutrients", "per100g", "estimatedNutrients", "updatedAt"],
        booleanColumns: [], selector: .day, since: .v1_1)

    /// The batch scope of the `food` stream (the food log's `metricSeries` source id, `WhoopStore.foodLogSourceId`).
    public static let foodDeviceId = "food-log"

    public static let append: [PushStream] = [hrSample, rrInterval, event, battery, spo2Sample, skinTempSample,
                                              respSample, gravitySample]
    public static let replaceWindow: [PushStream] = [dailyMetric, sleepSession, workout, journal, food]
    public static let all: [PushStream] = append + replaceWindow

    public static func named(_ name: String) -> PushStream? { all.first { $0.wireName == name } }
}
