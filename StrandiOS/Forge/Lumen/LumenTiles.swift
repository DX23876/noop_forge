#if os(iOS)
import SwiftUI
import StrandDesign
import StrandCore
import StrandAnalytics
import StrandTraining
import WhoopStore

/// One half-width tile of the Lumen set (`LumenSlotTile`), bound to this app's figures.
///
/// Every figure comes from the resolver the page it opens reads: the rings' own values for Charge, Effort and Rest
/// (`LumenTodayRings`), `StoreReader.tileHistory` for steps, weight and sleep debt (as the measure tiles), the energy,
/// nutrition, stress and cycle readers of their pages. A read runs when the tile appears and on a data refresh, and is
/// kept so the next build of the tile draws it at once (`ForgeLastValues`).
struct LumenTileView: View {
    let piece: LumenPiece
    @WatchedRepository(.derived, .guidance, .data(.food)) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @UnobservedAppModel private var model: AppModel
    @Environment(\.lumenTodayRings) private var rings
    @AppStorage(UnitPrefs.effortScaleKey) private var effortScaleRaw = ""
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    /// What this tile's read found; nil until the first read finishes.
    @State private var read: Read?

    init(piece: LumenPiece) {
        self.piece = piece
        _read = State(initialValue: ForgeLastValues.value(Self.memoryKey(piece)))
    }

    /// The figures one read produces, whichever tile asked.
    struct Read {
        var lastBeat: (ts: Int, bpm: Double)?
        var steps: Int?
        var usualSteps: Int?
        var burned: Double?
        var stressNow: Double?
        var debtMinutes: Double?
        var routine: String?
        var weights: [(day: String, kg: Double)] = []
        var night: Double?
        var kcalLeft: Double?
        var eatenShare: Double?
    }

    private static func memoryKey(_ piece: LumenPiece) -> String { ForgeLastValues.dayKey("lumen." + piece.rawValue) }

    var body: some View {
        Group {
            switch piece {
            case .heart:
                LiveHeartRateObserver(hub: model.liveHeartRate) { hub in
                    opening(heartFace(hub.reading))
                }
            case .bedtime:
                TimelineView(.everyMinute) { context in opening(bedtimeFace(now: context.date)) }
            case .cycle:
                LumenCycleTile()
            default:
                opening(face)
            }
        }
        .task(id: [AnyHashable(repo.derivedReload), AnyHashable(piece == .food ? repo.reloadKey(.food) : nil)]) { await load() }
    }

    // MARK: Faces

    private struct Face {
        var title: String
        var subtitle: String
        var accessory: LumenSlotTile.Accessory = .none
        var tint: Color? = nil
        var beat: Int? = nil
        var due = false
    }

    private func opening(_ face: Face) -> some View {
        LumenOpening(open: open) {
            LumenSlotTile(symbol: piece.symbol, tint: face.tint ?? piece.tint, title: face.title, subtitle: face.subtitle,
                          accessory: face.accessory, beat: face.beat, dimmed: face.title == "—", due: face.due)
        }
    }

    private var effortScale: EffortScale { UnitPrefs.resolveEffortScale(effortScaleRaw) }

    private var face: Face {
        switch piece {
        case .effort: return effortFace
        case .charge: return chargeFace
        case .sleep: return sleepFace
        case .steps: return stepsFace
        case .calories: return caloriesFace
        case .stress: return stressFace
        case .debt: return debtFace
        case .workout: return workoutFace
        case .weight: return weightFace
        case .food: return foodFace
        case .breathe: return Face(title: String(localized: "Breathe"), subtitle: String(localized: "Two minutes"))
        case .rhythm: return Face(title: String(localized: "Rhythm"), subtitle: String(localized: "Day shape"))
        default: return Face(title: "—", subtitle: piece.galleryTitle)
        }
    }

    private func heartFace(_ reading: LiveHeartRateReading?) -> Face {
        if let reading, reading.source.isLive, reading.bpm > 0 {
            return Face(title: String(localized: "\(reading.bpm) bpm"), subtitle: String(localized: "Heart rate"),
                        accessory: .live, beat: reading.bpm)
        }
        // The newest of the live reading and today's last stored beat, with its time.
        let stored = read?.lastBeat.map { (date: Date(timeIntervalSince1970: TimeInterval($0.ts)), bpm: Int($0.bpm.rounded())) }
        let recent = reading.map { (date: $0.measuredAt, bpm: $0.bpm) }
        if let last = [stored, recent].compactMap({ $0 }).max(by: { $0.date < $1.date }) {
            return Face(title: String(localized: "\(last.bpm) bpm"), subtitle: String(localized: "At \(LumenText.clock(last.date))"))
        }
        guard read != nil else { return Face(title: "—", subtitle: String(localized: "Heart rate")) }
        return Face(title: "—", subtitle: String(localized: "Strap off"))
    }

    private var effortFace: Face {
        let label = String(localized: "Effort today")
        guard rings.ready || rings.effortStored != nil, let stored = rings.effortStored else { return Face(title: "—", subtitle: label) }
        let text = ForgeToday.effortText(stored, scale: effortScale)
        guard let target = TodaySnapshot.effortTarget(advice: repo.trainingGuidance?.advice.effortTarget, ownCharge: rings.ownCharge) else {
            return Face(title: text, subtitle: label, accessory: .progress(stored / 100))
        }
        let t = ForgeToday.targetText(target, scale: effortScale)
        let line: String
        switch ForgeToday.position(effortStored: stored, target: target) {
        case .inside: line = String(localized: "On target")
        case .below: line = String(localized: "Target \(t.low)–\(t.high)")
        case .above: line = String(localized: "Past target")
        }
        let band = max(0, min(1, target.lowerBound / 100))...max(0, min(1, target.upperBound / 100))
        return Face(title: text, subtitle: line, accessory: .target(stored / 100, band))
    }

    private var chargeFace: Face {
        let label = DomainTheme.charge.productName
        guard rings.ready, let charge = rings.charge else { return Face(title: "—", subtitle: label) }
        return Face(title: String(localized: "\(Int(charge.rounded()))%"), subtitle: label, accessory: .progress(charge / 100))
    }

    private var sleepFace: Face {
        let label = String(localized: "Sleep")
        guard let minutes = read?.night else { return Face(title: "—", subtitle: label) }
        return Face(title: LumenText.duration(minutes), subtitle: label, accessory: .progress((rings.rest ?? 0) / 100))
    }

    private var stepsFace: Face {
        guard let steps = read?.steps else { return Face(title: "—", subtitle: String(localized: "Steps today")) }
        guard let usual = read?.usualSteps else { return Face(title: LumenText.grouped(Double(steps)), subtitle: String(localized: "Steps today")) }
        return Face(title: LumenText.grouped(Double(steps)), subtitle: String(localized: "Steps"),
                    accessory: .progress(Double(steps) / Double(max(1, usual))))
    }

    private var caloriesFace: Face {
        guard let burned = read?.burned else { return Face(title: "—", subtitle: String(localized: "kcal today")) }
        return Face(title: LumenText.grouped(burned), subtitle: String(localized: "kcal so far"))
    }

    private var stressFace: Face {
        guard let level = read?.stressNow else { return Face(title: "—", subtitle: String(localized: "Stress now")) }
        let step = LumenStress.step(level)
        return Face(title: LumenStress.name(level), subtitle: String(localized: "Stress now"), tint: LumenPalette.stressSteps[step])
    }

    private func bedtimeFace(now: Date) -> Face {
        guard let bed = ForgeToday.plannedBedtime(now: now) else {
            return Face(title: "—", subtitle: String(localized: "Set a wake time"))
        }
        let title = LumenText.clock(bed)
        // Within four hours the tile says what the Tonight card says, in its words and rounding.
        let minutes = Int(bed.timeIntervalSince(now) / 60)
        guard minutes <= 4 * 60 else { return Face(title: title, subtitle: String(localized: "Bedtime")) }
        return Face(title: title, subtitle: ForgeTonightWidget.bedLine(bed: bed, wake: ForgeToday.plannedWake(now: now), now: now),
                    due: minutes <= 90)
    }

    private var debtFace: Face {
        let label = String(localized: "tile.sleepDebt", defaultValue: "Sleep debt",
                           comment: "Short label under the sleep debt figure on a Today tile; keep to about 11 letters")
        guard let debt = read?.debtMinutes else { return Face(title: "—", subtitle: label) }
        return Face(title: LumenText.duration(debt), subtitle: label)
    }

    private var workoutFace: Face {
        guard read != nil else { return Face(title: "—", subtitle: String(localized: "Next workout")) }
        if let routine = read?.routine { return Face(title: routine, subtitle: String(localized: "Today")) }
        return Face(title: String(localized: "Rest day"), subtitle: String(localized: "No plan today"))
    }

    private var weightFace: Face {
        let units = UnitSystem(rawValue: unitSystemRaw) ?? .metric
        guard let latest = read?.weights.last else { return Face(title: "—", subtitle: String(localized: "Log a weight")) }
        let title = UnitFormatter.massFromKilograms(latest.kg, system: units)
        let monthAgo = Repository.dayString(Date().addingTimeInterval(-30 * 86_400))
        let floor = Repository.dayString(Date().addingTimeInterval(-45 * 86_400))
        let weights = read?.weights ?? []
        guard let change = LumenTileFacts.weightChange(days: weights.map(\.day), values: weights.map(\.kg),
                                                       monthAgo: monthAgo, floor: floor) else {
            return Face(title: title, subtitle: String(localized: "Body weight"))
        }
        let shown = units == .imperial ? change * 2.20462 : change
        let sign = shown > 0.05 ? "+" : shown < -0.05 ? "−" : "±"
        let figure = String(format: "%.1f", locale: AppLanguage.activeLocale, abs(shown))
        return Face(title: title, subtitle: String(localized: "\(sign)\(figure) in 30d",
                                                   comment: "Weight change over the last 30 days, e.g. +0.4 in 30d"))
    }

    private var foodFace: Face {
        guard let left = read?.kcalLeft else { return Face(title: "—", subtitle: String(localized: "Food")) }
        if left < 0 {
            return Face(title: String(localized: "\(LumenText.grouped(-left)) kcal"), subtitle: String(localized: "over goal"),
                        accessory: .progress(1), tint: LumenPalette.foodOver)
        }
        return Face(title: String(localized: "\(LumenText.grouped(left)) kcal"), subtitle: String(localized: "left today"),
                    accessory: .progress(read?.eatenShare ?? 0))
    }

    // MARK: Where a tile opens

    private var open: LumenOpen {
        switch piece {
        case .heart: return .more(.live)
        case .effort: return .forge(.effort(stored: rings.effortStored, charge: rings.ownCharge))
        case .charge: return .forge(.charge)
        case .sleep: return .forge(.rest(rings.rest))
        case .steps: return .tab(Self.measureRoute("steps"))
        case .debt: return .tab(Self.measureRoute("sleep_debt_min"))
        case .weight: return .tab(.weight)
        case .calories: return .tab(.energy)
        case .stress: return .tab(.stress)
        case .bedtime: return .more(.alarms)
        case .workout: return .forge(.weekPlan)
        case .cycle: return .forge(.cycle)
        case .breathe: return .breathe
        case .food: return .forge(.food)
        case .rhythm: return .more(.rhythm)
        default: return .tab(.fullDayChart)
        }
    }

    /// The page a measure tile opens for the same key (`ForgeMeasureWidget`).
    static func measureRoute(_ key: String) -> TabRoute {
        let source = ForgeWidgetMeasures.all.first { $0.key == key }?.source ?? Repository.whoopSource
        return .metricSourced(key: key, source: MetricCatalog.detailSource(key: key, source: source))
    }

    // MARK: Reads

    private func load() async {
        var next = read ?? Read()
        let now = Date()
        switch piece {
        case .heart:
            let midnight = Calendar.current.startOfDay(for: now)
            let buckets = await repo.hrBuckets(from: Int(midnight.timeIntervalSince1970), to: Int(now.timeIntervalSince1970),
                                               bucketSeconds: 300)
            next.lastBeat = buckets.last.map { (ts: $0.ts, bpm: $0.bpm) }
        case .steps:
            let points = await repo.tileHistory(key: "steps", days: TileMeasures.windowDays(forKey: "steps")).points
            let facts = LumenTileFacts.steps(days: points.map(\.day), values: points.map(\.value),
                                             today: Repository.logicalDayKey(now))
            next.steps = facts.today.map { Int($0.rounded()) }
            next.usualSteps = facts.usual.map { Int($0.rounded()) }
        case .calories:
            next.burned = await LumenEnergy.today(repo: repo, profile: profile)?.totalBurnedSoFar
        case .stress:
            next.stressNow = await LumenStress.summary(repo: repo, now: now).stressNow
        case .debt:
            next.debtMinutes = await repo.tileHistory(key: "sleep_debt_min", days: TileMeasures.windowDays(forKey: "sleep_debt_min")).points.last?.value
        case .workout:
            let plan = await repo.nativeTrainingPlan()
            next.routine = TrainingHubModel.routines(in: plan, on: now).first?.title
        case .weight:
            next.weights = await repo.tileHistory(key: "weight", days: 120).points.map { (day: $0.day, kg: $0.value) }
        case .sleep:
            next.night = await ForgeRecentSleep.load(repo: repo, days: 3).nights.max { $0.end < $1.end }.map { $0.asleepMinutes.rounded() }
        case .food:
            let reading = await ForgeNutritionReading.load(repo: repo, profile: profile)
            next.kcalLeft = reading?.goalKcal.map { $0 - (reading?.eatenKcal ?? 0) }
            next.eatenShare = reading?.eatenShare
        default:
            break
        }
        guard !Task.isCancelled else { return }
        read = next
        ForgeLastValues.keep(next, Self.memoryKey(piece))
    }
}

/// The cycle tile: the phase and cycle day the cycle card and page read (`ForgeCycleLoader`), apart from the other
/// tiles so only this one follows the app model's cycle reading.
struct LumenCycleTile: View {
    @WatchedRepository(.refresh, .cycle) private var repo: Repository
    @EnvironmentObject private var appModel: AppModel
    @AppStorage(AppModel.cycleAwarenessKey) private var cycleEnabled = false
    @AppStorage(ForgeCycleSnapshot.fertileKey) private var showFertile = true
    @StateObject private var cycle = ForgeCycleLoader()

    var body: some View {
        // Asked from the body, as the cycle card does: the loader runs once per change of what it depends on.
        let _ = cycle.request(seq: cycleEnabled ? "\(repo.cycleTrackingSeq)-\(repo.refreshSeq)-\(showFertile)-\(appModel.cyclePhase?.phase.rawValue ?? "")" : "off",
                              repo: repo, model: appModel, enabled: cycleEnabled)
        let face = self.face
        LumenOpening(open: .forge(.cycle)) {
            LumenSlotTile(symbol: LumenPiece.cycle.symbol, tint: LumenPiece.cycle.tint, title: face.title,
                          subtitle: face.subtitle)
        }
    }

    private var face: (title: String, subtitle: String) {
        guard cycleEnabled else { return (String(localized: "Cycle"), String(localized: "Set up in Settings")) }
        guard let snap = cycle.snapshot, !cycle.starts.isEmpty else { return (String(localized: "Learning"), String(localized: "Cycle")) }
        return (snap.phase?.title ?? String(localized: "Learning"), snap.cycleDayText)
    }
}

/// The three stress steps the Stress page names (`StressBand`), with the set's colours.
enum LumenStress {
    static func step(_ level: Double) -> Int { level >= DaytimeStress.highBandFloor ? 2 : level >= 1 ? 1 : 0 }

    static func name(_ level: Double) -> String {
        [String(localized: "Low"), String(localized: "Medium"), String(localized: "High")][step(level)]
    }

    static func color(_ level: Double) -> Color {
        [LumenPalette.stressLow, LumenPalette.stressMedium, LumenPalette.stressHigh][step(level)]
    }

    /// Today's stress through the one resolver the day card and the Stress page read (`StressDayCurve`,
    /// `DayHeartSummary`): the stretch scored in the last two hours as "now", the high minutes so far.
    static func summary(repo: Repository, now: Date) async -> (stressNow: Double?, highMinutes: Int, timeline: [DaytimeStress.HourPoint]) {
        let timeline = await StressDayCurve.today(repo: repo, personalBaseline: PuffinExperiment.stressPersonalBaselineEnabled)?
            .result.timeline ?? []
        let s = DayHeartSummary.make(samples: [], sleep: nil, restingBpm: nil, stress: timeline, now: Int(now.timeIntervalSince1970))
        return (s.stressNow, s.highStressMinutes, timeline)
    }
}

/// Today's energy through the read the Energy card and page use (`Repository.energySummaries`).
enum LumenEnergy {
    static func today(repo: Repository, profile: ProfileStore) async -> DailyEnergySummary? {
        let today = Repository.logicalDayKey(Date())
        return await repo.energySummaries(days: 30, profile: Repository.analyticsProfile(profile)).first { $0.day == today }
    }
}
#endif
