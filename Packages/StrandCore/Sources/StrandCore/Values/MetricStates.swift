import Foundation
import StrandAnalytics
import WhoopProtocol
import WhoopStore

// MetricStates.swift: why a metric has no value today, or how far the one it has can be trusted.
//
// One resolver for every metric page of both phones. It repeats no threshold: each limit is the constant of the rule that computes the metric.
// A reason is given only when stored data shows it. Movement, for instance, is known for an hour of stress and for nothing at night,
// so no night is ever said to have failed because of it.
//
// Analysis migration required: no. A readout of stored values.

public enum MetricStates {
    public enum Metric: String, Codable, CaseIterable, Sendable {
        case charge, effort, sleep, stress, hrv, restingHeartRate, breathing, skinTemperature, bloodOxygen, trainingLoad

        /// Read from the night.
        public var isNightly: Bool { ![.effort, .stress, .trainingLoad].contains(self) }
    }

    /// What is known of last night, when it left no value.
    public enum Night: String, Sendable {
        /// Most of it is still on the strap.
        case pending
        case offWrist, hardlyRecorded
        /// The usual wake time has not come yet.
        case ahead
        case unknown
    }

    public struct Facts: Sendable {
        /// Today's own row (`TodaySnapshot.todayRow`) and the whole history up to it.
        public var row: DailyMetric?
        public var days: [DailyMetric]
        public var charge: TodaySnapshot.Charge
        public var night: Night
        /// The active device is a watch.
        public var watch = false
        /// The active device derives breathing from heartbeats: every strap, but not a ring.
        public var breathingFromBeats = true
        /// Whether the strap is connected right now, nil where nobody asked. Without it "about five more minutes" is not true:
        /// nothing the strap measures arrives.
        public var connected: Bool?
        /// The device has a blood oxygen reading of its own.
        public var measuresOxygen = true
        /// Blood oxygen as the strap gave it itself last night, kept beside the daily row, and whether there ever was one.
        public var oxygenCandidate: Double?
        /// Nobody has confirmed that figure: a 4.0's, read from one community decode, and a ring's. A 5.0 and an MG
        /// measure the saturation, so theirs is a measured value like any other.
        public var oxygenUnconfirmed = false
        public var hadOxygenCandidate = false
        /// Last night was staged from too little motion.
        public var sparseMotion = false
        /// Today's heart rate, which counts for effort: readings, and seconds from the first to the last.
        public var pulseReadings = 0
        public var pulseSpan = 0
        /// Today's effort as the ring shows it.
        public var effort: Double?
        /// Today's hours of stress, nil when they were not read. `stressReadings` counts the readings that count for the hour now running.
        public var stress: DaytimeStress.Result?
        public var stressReadings = 0
        /// Whole waking hours of today that the strap has not handed over yet (`waitingHours`).
        public var stressHoursOnStrap = 0
        public var minuteOfDay = 12 * 60
        /// The training load lane: whether it shows a comparison, its learning day (`LaneReading.learningDay`) and whether anything was ever trained.
        public var hasLoad = false
        public var loadLearningDay: Int?
        public var everTrained = false

        public init(row: DailyMetric?, days: [DailyMetric], charge: TodaySnapshot.Charge, night: Night) { self.row = row; self.days = days; self.charge = charge; self.night = night }
    }

    // MARK: The rule

    public static func resolve(_ m: Metric, _ f: Facts) -> ValueState {
        let row = f.row
        /// A value that was measured, or on a watch, estimated from its few readings.
        let plain: ValueState = f.watch ? .estimated(.watch) : .measured
        let night: ValueState = row?.sleepHrOnly == true && !f.watch ? .estimated(.pulseOnly) : plain
        func ever(_ v: (DailyMetric) -> Double?) -> Bool { f.days.contains { v($0) != nil } }
        switch m {
        case .charge:
            switch f.charge {
            case .scored:
                let nights = f.days.lazy.filter { $0.avgHrv != nil }.prefix(Baselines.minNightsTrust).count
                return f.watch ? plain : nights < Baselines.minNightsTrust ? .estimated(.shortBaseline) : night
            case .calibrating: return .learning(daysLeft: f.charge.nightsLeft ?? 1)
            case .carried, .noData: return missing(f, ever: ever(\.recovery))
            }
        case .sleep:
            guard row?.totalSleepMin != nil else { return missing(f, ever: ever(\.totalSleepMin)) }
            return night == .measured && f.sparseMotion ? .estimated(.partial) : night
        case .hrv: return row?.avgHrv != nil ? night : missing(f, ever: ever(\.avgHrv))
        case .restingHeartRate: return row?.restingHr != nil ? night : missing(f, ever: ever { $0.restingHr.map(Double.init) })
        case .breathing:
            guard row?.respRateBpm != nil else { return missing(f, ever: ever(\.respRateBpm)) }
            return f.watch || !f.breathingFromBeats ? plain : .estimated(.beats)
        case .skinTemperature:
            if row?.skinTempDevC != nil { return night }
            // Measured last night, but there is nothing to hold it against yet.
            if row?.skinTempC != nil {
                let nights = f.days.lazy.filter { $0.skinTempC != nil }.prefix(Baselines.minNightsSeed).count
                return nights < Baselines.minNightsSeed ? .learning(daysLeft: Baselines.minNightsSeed - nights) : .unclear
            }
            return missing(f, ever: ever { $0.skinTempC ?? $0.skinTempDevC })
        case .bloodOxygen:
            if row?.spo2Pct != nil { return .measured }
            if f.oxygenCandidate != nil { return f.oxygenUnconfirmed ? .estimated(.unconfirmed) : .measured }
            return f.measuresOxygen ? missing(f, ever: f.hadOxygenCandidate || ever(\.spo2Pct)) : .notSupported
        case .effort:
            if f.effort != nil { return plain }
            if f.connected == false, !f.watch { return .notConnected }
            // `StrainScorer.hasEnoughHeartRate`: so many readings at one a second, or a few of them over long enough.
            if f.pulseReadings >= StrainScorer.minSparseReadings {
                return .wornTooLittle(secondsLeft: max(60, min(StrainScorer.minReadings - f.pulseReadings, Int(StrainScorer.minSpanSeconds) - f.pulseSpan)))
            }
            return .wornTooLittle(secondsLeft: f.watch ? nil : StrainScorer.minReadings - f.pulseReadings)
        case .stress:
            guard let r = f.stress else { return .unclear }
            if r.hours.contains(where: \.hasData) { return plain }
            if r.activityMaskedHours > 0 { return .moved }
            // Worn all morning with the phone elsewhere: the hours are there, only not here. More minutes on the wrist would not help.
            if f.stressHoursOnStrap > 0 { return .notLoaded }
            if f.connected == false, !f.watch { return .notConnected }
            // An hour counts from so many readings in it. A watch needs them spread out, which is no plain amount of time.
            let left = DaytimeStress.minHourHRSamples - f.stressReadings, hour = f.minuteOfDay / 60, rest = 3_600 - f.minuteOfDay % 60 * 60
            guard !f.watch, (DaytimeStress.wakingStartHour..<DaytimeStress.wakingEndHour).contains(hour) else { return .wornTooLittle(secondsLeft: nil) }
            return .wornTooLittle(secondsLeft: left <= rest ? max(60, left) : rest + DaytimeStress.minHourHRSamples)
        case .trainingLoad:
            if f.hasLoad { return .measured }
            if let day = f.loadLearningDay { return .learning(daysLeft: max(1, LaneEngine.learningDays - day + 1)) }
            return f.everTrained ? .unclear : .neverRecorded
        }
    }

    /// Why last night left no value.
    static func missing(_ f: Facts, ever: Bool) -> ValueState {
        switch f.night {
        case .pending: return .notLoaded
        case .ahead: return ever ? .afterNight : .neverRecorded
        case .offWrist: return ever ? .notWorn : .neverRecorded
        case .hardlyRecorded: return .wornTooLittle(secondsLeft: nil)
        case .unknown: return ever ? .unclear : .neverRecorded
        }
    }

    // MARK: Reading the facts

    /// Everything the rule asks for except the stress hours and the training load, which their pages have read already. `snapshot` is Today's own, `days` the
    /// history it was built from.
    public static func facts(reader: StoreReader, snapshot: TodaySnapshot, days: [DailyMetric], window: SleepWindow, effort: Double? = nil,
                             now: Date = Date(), calendar: Calendar = .current) async -> Facts {
        let at = Int(now.timeIntervalSince1970), owner = reader.activeDeviceId
        var f = Facts(row: snapshot.todayRow, days: days.filter { $0.day <= snapshot.localKey }, charge: snapshot.charge, night: .unknown)
        let clock = calendar.dateComponents([.hour, .minute], from: now)
        f.minuteOfDay = (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
        f.watch = HealthStreamMapping.isHealthPlatformDevice(owner)
        let device = (try? DeviceRegistryStore(dbQueue: reader.store.registryWriter).all())?.first { $0.id == owner }
        let ring = DeviceBrandCatalog.isOura(owner)
        f.breathingFromBeats = !ring && !f.watch
        let older = DeviceFamily.forRegistryDevice(model: device?.model, brand: device?.brand) == .whoop4
        f.measuresOxygen = f.watch || ring || !older
        f.oxygenUnconfirmed = ring || older
        let oxygen = await reader.unionMetricSeries(key: "spo2_candidate", from: "2000-01-01", to: snapshot.localKey)
        f.hadOxygenCandidate = !oxygen.isEmpty
        f.oxygenCandidate = oxygen.last { $0.day == snapshot.todayRow?.day }?.value
        if f.hadOxygenCandidate { f.measuresOxygen = true }
        f.night = await night(reader: reader, window: window, now: at, minuteOfDay: f.minuteOfDay, calendar: calendar)
        f.sparseMotion = await reader.allSleepSessions(from: at - 36 * 3_600, to: at).last?.stagingSparse ?? false
        f.effort = snapshot.effort(live: effort)
        if f.effort == nil {
            let hr = await reader.hrSamples(from: Int(calendar.startOfDay(for: now).timeIntervalSince1970), to: at, limit: StrainScorer.minReadings)
            f.pulseReadings = hr.count
            f.pulseSpan = (hr.map(\.ts).max() ?? 0) - (hr.map(\.ts).min() ?? 0)
        }
        return f
    }

    /// Adds today's stress to the facts. The heart rate that counts is the one the beats support, as the reading itself takes it.
    public static func adding(stress: DaytimeStress.Result, to facts: Facts, reader: StoreReader, now: Date = Date(), calendar: Calendar = .current) async -> Facts {
        var f = facts
        f.stress = stress
        if !stress.hours.contains(where: \.hasData), let hour = calendar.dateInterval(of: .hour, for: now)?.start {
            f.stressReadings = await reader.beatSupportedHRSamples(from: Int(hour.timeIntervalSince1970), to: Int(now.timeIntervalSince1970)).count
            if !f.watch, !DeviceBrandCatalog.isOura(reader.activeDeviceId),
               let arrived = (try? await reader.store.latestStrapTimes(deviceId: reader.activeDeviceId))?.history {
                f.stressHoursOnStrap = waitingHours(arrived: arrived, now: now, calendar: calendar)
            }
        }
        return f
    }

    /// The whole waking hours of today before the one now running of which the strap has handed nothing over: `arrived` is the newest second of its history here.
    static func waitingHours(arrived: Int, now: Date, calendar: Calendar) -> Int {
        let midnight = calendar.startOfDay(for: now)
        guard let start = calendar.date(bySettingHour: DaytimeStress.wakingStartHour, minute: 0, second: 0, of: midnight),
              let end = calendar.date(bySettingHour: DaytimeStress.wakingEndHour, minute: 0, second: 0, of: midnight),
              let hour = calendar.dateInterval(of: .hour, for: now)?.start else { return 0 }
        let from = max(start.timeIntervalSince1970, Double(arrived)), to = min(end, hour).timeIntervalSince1970
        return max(0, Int((to - from) / 3_600))
    }

    static func night(reader: StoreReader, window: SleepWindow, now: Int, minuteOfDay: Int, calendar: Calendar) async -> Night {
        // Before the usual wake time, and a while after it, last night is not over.
        guard minuteOfDay * 60 >= window.wakeMinute * 60 + MissingNightRule.graceAfterWake else {
            return await reader.allSleepSessions(from: now - 12 * 3_600, to: now).contains { $0.endTs - $0.effectiveStartTs >= MissingNightRule.mainNightSeconds } ? .unknown : .ahead
        }
        guard let n = await StrapHealth.lastNight(reader: reader, window: window, now: now, calendar: calendar) else { return .unknown }
        // A watch and a ring hand over no motion the way a strap does, so an empty night says nothing about them.
        let strap = !HealthStreamMapping.isHealthPlatformDevice(reader.activeDeviceId) && !DeviceBrandCatalog.isOura(reader.activeDeviceId)
        if strap, n.mostlyPending, n.seconds(.pulse) == 0 { return await everArrived(reader) ? .pending : .unknown }
        switch n.reason {
        case .offWrist: return .offWrist
        case .hardlyRecorded: return .hardlyRecorded
        case nil: return .unknown
        }
    }

    /// Whether the strap ever handed anything over. Without that there is no reason to think it holds the night.
    private static func everArrived(_ reader: StoreReader) async -> Bool {
        (try? await reader.store.latestStrapTimes(deviceId: reader.activeDeviceId))?.history != nil
    }
}
