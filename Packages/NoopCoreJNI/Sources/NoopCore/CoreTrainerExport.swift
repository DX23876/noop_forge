import Foundation
import StrandCore
import StrandImport
import StrandTraining
import WhoopProtocol
import WhoopStore

/// The training overhaul's stage 5 on Android: a smart trainer (`trainer.*`), planned sessions as files
/// (`sessionFile.*`), live pacing (`pacing.*`) and planned sessions on the intervals.icu calendar
/// (`intervalsICU.planOut.*`). The rules are the shared ones (`FTMSTrainerControl`, `SessionFile`, `LivePacing`,
/// `IntervalsICUPlanOut`); Kotlin carries bytes and requests and words the codes.
///
/// Times (`now`, `pressedAt`) are seconds of one steadily rising clock (`SystemClock.elapsedRealtime() / 1000.0`).
/// Bluetooth bytes travel as hex. The calls of one token must arrive in the order things happened.
///
/// Analysis migration required: no.
enum CoreTrainerExport {
    /// Nil when `op` belongs to none of the four groups.
    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String? {
        if op.hasPrefix("trainer.") { return await CoreTrainer.shared.run(op, args) }
        if op.hasPrefix("pacing.") { return await CorePacing.shared.run(op, args) }
        if op.hasPrefix("sessionFile.") { return sessionFile(op, args) }
        if op.hasPrefix("intervalsICU.planOut.") { return await planOut(op, args, store: store) }
        return nil
    }

    // `CoreStudio` has the same helpers on the main actor, where a trainer's answers should not wait.

    static func object(_ value: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else {
            return error("encode")
        }
        return String(decoding: data, as: UTF8.self)
    }

    static func error(_ code: String) -> String { CoreRead.json(["error": code]) }

    static func encode<T: Encodable>(_ value: T) -> Any {
        (try? JSONEncoder().encode(value)).flatMap {
            try? JSONSerialization.jsonObject(with: $0, options: [.fragmentsAllowed])
        } ?? NSNull()
    }

    /// A value Kotlin passed as an object or as JSON text.
    static func decode<T: Decodable>(_ type: T.Type, _ raw: Any?) -> T? {
        guard let raw, !(raw is NSNull) else { return nil }
        let data: Data?
        if let text = raw as? String { data = Data(text.utf8) }
        else if JSONSerialization.isValidJSONObject(raw) { data = try? JSONSerialization.data(withJSONObject: raw) }
        else { data = nil }
        return data.flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    static func double(_ args: [String: Any], _ key: String) -> Double? {
        (args[key] as? NSNumber)?.doubleValue
    }

    /// A whole number from an argument, nil when absent or beyond what an Int holds.
    static func int(_ args: [String: Any], _ key: String) -> Int? {
        double(args, key).flatMap { $0.isFinite && abs($0) < 1e15 ? Int($0.rounded()) : nil }
    }

    static func bytes(_ raw: Any?) -> [UInt8]? {
        guard let text = raw as? String else { return nil }
        let digits = text.filter { !$0.isWhitespace }
        guard digits.count.isMultiple(of: 2), digits.count <= 1_024, digits.allSatisfy(\.isHexDigit) else { return nil }
        var out: [UInt8] = []
        var i = digits.startIndex
        while i < digits.endIndex {
            let next = digits.index(i, offsetBy: 2)
            guard let b = UInt8(digits[i..<next], radix: 16) else { return nil }
            out.append(b); i = next
        }
        return out
    }

    // MARK: Files

    private static func sessionFile(_ op: String, _ args: [String: Any]) -> String {
        guard let session = CoreTrainerExport.decode(StudioSession.self, args["session"]) else { return CoreTrainerExport.error("session") }
        switch op {
        case "sessionFile.formats":
            // `[{format, values}]`, the usual values first; empty for a session no file can hold.
            return CoreTrainerExport.object(["formats": SessionFile.formats(for: session).map {
                ["format": $0.rawValue, "mimeType": $0.mimeType, "values": $0.values.map(\.rawValue)] as [String: Any]
            }])
        case "sessionFile.write":
            // `format`, optional `values`, `profile`, `name`, `about`, `stepText` (step id to words), `poolLengthM`,
            // `createdAt` (unix seconds), `populationMaxHR`. With `path` the file is written there, else it comes back
            // as `base64`. A file that cannot be made answers its `refusal`.
            guard let format = (args["format"] as? String).flatMap(SessionFile.Format.init(rawValue:)) else {
                return CoreTrainerExport.error("format")
            }
            let values = (args["values"] as? String).flatMap(SessionFile.Values.init(rawValue:))
            if args["values"] is String, values == nil { return CoreTrainerExport.error("values") }
            let options = SessionFile.Options(
                values: values, name: args["name"] as? String, about: args["about"] as? String,
                stepText: args["stepText"] as? [String: String] ?? [:], poolLengthM: int(args, "poolLengthM") ?? 25,
                createdAt: int(args, "createdAt") ?? Int(Date().timeIntervalSince1970),
                populationMaxHeartRate: double(args, "populationMaxHR"))
            switch SessionFile.write(session, as: format, profile: CoreTrainerExport.decode(AthleteProfile.self, args["profile"]),
                                     options: options) {
            case .failure(let refusal): return CoreTrainerExport.object(["refusal": refusal.rawValue])
            case .success(let file):
                var out: [String: Any] = ["filename": file.filename, "mimeType": format.mimeType,
                                          "values": file.values.rawValue, "notes": file.notes.map(\.rawValue).sorted()]
                if let path = args["path"] as? String, !path.isEmpty {
                    do { try Data(file.bytes).write(to: URL(fileURLWithPath: path), options: .atomic) }
                    catch { return CoreTrainerExport.error("writeFailed") }
                } else { out["base64"] = Data(file.bytes).base64EncodedString() }
                return CoreTrainerExport.object(out)
            }
        default: return CoreTrainerExport.error("unknownOp")
        }
    }

    // MARK: The plan on the intervals.icu calendar

    private static func planOut(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let settings = CoreTrainerExport.decode(IntervalsICUSettings.self, args["settings"]) ?? IntervalsICUSettings()
        let athlete = settings.athleteID.trimmingCharacters(in: .whitespacesAndNewlines)
        let today = args["today"] as? String ?? IntervalsICUEvents.dayKey(Date())
        func json(_ r: IntervalsICURequest) -> [String: Any] {
            ["method": r.method.rawValue, "path": r.path, "query": r.query, "contentType": r.contentType ?? "",
             "body": r.body.map { String(decoding: $0, as: UTF8.self) } ?? ""]
        }
        do {
            switch op {
            case "intervalsICU.planOut.requests":
                // What would go now: `on` (the wearer's switch), `send` and `remove` for the preview, `requests` to carry
                // (the key is not in them) and `sent` to hand back with the answers. `profile`, `texts` (session id to
                // name), `populationMaxHR` as for a file. `clear`: take every entry of Forge's off instead.
                guard !athlete.isEmpty else { return CoreTrainerExport.error(IntervalsICUError.notConnected.rawValue) }
                let ledger = try await store.intervalsICULinks(kind: .planOut)
                var changes: IntervalsICUPlanOut.Changes
                if args["clear"] as? Bool == true {
                    changes = .init()
                    changes.remove = IntervalsICUPlanOut.removals(today: today, ledger: ledger)
                } else {
                    changes = IntervalsICUPlanOut.changes(
                        plan: try await store.studioPlans(status: .active).first?.plan, today: today, settings: settings,
                        ledger: ledger, profile: CoreTrainerExport.decode(AthleteProfile.self, args["profile"]),
                        texts: args["texts"] as? [String: String] ?? [:],
                        populationMaxHeartRate: double(args, "populationMaxHR"))
                }
                return CoreTrainerExport.object([
                    "on": settings.sendsPlannedSessions, "unchanged": changes.unchanged,
                    "send": changes.send.map { ["uid": $0.uid, "day": $0.day, "name": $0.name, "type": $0.type,
                                                "seconds": $0.seconds, "hasSteps": $0.file != nil] as [String: Any] },
                    "remove": changes.remove.map(\.uid), "skipped": changes.skipped.mapValues(\.rawValue),
                    "withoutSteps": changes.withoutSteps.mapValues(\.rawValue),
                    "sent": changes.send.map { CoreTrainerExport.encode(IntervalsICUPlanOut.Sent($0)) },
                    "requests": IntervalsICUPlanUpload.requests(athleteID: athlete, sessions: changes.send).map(json),
                    "removeRequests": IntervalsICUPlanUpload.deleteRequests(athleteID: athlete,
                                                                            eventIDs: changes.remove.map(\.eventID)).map(json),
                ])
            case "intervalsICU.planOut.sent":
                // The answer to one of `requests`: `httpStatus`, `body`, `sent` as it was handed out.
                let body = try IntervalsICU.checked(IntervalsICUResponse(status: int(args, "httpStatus") ?? 0,
                                                                        body: Data((args["body"] as? String ?? "").utf8)))
                let sent = CoreTrainerExport.decode([IntervalsICUPlanOut.Sent].self, args["sent"]) ?? []
                let links = IntervalsICUPlanOut.links(sent: sent, answer: try IntervalsICUPlanUpload.parse(body),
                                                      now: Int(Date().timeIntervalSince1970))
                for l in links {
                    try await store.upsertIntervalsICULink(kind: l.kind, localKey: l.localKey, remoteID: l.remoteID,
                                                           day: l.day, payloadHash: l.payloadHash, updatedAt: l.updatedAt)
                }
                return CoreTrainerExport.object(["recorded": links.count])
            case "intervalsICU.planOut.removed":
                // The answer to `removeRequests`: `httpStatus` and the `uids` it was about.
                _ = try IntervalsICU.checked(IntervalsICUResponse(status: int(args, "httpStatus") ?? 0, body: Data()))
                let uids = args["uids"] as? [String] ?? []
                for uid in uids { try await store.deleteIntervalsICULink(kind: .planOut, localKey: uid) }
                return CoreTrainerExport.object(["removed": uids.count])
            default: return CoreTrainerExport.error("unknownOp")
            }
        } catch let error as IntervalsICUError {
            return CoreTrainerExport.error(error.rawValue)
        } catch {
            return CoreTrainerExport.error("storeUnavailable")
        }
    }
}

/// The trainers under control, one `FTMSTrainerControl` per token.
actor CoreTrainer {
    static let shared = CoreTrainer()
    private var controls: [String: FTMSTrainerControl] = [:]

    func run(_ op: String, _ args: [String: Any]) -> String {
        switch op {
        case "trainer.open":
            let token = UUID().uuidString
            controls[token] = FTMSTrainerControl()
            return page(token, [])
        case "trainer.bikeData":
            guard let data = CoreTrainerExport.bytes(args["hex"]), let d = FTMSIndoorBikeData(data) else {
                return CoreTrainerExport.error("bytes")
            }
            let values: [String: Any?] = [
                "speedKmh": d.speedKmh, "averageSpeedKmh": d.averageSpeedKmh, "cadence": d.cadence,
                "averageCadence": d.averageCadence, "distanceM": d.distanceM, "resistanceLevel": d.resistanceLevel,
                "watts": d.powerWatts, "averageWatts": d.averagePowerWatts, "energyKcal": d.energyKcal,
                "heartRate": d.heartRate, "elapsedS": d.elapsedS, "remainingS": d.remainingS,
            ]
            return CoreTrainerExport.object(values.compactMapValues { $0 })
        default: break
        }

        let token = args["token"] as? String ?? ""
        guard var c = controls[token] else { return CoreTrainerExport.error("token") }
        guard op == "trainer.page" || op == "trainer.log" || op == "trainer.close" ||
                CoreTrainerExport.double(args, "now") != nil else { return CoreTrainerExport.error("now") }
        let now = CoreTrainerExport.double(args, "now") ?? 0
        var actions: [FTMSTrainerControl.Action] = []
        var refusal: String?
        switch op {
        case "trainer.page": break
        case "trainer.log": return CoreTrainerExport.object(["log": c.logText])
        case "trainer.close":
            // A controlled trainer is stopped first; closing must not leave one braking.
            guard !c.isActive else { return CoreTrainerExport.error("active") }
            controls[token] = nil
            return CoreTrainerExport.object(["closed": true])
        case "trainer.connected":
            // `featureHex` (2ACC) and `powerRangeHex` (2AD8) as read; leave out what the trainer does not have.
            c.connected(features: CoreTrainerExport.bytes(args["featureHex"]).flatMap { FTMSFeatures($0) },
                        powerRange: CoreTrainerExport.bytes(args["powerRangeHex"]).flatMap { FTMSPowerRange($0) }, now: now)
        case "trainer.disconnected": c.disconnected(now: now)
        case "trainer.start":
            // Only from the Start button's own tap: `wearerPressed: true` and `pressedAt`, the moment of that tap.
            guard args["wearerPressed"] as? Bool == true, let pressedAt = CoreTrainerExport.double(args, "pressedAt") else {
                return CoreTrainerExport.error("press")
            }
            guard let watts = CoreTrainerExport.int(args, "watts") else { return CoreTrainerExport.error("watts") }
            switch c.start(.init(pressedAt: pressedAt), watts: watts, now: now) {
            case .success(let first): actions = first
            case .failure(let why): refusal = why.rawValue
            }
        case "trainer.target":
            guard let watts = CoreTrainerExport.int(args, "watts") else { return CoreTrainerExport.error("watts") }
            actions = c.setTarget(watts: watts, now: now)
        case "trainer.pause": actions = c.pause(now: now)
        case "trainer.resume": actions = c.resume(now: now)
        case "trainer.stop": actions = c.stop(now: now)
        case "trainer.answer":
            guard let data = CoreTrainerExport.bytes(args["hex"]) else { return CoreTrainerExport.error("bytes") }
            actions = c.received(controlPoint: data, now: now)
        case "trainer.status":
            guard let data = CoreTrainerExport.bytes(args["hex"]) else { return CoreTrainerExport.error("bytes") }
            actions = c.received(status: data, now: now)
        case "trainer.writeFailed": actions = c.writeFailed(code: CoreTrainerExport.int(args, "code"), now: now)
        case "trainer.tick": actions = c.tick(now: now)
        default: return CoreTrainerExport.error("unknownOp")
        }
        controls[token] = c
        return page(token, actions, refusal: refusal)
    }

    /// `actions` first, in order: `{"write": hex}` for the control point, `{"disconnect": true}`.
    private func page(_ token: String, _ actions: [FTMSTrainerControl.Action], refusal: String? = nil) -> String {
        guard let c = controls[token] else { return CoreTrainerExport.error("token") }
        var out: [String: Any] = ["token": token, "phase": c.phase.rawValue, "active": c.isActive,
                                  "handedBack": c.handedBack]
        out["actions"] = actions.map { action -> [String: Any] in
            switch action {
            case .write(let bytes): return ["write": bytes.map { String(format: "%02x", $0) }.joined()]
            case .disconnect: return ["disconnect": true]
            }
        }
        if let refusal { out["refusal"] = refusal }
        if let blocker = c.startBlocker { out["startBlocker"] = blocker.rawValue }
        if let r = c.powerRange { out["range"] = ["minimum": r.minimum, "maximum": r.maximum, "step": r.step] }
        if let w = c.targetWatts { out["targetWatts"] = w }
        if let w = c.acceptedWatts { out["acceptedWatts"] = w }
        if let w = c.reportedWatts { out["reportedWatts"] = w }
        if let e = c.ended { out["ended"] = e.rawValue }
        if let r = c.lastRefusal {
            out["lastRefusal"] = ["command": r.opCode.map { "\($0)" } ?? "", "result": r.result.name,
                                  "code": Int(r.result.code)] as [String: Any]
        }
        // The same in words, as the iPhone shows it.
        out["words"] = ["phase": SensorWords.phase(c), "blocker": c.startBlocker.flatMap(SensorWords.blocker),
                        "ended": SensorWords.ended(c), "refusal": SensorWords.refusal(c),
                        "startRefusal": refusal.flatMap(FTMSTrainerControl.StartRefusal.init(rawValue:)).flatMap(SensorWords.blocker)]
            .compactMapValues { $0 }
        return CoreTrainerExport.object(out)
    }
}

/// Sessions paced live, one player and its ledger per token.
actor CorePacing {
    static let shared = CorePacing()
    private struct Run { var player: GuidedPlayer; var ledger: LivePacing.Ledger; let criticalPower: Double? }
    private var runs: [String: Run] = [:]

    func run(_ op: String, _ args: [String: Any]) -> String {
        if op == "pacing.open" {
            // `session`, `profile`, `populationMaxHR`.
            guard let session = CoreTrainerExport.decode(StudioSession.self, args["session"]) else { return CoreTrainerExport.error("session") }
            let profile = CoreTrainerExport.decode(AthleteProfile.self, args["profile"])
            let steps = GuidedScript.make(session: session, profile: profile,
                                          populationMaxHeartRate: CoreTrainerExport.double(args, "populationMaxHR"))
            guard !steps.isEmpty else { return CoreTrainerExport.error("empty") }
            let token = UUID().uuidString
            let player = GuidedPlayer(steps: steps)
            runs[token] = Run(player: player, ledger: .init(), criticalPower: profile?.criticalPower?.value)
            return page(token, args, player.startEvent().map { [$0] } ?? [])
        }
        let token = args["token"] as? String ?? ""
        guard var r = runs[token] else { return CoreTrainerExport.error("token") }
        var events: [GuidedPlayer.Event] = []
        switch op {
        case "pacing.now": break
        case "pacing.tick":
            // `seconds` since the last tick (1 to 60) and the `meters` covered in them.
            let seconds = min(max(CoreTrainerExport.int(args, "seconds") ?? 1, 1), 60)
            let meters = CoreTrainerExport.double(args, "meters").flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? 0
            for _ in 0..<seconds where !r.player.isFinished {
                if !r.player.paused { r.ledger.add(seconds: 1, meters: meters / Double(seconds), step: r.player.step) }
                events += r.player.tick(seconds: 1, meters: meters / Double(seconds),
                                        heartRate: CoreTrainerExport.int(args, "heartRate"),
                                        paceSecondsPerKm: CoreTrainerExport.double(args, "pace"))
            }
        case "pacing.pause": r.player.setPaused(args["paused"] as? Bool ?? !r.player.paused)
        case "pacing.skip": events = r.player.skip()
        case "pacing.close":
            runs[token] = nil
            return CoreTrainerExport.object(["closed": true])
        default: return CoreTrainerExport.error("unknownOp")
        }
        runs[token] = r
        return page(token, args, events)
    }

    /// `pacing` (`LivePacing`), read with the `watts`, `pace` and `heartRate` of this call, and the `events` to say.
    private func page(_ token: String, _ args: [String: Any], _ events: [GuidedPlayer.Event]) -> String {
        guard let r = runs[token] else { return CoreTrainerExport.error("token") }
        let reading = LivePacing.Reading(watts: CoreTrainerExport.int(args, "watts"),
                                         paceSecondsPerKm: CoreTrainerExport.double(args, "pace"),
                                         heartRate: CoreTrainerExport.int(args, "heartRate"))
        let now = LivePacing.now(r.player, reading: reading, ledger: r.ledger, criticalPower: r.criticalPower)
        return CoreTrainerExport.object([
            "token": token, "pacing": CoreTrainerExport.encode(now),
            "events": events.map { ["cue": $0.cue.rawValue, "haptic": $0.haptic.rawValue, "step": $0.stepIndex] as [String: Any] },
        ])
    }
}
