import Foundation
import WhoopStore

/// Raw journal and water storage for Android. The host only transports exact source rows; ownership,
/// atomic adoption and backup replay protection live in WhoopStore.
enum CoreUserInputs {
    struct Snapshot: Decodable {
        let journal: [LegacyJournalInput]
        let hydration: [MetricPoint]
    }
    struct JournalRows: Decodable { let rows: [JournalEntry] }
    struct WaterRows: Decodable { let rows: [MetricPoint] }

    static func run(_ op: String, json: String, store: WhoopStore) async -> String {
        do {
            let data = Data(json.utf8)
            let args = (try JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
            func string(_ key: String) throws -> String {
                guard let value = args[key] as? String else { throw InputError.missingArgument }
                return value
            }
            switch op {
            case "input.ownership": return CoreRead.json(["owned": try await store.ownsAndroidJournalHydration()])
            case "input.adopt":
                let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
                _ = try await store.adoptAndroidJournalHydration(journal: snapshot.journal, hydration: snapshot.hydration)
            case "input.journalRead":
                return CoreRead.json(try await store.journalEntries(deviceId: string("source"),
                                                                   from: string("from"), to: string("to")))
            case "input.journalWrite":
                let rows = try JSONDecoder().decode(JournalRows.self, from: data).rows
                _ = try await store.upsertJournal(rows, deviceId: string("source"))
            case "input.journalDelete":
                _ = try await store.deleteJournal(deviceId: string("source"), day: string("day"), question: string("question"))
            case "input.journalReplace":
                let rows = try JSONDecoder().decode(JournalRows.self, from: data).rows
                let from = try string("from"), to = try string("to")
                guard from <= to, rows.allSatisfy({ $0.day >= from && $0.day <= to }) else { throw InputError.outsideWindow }
                _ = try await store.replaceJournalRange(rows, deviceId: string("source"), from: from, to: to)
            case "input.waterKeys": return CoreRead.json(try await store.metricKeys(deviceId: "hydration"))
            case "input.waterCount":
                return CoreRead.json(["count": try await store.metricSeriesKeyCount(deviceId: "hydration", key: waterKey(args))])
            case "input.waterRead":
                return CoreRead.json(try await store.metricSeries(deviceId: "hydration", key: waterKey(args),
                                                                 from: string("from"), to: string("to")))
            case "input.waterWrite":
                let rows = try JSONDecoder().decode(WaterRows.self, from: data).rows
                guard rows.allSatisfy({ validWaterKey($0.key) && $0.value.isFinite }) else { throw InputError.missingArgument }
                _ = try await store.upsertMetricSeries(rows, deviceId: "hydration")
            case "input.drinks":
                return CoreRead.json(try await drinks(args, day: string("day"), store: store))
            case "input.waterDelete":
                _ = try await store.deleteMetricSeriesPoint(deviceId: "hydration", day: string("day"), key: waterKey(args))
            case "lanes.owned": return CoreRead.json(["owned": try await store.ownsAndroidInputLanes()])
            case "lanes.reset": try await store.resetAndroidInputLaneStage()
            case "lanes.stage": try await store.stageAndroidInputLane(table: string("table"), rows: rows(args))
            case "lanes.commit":
                return CoreRead.json(["moved": try await store.commitAndroidInputLanes(replace: args["replace"] as? Bool ?? false)])
            case "lanes.put": try await store.putAndroidInputLaneRows(table: string("table"), rows: rows(args))
            case "lanes.delete":
                let equals = ((args["equals"] as? [String: Any]) ?? [:]).mapValues(databaseValue)
                var range: (column: String, from: WhoopStore.LaneValue, to: WhoopStore.LaneValue)?
                if let r = args["range"] as? [String: Any], let column = r["column"] as? String {
                    range = (column, databaseValue(r["from"] ?? NSNull()), databaseValue(r["to"] ?? NSNull()))
                }
                return CoreRead.json(["removed": try await store.deleteAndroidInputLaneRows(table: string("table"),
                                                                                           equals: equals, range: range)])
            case "input.waterDeleteSeries":
                _ = try await store.deleteMetricSeries(deviceId: "hydration", key: waterKey(args))
            default: return #"{"error":"unknownInputOperation"}"#
            }
            return #"{"ok":true}"#
        } catch { return #"{"error":"inputUnavailable"}"# }
    }

    private struct Drinks: Encodable {
        struct Drink: Encodable { let id: String, ml: Int, at: Int }
        /// The list as the app keeps it for the day, beside its other settings.
        let entries: String
        let drinks: [Drink]
    }

    /// The day's single drinks (`HydrationEntries`) and one change to them: `add`, `list`, `update`, `remove` or `clear`. The
    /// store takes the change first, so a failed write leaves the app's list as it was; without an action it is read.
    private static func drinks(_ args: [String: Any], day: String, store: WhoopStore) async throws -> Drinks {
        let old = HydrationEntries.decoded(Data((args["entries"] as? String ?? "").utf8))
        let ml = (args["ml"] as? NSNumber)?.intValue ?? 0
        let id = (args["id"] as? String).flatMap(UUID.init(uuidString:))
        var new = old
        switch args["action"] as? String {
        case nil: break
        case "add":
            let at = (args["at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()
            new = HydrationEntries.adding(old, amountMl: ml, at: at, id: id ?? UUID())
        case "list":
            // A widget's tap (`QuickLog.log`) has counted this drink into the day already; only the list still lacks it.
            guard let id else { throw InputError.missingArgument }
            let at = (args["at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()
            new = HydrationEntries.adding(old, amountMl: ml, at: at, id: id)
        case "update":
            guard let id else { throw InputError.missingArgument }
            new = HydrationEntries.updating(old, id: id, amountMl: ml)
        case "remove":
            guard let id else { throw InputError.missingArgument }
            new = HydrationEntries.removing(old, id: id)
        case "clear":
            new = []
            _ = try await store.upsertMetricSeries([MetricPoint(day: day, key: "hydration", value: 0)], deviceId: "hydration")
        case "demo":
            // The demo account's drinks of today (iPhone `Repository.seedDemoDrinksIfEmpty`): its water is written with
            // the account already, so the list moves none.
            if old.isEmpty { new = DemoDataset.drinks(today: Date()).map { HydrationEntry(amountMl: $0.ml, loggedAt: $0.at) } }
        default: throw InputError.missingArgument
        }
        if new != old, !["clear", "demo", "list"].contains(args["action"] as? String) {
            try await store.adjustMetricSeries(by: HydrationEntries.change(from: old, to: new), day: day, key: "hydration",
                                               deviceId: "hydration")
        }
        return Drinks(entries: new.isEmpty ? "" : String(decoding: try JSONEncoder().encode(new), as: UTF8.self),
                      drinks: new.map { .init(id: $0.id.uuidString, ml: $0.amountMl, at: Int($0.loggedAt.timeIntervalSince1970)) })
    }

    private enum InputError: Error { case missingArgument, outsideWindow }

    /// A Room row as it crossed: column names to SQLite values. Column affinity stores 3 as 3.0 in a REAL column.
    private static func rows(_ args: [String: Any]) throws -> [WhoopStore.LaneRow] {
        guard let list = args["rows"] as? [[String: Any]] else { throw InputError.missingArgument }
        return list.map { $0.mapValues(databaseValue) }
    }

    private static func databaseValue(_ value: Any) -> WhoopStore.LaneValue {
        switch value {
        case is NSNull: return .null
        case let text as String: return .text(text)
        case let number as NSNumber:
            let double = number.doubleValue
            if double.rounded() == double, abs(double) < 9.0e15 { return .integer(Int64(double)) }
            return .real(double)
        default: return .null
        }
    }
    private static func validWaterKey(_ key: String) -> Bool { ["hydration", "hydrationImported"].contains(key) }
    private static func waterKey(_ args: [String: Any]) throws -> String {
        guard let key = args["key"] as? String, validWaterKey(key) else { throw InputError.missingArgument }
        return key
    }
}
