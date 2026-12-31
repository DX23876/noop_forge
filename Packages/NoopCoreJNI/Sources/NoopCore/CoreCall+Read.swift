import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopProtocol
import WhoopStore

extension CoreCall {
    /// The reading and Today operations that need the open store, split out of `CoreCall.perform` (code-health 2026-12-14,
    /// item 1). Nil when `op` is not one of them, so `perform` asks the next group.
    static func performRead(_ op: String, _ args: [String: Any], store: WhoopStore,
                            reader: StoreReader) async -> String? {
        func string(_ k: String) -> String { args[k] as? String ?? "" }
        func int(_ k: String, _ fallback: Int) -> Int { (args[k] as? NSNumber)?.intValue ?? fallback }
        func double(_ k: String, _ fallback: Double) -> Double { (args[k] as? NSNumber)?.doubleValue ?? fallback }
        func ok(_ done: Bool) -> String { done ? #"{"ok":true}"# : #"{"ok":false}"# }
        switch op {
        case "trends.page":
            // The Trends page for one range (`TrendsPageModel`): figures, sentences and spoken lines, read once.
            return CoreRead.json(await CoreTrendsPage.page(reader: reader, args: args))
        case "trends.wearCalendar":
            // The Trends calendar's worn view (`WearCalendar`), at least a year back or the span asked for.
            return CoreRead.json(await CoreWearCalendar.read(reader: reader, span: int("span", 365), now: Date()))
        case "trends.changeSummary":
            // Trends' "What changed" (`CoreTrendsChange`): the measures, their verdicts and order, the lead and
            // the headline the iPhone shows, from the store, for a span in days.
            return CoreRead.json(await CoreTrendsChange.summary(
                reader: reader, span: int("span", 7), today: args["today"] as? String,
                suppressedSleepWakeDays: Set(args["suppressedWakeDays"] as? [String] ?? [])))
        case "read.chartGaps":
            // A chart's gaps with why nothing was measured (`ChartGapRead`).
            return await CoreCharts.gapsWithReasons(args, reader: reader)
        case "day.page":
            // One day along its line (`CoreDayPage`).
            guard let page = await CoreDayPage.run(args, reader: reader) else { return nil }
            return CoreRead.json(page)
        case "day.moment":
            // The time a place in an empty stretch stands for.
            return CoreRead.json(["ts": DayTrail.moment(from: int("from", 0), to: int("to", 0), at: double("at", 0))])
        case "day.week":
            guard let week = await CoreDayPage.week(args, reader: reader) else { return nil }
            return CoreRead.json(week)
        case "forge.pulseLevels":
            // Pulse colours (`HeartRateColorScale`): the level 0 to 5 of each bpm, from the zone edges and rest.
            return CoreRead.json(CoreForgeDisplay.pulseLevels(
                bpm: ((args["bpm"] as? [NSNumber]) ?? []).map(\.doubleValue),
                zoneLowerBpm: ((args["zoneLowerBpm"] as? [NSNumber]) ?? []).map(\.doubleValue),
                restingHR: (args["restingHR"] as? NSNumber)?.doubleValue))
        case "forge.daySummary":
            // "Your day" (`DayHeartSummary`): samples [[ts, bpm]], stress [[startTs, level or null]], one clock.
            let samples: [(ts: Int, bpm: Double)] = ((args["samples"] as? [[NSNumber]]) ?? []).compactMap {
                $0.count == 2 ? ($0[0].intValue, $0[1].doubleValue) : nil
            }
            let stress: [(startTs: Int, level: Double?)] = ((args["stress"] as? [[Any]]) ?? []).compactMap {
                guard $0.count == 2, let ts = ($0[0] as? NSNumber)?.intValue else { return nil }
                return (ts, ($0[1] as? NSNumber)?.doubleValue)
            }
            let sleep: ClosedRange<Int>? = {
                guard let a = (args["sleepStart"] as? NSNumber)?.intValue, let b = (args["sleepEnd"] as? NSNumber)?.intValue,
                      a <= b else { return nil }
                return a...b
            }()
            return CoreRead.json(CoreForgeDisplay.daySummary(
                samples: samples, sleep: sleep, restingBpm: (args["restingBpm"] as? NSNumber)?.doubleValue,
                stress: stress, now: int("now", Int(Date().timeIntervalSince1970))))
        case "forge.detailTrend":
            // The metric detail's normal range, 7-day mean and 30-day direction (`MetricDetailTrend`).
            // Points arrive as [[unix seconds, value], ...], ascending.
            let points: [(date: Date, value: Double)] = ((args["points"] as? [[NSNumber]]) ?? []).compactMap {
                $0.count == 2 ? (Date(timeIntervalSince1970: $0[0].doubleValue), $0[1].doubleValue) : nil
            }
            let now = (args["now"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()
            return CoreRead.json(CoreForgeDisplay.detailTrend(metricKey: string("key"), points: points, now: now))
        case "forge.smoothStages":
            // The stage lanes' display smoothing (`StageRunSmoothing`): runs as [[stage, start, end], ...], ascending.
            let runs: [StageRunSmoothing.Run] = ((args["runs"] as? [[Any]]) ?? []).compactMap { r in
                guard r.count == 3, let stage = r[0] as? String, let a = (r[1] as? NSNumber)?.doubleValue,
                      let b = (r[2] as? NSNumber)?.doubleValue else { return nil }
                return StageRunSmoothing.Run(stage: stage, start: a, end: b)
            }
            return CoreRead.json(CoreForgeDisplay.smoothStages(runs, minDuration: (args["minDuration"] as? NSNumber)?.doubleValue ?? 90))
        case "forge.needGap":
            // The Sleep head's verdict against the need (`SleepNeedGap`).
            return CoreRead.json(CoreForgeDisplay.needGap(asleepMin: (args["asleepMin"] as? NSNumber)?.doubleValue ?? 0,
                                                          needMin: (args["needMin"] as? NSNumber)?.doubleValue ?? 0))
        case "forge.needMark":
            // The tick on the Sleep head's band (`SleepNeedMark`).
            func number(_ k: String) -> Double { (args[k] as? NSNumber)?.doubleValue ?? 0 }
            let asleep = ((args["asleep"] as? [[NSNumber]]) ?? []).compactMap { pair in
                pair.count == 2 ? (start: pair[0].doubleValue, end: pair[1].doubleValue) : nil
            }
            return CoreRead.json(CoreForgeDisplay.needMark(start: number("start"), end: number("end"), asleep: asleep,
                                                           asleepMin: number("asleepMin"), needMin: number("needMin")))
        case "forge.lumenTileFacts":
            // The Lumen set's steps and weight tiles (`LumenTileFacts`), over the histories the measure tiles read.
            func numbers(_ k: String) -> [Double] { ((args[k] as? [NSNumber]) ?? []).map(\.doubleValue) }
            func days(_ k: String) -> [String] { args[k] as? [String] ?? [] }
            struct Facts: Encodable { let todaySteps: Double?, usualSteps: Double?, weightChange: Double? }
            let steps = LumenTileFacts.steps(days: days("stepsDays"), values: numbers("stepsValues"), today: string("today"))
            return CoreRead.json(Facts(todaySteps: steps.today, usualSteps: steps.usual,
                                       weightChange: LumenTileFacts.weightChange(
                                           days: days("weightDays"), values: numbers("weightValues"),
                                           monthAgo: string("monthAgo"), floor: string("floor"))))
        case "read.hrBuckets":
            // Heart-rate means over `bucket` seconds across every strap (`StoreReader.hrBuckets`), for a span finer
            // than `CoreRead.heartRate`'s five minutes (the Lumen heart card's last half hour at 30 s).
            let rows = await reader.hrBuckets(from: int("from", 0), to: int("to", 0), bucketSeconds: max(1, int("bucket", 300)))
            return CoreRead.json(rows.map { CoreRead.HeartPoint(ts: $0.ts, bpm: $0.bpm) })
        case "forge.usualBand":
            // A nightly vital on its usual band, for the heart page's "Against your usual" rows. A missing night in
            // the history arrives as null.
            guard let value = (args["value"] as? NSNumber)?.doubleValue,
                  let band = CoreForgeDisplay.usualBand(key: string("key"), value: value,
                      history: ((args["history"] as? [Any]) ?? []).map { ($0 as? NSNumber)?.doubleValue })
            else { return "null" }
            return CoreRead.json(band)
        case "metric.detailInsights":
            // A measure's detail page (`MetricDetailInsights`): statistics, change and correlations over the window
            // the page shows. Series arrive as [[day, value], ...].
            func points(_ name: String) -> [(day: String, value: Double)] {
                ((args[name] as? [[Any]]) ?? []).compactMap { pair in
                    guard pair.count == 2, let day = pair[0] as? String, let value = (pair[1] as? NSNumber)?.doubleValue
                    else { return nil }
                    return (day, value)
                }
            }
            return CoreRead.json(await CoreMetricDetail.insights(reader: reader, catalogKey: string("key"),
                catalogSource: string("source"), series: points("series"), windowed: points("windowed"),
                isAll: (args["isAll"] as? Bool) ?? false, revision: int("revision", 0)))
        case "metric.explorer":
            // "All metrics" with its search and filters (`CoreMetricExplorer`), as iOS's `MetricExplorerView` lists it.
            return CoreRead.json(await CoreMetricExplorer.page(args, reader: reader))
        case "metric.explorerSeries":
            // One catalogue entry's whole history, for its own page.
            return CoreRead.json(await CoreMetricExplorer.series(key: string("key"), source: string("source"), reader: reader))
        case "read.liveEffort":
            // Today's Effort as a Today screen must show it: the live score floored at the stored row.
            return CoreRead.json(["value": await CoreRead.liveEffort(
                reader: reader, hrMaxOverride: (args["hrMaxOverride"] as? NSNumber)?.intValue ?? 0,
                age: (args["age"] as? NSNumber)?.intValue ?? 0,
                storedEffort: (args["storedEffort"] as? NSNumber)?.doubleValue,
                mode: DayCycleMode.persisted(args["dayCycleMode"] as? String))])
        case "read.effortRestingHR":
            // The resting heart rate Effort is scored against on a day (`StoreReader.effortRestingHR`), for a
            // workout Android scores itself (a saved session, a strap-filled row).
            return CoreRead.json(["value": await reader.effortRestingHR(day: string("day"))])
        case "read.hasAnyDay":
            // The first-run question, as one boolean: "is there any day at all" (`CoreRead.hasAnyDay`).
            return CoreRead.json(["any": await CoreRead.hasAnyDay(reader: reader)])
        case "read.dailyRows":
            return CoreRead.json(await CoreRead.dailyRows(from: string("from"), to: string("to"), reader: reader))
        case "read.resolvedSeries":
            // `Repository.resolvedSeries`: one metric across every compatible source, first candidate wins per day.
            let r = await MetricResolver.resolve(store: reader.store, key: string("key"), preferredSource: string("source"),
                                                 actualWhoopSource: string("whoopSource"), from: string("from"), to: string("to"),
                                                 suppressedSleepWakeDays: Set(args["suppressedWakeDays"] as? [String] ?? []))
            return CoreRead.json(CoreRead.ResolvedSeries(r))
        case "read.readingsSources":
            // The source each reading of a resolved series is shown under in a readings table
            // (`ScoreProvenance.readingsSources`): a computed day names the watch its inputs came from. Takes the
            // points the caller already resolved as `[[day, source]]`; answers `{day: source}`.
            let points = (args["points"] as? [[String]] ?? []).compactMap { $0.count >= 2 ? (day: $0[0], source: $0[1]) : nil }
            return CoreRead.json(await ScoreProvenance.readingsSources(points: points, metricKey: string("key"),
                                                                       store: reader.store))
        case "read.tileHistory":
            // One Today tile's history, by the route that measure needs (`StoreReader.tileHistory`): the one
            // step resolver for steps, one skin-temperature scale, the gallery's source for the rest. Android
            // asks for the KEY only and never names a source, so the two phones cannot read a tile's history
            // from different places — which is how its weight tile came to have no series at all.
            let key = string("key")
            // The window comes from the shared table unless the caller names one, so neither phone decides
            // how much history a tile holds (`TileMeasures.windowDays`).
            let today = args["today"] as? String ?? LogicalDay.key(Date())
            let from = args["from"] as? String
                ?? MeasureFacts.dayKey(today, minusDays: TileMeasures.windowDays(forKey: key) - 1)
            let to = args["to"] as? String ?? today
            let prefer = SkinTempDisplay.Kind(rawValue: string("skinTempPrefer")) ?? .absolute
            // The merged daily rows are Explore's lowest layer as well as skin temperature's only source, so
            // every key needs them.
            let rows = await CoreRead.dailyRows(from: from, to: to, reader: reader)
            var history = await reader.tileHistory(key: key, from: from, to: to, dailyRows: rows,
                                                   suppressedSleepWakeDays: Set(args["suppressedWakeDays"] as? [String] ?? []),
                                                   skinTempPrefer: prefer,
                                                   manualVO2: manualVO2(args))
            if key == "sleep_total_min" {
                // The latest night as the Sleep tab has it, as the iPhone's tile and page read it.
                let end = Int(Date().timeIntervalSince1970)
                func asleep(_ night: CoreRead.Night) -> Double { night.minutes.map { $0.light + $0.deep + $0.rem } ?? 0 }
                if let night = await CoreRead.nights(from: end - 3 * 86_400, to: end, reader: reader)
                    .filter({ asleep($0) > 0 }).max(by: { $0.endTs < $1.endTs }) {
                    let wakeDay = StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(night.endTs)))
                    if wakeDay <= to {
                        history = TileHistory(TileHistory.withLatestNight(
                            zip(history.days, history.values).map { (day: $0, value: $1) }, wakeDay: wakeDay,
                            asleepMinutes: asleep(night)))
                    }
                }
            }
            return CoreRead.json(CoreTileReading(history, key: key, todayKey: today))
        case "read.metricSeries":
            // One source's stored series verbatim, as `WhoopStore.metricSeries` holds it. These stored reads answer
            // `null` when the store throws, so Android reads Room instead of showing an empty list (`stored`).
            return await stored { try await reader.store.metricSeries(deviceId: string("deviceId"), key: string("key"),
                                                                      from: string("from"), to: string("to")) }
        case "read.metricKeys":
            return await stored { try await reader.store.metricKeys(deviceId: string("deviceId")) }
        case "read.metricCount":
            return await stored {
                let count = try await reader.store.metricSeriesKeyCount(deviceId: string("deviceId"), key: string("key"))
                return ["count": count]
            }
        case "read.appleDaily":
            return await stored { try await reader.store.appleDaily(deviceId: string("deviceId"), from: string("from"), to: string("to")) }
        case "read.dailyMetrics":
            return await stored { try await reader.store.dailyMetrics(deviceId: string("deviceId"), from: string("from"), to: string("to")) }
        case "read.labMarkers":
            // The Lab Book's readings for one category, as Apple's `LabBookView` reads them.
            return await stored { try await reader.store.labRecords(deviceId: string("deviceId"), category: string("category")) }
        case "read.bloodPressure":
            // Both numbers of every reading and the mmHg axis, as Apple's `BloodPressureCard` draws them.
            let from = string("from")
            return await stored { try await reader.store.bloodPressureCourse(deviceId: string("deviceId"), from: from.isEmpty ? nil : from) }
        case "report.appointment":
            // The wearer's own records for the shareable report, as Apple's `TrendsReportSheet` adds them.
            return CoreRead.json(await AppointmentReport.read(
                reader: reader, recordsDevice: string("deviceId"), parts: AppointmentReport.Part.chosen(string("parts")),
                from: string("from"), to: string("to"),
                languageTag: string("lang").isEmpty ? "en" : string("lang")))
        case "labs.importBloodPressure":
            // Health Connect's readings of the window that was read whole; one that failed must not come here.
            struct Wire: Decodable { var readings: [HealthBloodPressure] }
            guard let data = try? JSONSerialization.data(withJSONObject: ["readings": args["readings"] ?? []]),
                  let wire = try? JSONDecoder().decode(Wire.self, from: data), !string("from").isEmpty else { return #"{"error":"args"}"# }
            return await stored {
                let changed = try await reader.store.replaceHealthBloodPressureSnapshot(
                    wire.readings, source: "health-connect", from: string("from"), to: string("to"))
                return ["ok": true, "changed": changed]
            }
        case "labs.removeBloodPressure":
            return await stored {
                try await reader.store.removeHealthBloodPressure(source: "health-connect")
                return ["ok": true]
            }
        case "read.sleepSessions":
            // `StoreReader.unionSleepSessions` and its computed twin: every block of the union with near-identical
            // nights collapsed, naps kept, as `Repository` reads them for the Sleep screens.
            let from = int("from", 0), to = int("to", Int(Date().timeIntervalSince1970)), limit = int("limit", 4000)
            let sessions = int("computed", 0) == 1
                ? await reader.unionComputedSleepSessions(from: from, to: to, limit: limit)
                : await reader.unionSleepSessions(from: from, to: to, limit: limit)
            return CoreRead.json(["sessions": sessions])
        case "read.habitualMidsleep":
            // `Repository.habitualMidsleepSec`: the learned habitual midsleep, nil during the cold start (#547).
            let value = await reader.habitualMidsleepSec(from: int("from", 0), to: int("to", Int(Date().timeIntervalSince1970)),
                                                         offsetSec: int("offsetSec", TimeZone.current.secondsFromGMT()))
            return CoreRead.json(CoreRead.OptionalValue(value: value))
        case "widgets.fitness":
            // The ten fitness widgets' numbers, read as the iPhone's `FitnessWidgetPublisher` reads them.
            return await CoreWidgets.fitness(args, reader: reader)
        case "read.workouts":
            return CoreRead.json(await CoreRead.workouts(days: (args["days"] as? Int) ?? 4000,
                                                         dismissed: args["dismissedWorkouts"] as? [String] ?? [], reader: reader))
        case "read.sessionTitles":
            // The names the wearer gave their strength sessions, keyed "source|startTs", so the Workouts
            // lists show "Push day" where the row's sport reads "Strength Training" (as Apple's lists).
            let now = Int(Date().timeIntervalSince1970)
            return CoreRead.json(await reader.sessionTitles(from: int("from", now - 91 * 86_400), to: int("to", now)))
        case "timeline.oxygen":
            // The blood oxygen readings of a 5.0 or MG for the day's timeline (`StrapOxygen`), and whether there ever were any.
            // With `whoop4` a 4.0's unconfirmed readings instead; `last` asks for when the newest of those was.
            struct Oxygen: Encodable { let points: [StrapOxygen.Point]; let ever: Bool; let last: Int? }
            let store = reader.store, strap = string("deviceId")
            let from = int("from", 0), to = int("to", 0)
            if (args["whoop4"] as? Bool) == true {
                guard let points = try? await StrapOxygen.candidates(store: store, deviceId: strap, from: from, to: to) else { return #"{"error":"read"}"# }
                var last: Int?
                if (args["last"] as? Bool) == true { last = try? await StrapOxygen.latestCandidate(store: store, deviceId: strap) }
                return CoreRead.json(Oxygen(points: points, ever: last != nil || !points.isEmpty, last: last))
            }
            guard let points = try? await StrapOxygen.points(store: store, deviceId: strap, from: from, to: to),
                  let ever = try? await StrapOxygen.ever(store: store, deviceId: strap) else { return #"{"error":"read"}"# }
            return CoreRead.json(Oxygen(points: points, ever: ever, last: nil))
        case "timeline.admit":
            // The new design's Today notices through the one admission rule Apple uses (`TimelineFeed.admit`): a
            // topic speaks at most once a week unless it got clearly worse. The log stays opaque to the host.
            let candidates = (args["candidates"] as? [[String: Any]] ?? []).compactMap { c -> TimelineFeed.Candidate? in
                guard let key = c["key"] as? String, let topic = TimelineFeed.Topic(rawValue: c["topic"] as? String ?? "") else { return nil }
                return TimelineFeed.Candidate(key: key, topic: topic, severity: (c["severity"] as? NSNumber)?.doubleValue ?? 2,
                                              isEvent: (c["isEvent"] as? Bool) ?? false)
            }
            let log = string("log").data(using: .utf8).flatMap { try? JSONDecoder().decode([TimelineFeed.Shown].self, from: $0) } ?? []
            let lessOften = Set(args["lessOften"] as? [String] ?? [])
            let now = Date(timeIntervalSince1970: (args["now"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970)
            let result = TimelineFeed.admit(candidates, log: log, day: string("day"), now: now) { topic in
                lessOften.contains(topic.rawValue) ? 2 * TimelineFeed.cooldownDays : TimelineFeed.cooldownDays
            }
            let encoded = (try? JSONEncoder().encode(result.log)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
            struct Admitted: Encodable { let key: String; let at: Double }
            struct Out: Encodable { let admitted: [Admitted]; let log: String }
            return CoreRead.json(Out(admitted: result.admitted.map { Admitted(key: $0.candidate.key, at: $0.at.timeIntervalSince1970) },
                                     log: encoded))
        case "today.firstWeek":
            // The line at the top of Today in the first week (`FirstWeekLine`). `loading` while the strap's history
            // downloads, with `oldest`, `newest` and `frontier` (Unix seconds) when the app knows them.
            var loading: Int?? = nil
            if args["loading"] as? Bool == true {
                loading = .some(FirstWeekLine.historyPercent(oldestUnix: (args["oldest"] as? NSNumber)?.intValue,
                                                             newestUnix: (args["newest"] as? NSNumber)?.intValue,
                                                             frontierUnix: (args["frontier"] as? NSNumber)?.intValue))
            }
            return CoreRead.json(await CoreHelp.firstWeek(reader: reader, loading: loading))
        case "today.whatIsComing":
            // The list behind the first-week line (`WhatIsComing`): what still needs nights and how many.
            return CoreRead.json(await CoreWhatIsComing.read(reader: reader, sex: string("sex")))
        case "today.firstWeekStart":
            // Setup finished: the first week starts today, whatever older data an import brings later.
            FirstWeekLine.markStart(todayKey: LogicalDay.key(Date())); return ok(true)
        case "tips.enabled":
            if let on = args["set"] as? Bool { HelpTips.setEnabled(on) }
            return CoreRead.json(["enabled": HelpTips.isEnabled()])
        case "today.firstWeekDismiss":
            FirstWeekLine.dismissRecap(); return ok(true)
        case "today.status":
            let maxHR = (args["maxHR"] as? NSNumber)?.doubleValue ?? Double(StrainScorer.defaultMaxHR())
            return CoreRead.json(await CoreTodayStatus.read(reader: reader, maxHR: maxHR, sex: string("sex"),
                                                            dismissedWorkoutSpans: args["dismissedWorkouts"] as? [String] ?? []))
        case "today.snapshot":
            // Today's rings as the iPhone's Today, widget and watch read them (`TodaySnapshot`); `day` pages back.
            let day = string("day")
            return CoreRead.json(CoreTodaySnapshot.out(await CoreTodaySnapshot.snapshot(
                reader: reader, day: day.isEmpty ? nil : day,
                hrvEpoch: double("hrvEpoch", 0), recoveryEpoch: double("recoveryEpoch", 0),
                suppressedWakeDays: Set(args["suppressedWakeDays"] as? [String] ?? []))))
        case "today.activity":
            return CoreRead.json(CoreTodayStatus.activity())
        case "today.setActivity":
            return ok(CoreTodayStatus.setActivity(state: string("state"), duration: string("duration"),
                                                  customUntil: (args["until"] as? NSNumber)?.intValue))
        case "stats.correlate":
            return CoreRead.json(CoreStats.correlate(args))
        default:
            return nil
        }
    }
}
