import Foundation
import StrandCore
import StrandImport
import WhoopStore

/// The `intervalsICU.*` ops: the intervals.icu lane on Android, from the same `IntervalsICUSync` the iPhone runs
/// (docs/fork/intervals-icu/PLAN.md). The HTTP goes out from the core through `IntervalsICUURLSessionTransport`, as
/// Hevy's does through `CoreHevyClient`; Kotlin carries no request.
///
/// What Kotlin keeps and passes in, as Hevy's lane does: the API key from its encrypted store (`key`, never stored or
/// logged by the core), the settings and the status as JSON objects in its own SharedPreferences (`settings`,
/// `status`). An op that changes the status answers the new one under `status`, for Kotlin to store again.
/// Common arguments: `athleteId` (falls back to `settings.athleteID`), `key`, `settings`, `status`,
/// `suppressedWakeDays` (wake days of deleted nights), `pounds` (preview weight in lb), `now` (unix seconds, tests).
///
/// Analysis migration required: no.
actor CoreIntervalsICU {
    static let shared = CoreIntervalsICU()
    /// One send at a time, so two taps cannot put the same day on the wire twice.
    private var busy = false

    /// False while another send is in flight; the caller answers `{"error":"busy"}` then.
    func begin() -> Bool {
        guard !busy else { return false }
        busy = true
        return true
    }

    func end() { busy = false }
}

extension CoreCall {
    /// Nil when `op` is not an intervals.icu op, so `perform` asks the next group.
    static func performIntervalsICU(_ op: String, _ args: [String: Any], store: WhoopStore,
                                    reader: StoreReader) async -> String? {
        guard op.hasPrefix("intervalsICU.") else { return nil }
        let settings = icuDecode(IntervalsICUSettings.self, args["settings"]) ?? IntervalsICUSettings()
        let status = icuDecode(IntervalsICUStatus.self, args["status"]) ?? IntervalsICUStatus()
        let now = (args["now"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()

        func makeSync() -> IntervalsICUSync {
            let athlete = (args["athleteId"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? settings.athleteID
            let key = args["key"] as? String ?? ""
            let credentials = IntervalsICUCredentials(athleteID: athlete, apiKey: key)
            return IntervalsICUSync(transport: IntervalsICUURLSessionTransport(credentials: credentials),
                                    credentials: credentials, reader: reader, settings: settings, status: status,
                                    suppressedSleepWakeDays: Set(args["suppressedWakeDays"] as? [String] ?? []),
                                    clock: { now })
        }
        /// The days asked for: `days`, or the `count` days ending today (two by default, seven for "last 7 days").
        func days() -> [String] {
            if let days = args["days"] as? [String], !days.isEmpty {
                return Array(days.filter { StoreReader.localDay(fromKey: $0) != nil }.prefix(31))
            }
            let count = min(max((args["count"] as? NSNumber)?.intValue ?? 2, 1), 31)
            return IntervalsICUWellnessBuilder.recentDays(count: count, today: IntervalsICUWellnessBuilder.dayKey(now))
        }
        func failure(_ error: Error, _ status: IntervalsICUStatus) -> String {
            let code = (error as? IntervalsICUError)?.rawValue ?? (error is CancellationError ? "cancelled" : "network")
            return icuObject(["error": code, "status": icuJSON(status)])
        }

        switch op {
        case "intervalsICU.settings.read":
            // The stored settings with every switch spelled out and its default filled in.
            return CoreRead.json(settings.normalized)

        case "intervalsICU.settings.write":
            // One change to the passed settings: `athleteId`, `direction` with `enabled` or `mode`, `field` with `on`.
            // Answers the normalized settings to store, or an error for a change it does not know.
            var changed = settings
            if let athlete = args["athleteId"] as? String { changed.athleteID = athlete }
            if let raw = args["direction"] as? String {
                guard let direction = IntervalsICUDirection(rawValue: raw) else { return #"{"error":"unknownDirection"}"# }
                if let on = args["enabled"] as? Bool { changed.setEnabled(on, direction) }
                if let raw = args["mode"] as? String {
                    guard let mode = IntervalsICUMode(rawValue: raw) else { return #"{"error":"unknownMode"}"# }
                    changed.setMode(mode, direction)
                }
            }
            if let raw = args["field"] as? String {
                guard let field = IntervalsICUWellnessField(rawValue: raw), let on = args["on"] as? Bool
                else { return #"{"error":"unknownField"}"# }
                changed.setOn(on, field)
            }
            return CoreRead.json(changed.normalized)

        case "intervalsICU.status.read":
            // The status, and which directions have failed long enough for the inbox (three days).
            let at = Int(now.timeIntervalSince1970)
            let inbox = IntervalsICUDirection.allCases.filter { status.needsInbox($0, now: at) }.map(\.rawValue)
            return icuObject(["status": icuJSON(status), "inbox": inbox])

        case "intervalsICU.test":
            do {
                let athlete = try await makeSync().testConnection()
                return icuObject(["ok": true, "athleteId": athlete.id.map { $0 as Any } ?? NSNull(),
                                  "name": athlete.name.map { $0 as Any } ?? NSNull()])
            } catch { return icuObject(["error": (error as? IntervalsICUError)?.rawValue ?? "network"]) }

        case "intervalsICU.preview":
            let preview = await makeSync().previewWellness(days: days(), pounds: args["pounds"] as? Bool ?? false)
            return icuObject(["days": icuJSON(preview)])

        case "intervalsICU.sendWellness":
            guard await CoreIntervalsICU.shared.begin() else { return #"{"error":"busy"}"# }
            let sync = makeSync()
            let answer: String
            do {
                let result = try await sync.sendWellness(days: days())
                answer = icuObject(["result": icuJSON(result), "status": icuJSON(await sync.status)])
            } catch { answer = failure(error, await sync.status) }
            await CoreIntervalsICU.shared.end()
            return answer

        case "intervalsICU.automaticRun":
            // Kotlin calls this after the core's daily analysis run finished (the core has no signal of its own).
            guard await CoreIntervalsICU.shared.begin() else { return #"{"error":"busy"}"# }
            let sync = makeSync()
            let answer: String
            do {
                let result = try await sync.automaticMorningRun(now: now)
                answer = icuObject(["ran": result != nil, "result": result.map { icuJSON($0) } ?? NSNull(),
                                    "status": icuJSON(await sync.status)])
            } catch { answer = failure(error, await sync.status) }
            await CoreIntervalsICU.shared.end()
            return answer

        case "intervalsICU.ledger":
            // What was sent: newest day first, when and which fields.
            let rows = (try? await store.intervalsICULinks(kind: .wellness)) ?? []
            return icuObject(["days": rows.map { row in
                ["day": row.day ?? row.localKey, "sentAt": row.updatedAt,
                 "fields": IntervalsICUWellnessLedger.fields(fromPayloadHash: row.payloadHash).map(\.rawValue)] as [String: Any]
            }])

        case "intervalsICU.forget":
            // "Disconnect": the ledger goes; Kotlin clears the key, the settings and the status on its side.
            do { try await store.deleteAllIntervalsICULinks(); return #"{"ok":true}"# }
            catch { return #"{"error":"storeUnavailable"}"# }

        default:
            return #"{"error":"unknownOp"}"#
        }
    }

    /// A value Kotlin passed as a JSON object, decoded through its Codable shape; nil when absent or unreadable.
    private static func icuDecode<T: Decodable>(_ type: T.Type, _ value: Any?) -> T? {
        guard let value, JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    /// An Encodable as a JSON object to nest in an answer.
    private static func icuJSON<T: Encodable>(_ value: T) -> Any {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(value),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else { return NSNull() }
        return object
    }

    private static func icuObject(_ value: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else { return "null" }
        return String(decoding: data, as: UTF8.self)
    }
}
