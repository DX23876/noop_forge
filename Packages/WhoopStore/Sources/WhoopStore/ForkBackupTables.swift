import Foundation

/// The facts about a fork's backup that `importForkBackup` works from: which tables it has, what each one is, and how
/// its names map to this store's. Read from the fork's public source (@gdorgian, commit a39423b2):
/// `Packages/WhoopStore/Sources/WhoopStore/Database.swift` for the tables up to its v71, `ForkData.swift` for the ids
/// it gives to data it took from this app, `Strand/Data/LogCatalog.swift`, `CycleLog.swift`, `DetoxLog.swift`,
/// `SoberGoal.swift` and `SoberPack.swift` for the day log's items.
enum ForkBackupTables {
    /// A store is the fork's when it has these tables with these columns. By tables, because a file can be renamed and
    /// migration names can change.
    static let marks: [String: Set<String>] = [
        "logEntry": ["id", "deviceId", "item", "day", "start", "end", "amount", "unit", "answer", "source"],
        "foodLog": ["id", "name", "servings", "nutrients"],
        "bodyMeasurement": ["id", "ts", "kind", "value"],
        "workoutFeel": ["startTs", "rating"],
        "hrSample": ["deviceId", "ts", "bpm"],
    ]
    /// Tables only this app's stores have.
    static let ownMarks: Set<String> = ["foodLogEntry", "trainingWorkoutNative"]

    struct Stream {
        let table: String
        /// Whether a day is scored from it (`HostWriteTracker.sampleTables`).
        let scored: Bool
        /// A minute this store already holds for the stream keeps its own rows alone: beats have no unique second, and
        /// the step counter of two straps must not alternate.
        var wholeMinutes = false
        /// The newest-rows limit the store keeps for the stream, so an import never pushes own rows out.
        var limit: Int?
    }

    static let streams: [Stream] = [
        Stream(table: "hrSample", scored: true),
        Stream(table: "rrInterval", scored: true, wholeMinutes: true),
        Stream(table: "gravitySample", scored: true),
        Stream(table: "stepSample", scored: true, wholeMinutes: true),
        Stream(table: "respSample", scored: true),
        Stream(table: "skinTempSample", scored: true),
        Stream(table: "spo2Sample", scored: true),
        Stream(table: "sleepStateSample", scored: true),
        Stream(table: "ppgHrSample", scored: true),
        Stream(table: "event", scored: true),
        Stream(table: "v18AuxSample", scored: true, limit: WhoopStore.v18AuxRetentionRows),
        Stream(table: "ppgWaveformSample", scored: false, limit: WhoopStore.ppgWaveformRetentionRows),
        Stream(table: "battery", scored: false),
    ]

    /// Tables that hold no data of the wearer: bookkeeping, caches, what the app derived itself, and registries this
    /// store keeps for itself. `rawBatch` is a queue of undecoded frames whose readings are in the streams.
    static let internalTables: Set<String> = [
        "grdb_migrations", "sqlite_sequence", "cursors", "device", "pairedDevice", "dayOwnership", "rawBatch",
        "dayScanFingerprint", "analysisInputRevision", "analysisDeviceRevision", "dayInputMemo", "scoreInputProvenance",
        "rebuildDayScan",
        "importBatch", "importBatchRange", "finding", "timeZoneHistory",
    ]

    /// Tables that are read by their own step.
    static let mappedTables: Set<String> = [
        "dailyMetric", "metricSeries", "appleDaily", "appleStepHour", "sleepSession", "workout", "liveSession", "journal",
        "labMarker", "ecgReading", "ecgReadingPacket", "liftExercise", "liftSession", "liftSet", "bodyMeasurement",
        "workoutFeel", "logEntry", "foodLog", "foodItem", "foodDayMark",
    ]

    /// Tables this store has no place for yet, and how the report names them.
    static let withoutPlace: [String: ForkBackupReport.NotTaken] = [
        "liftProgram": .trainingPlans, "progressPhoto": .progressPhotos, "mealPlanDay": .mealPlans,
        "coachMessage": .coachChats, "ouraRaw": .otherRecords,
    ]
    /// Child rows of a table above, or a setting beside it: counted with it, not again.
    static let countedWithParent: Set<String> = ["liftProgramItem", "mealPlanDiet"]

    /// The columns the mapped tables of its own have, so a new one is noticed.
    static let mappedColumns: [String: Set<String>] = [
        "liftExercise": ["id", "deviceId", "name", "primaryMuscle", "secondaryMuscles", "createdAt", "lastUsedTs", "definitionJSON"],
        "liftSession": ["id", "deviceId", "startTs", "endTs", "sport", "programId", "programName", "sessionRpe", "note"],
        "liftSet": ["id", "deviceId", "sessionId", "ord", "exercise", "primaryMuscle", "secondaryMuscles", "setIndex",
                    "weightKg", "reps", "rpe", "isWarmup", "startTs", "endTs", "restSec", "note", "setKind"],
        "bodyMeasurement": ["id", "deviceId", "ts", "kind", "value", "note", "waterNote"],
        "workoutFeel": ["deviceId", "startTs", "rating", "ts"],
        "logEntry": ["id", "deviceId", "item", "day", "start", "end", "amount", "unit", "answer", "source", "note",
                     "createdAt", "editedAt"],
        "foodLog": ["id", "deviceId", "name", "brand", "serving", "servings", "grams", "source", "barcode", "foodId",
                    "nutrients", "createdAt", "estimate", "makeup"],
        "foodItem": ["id", "deviceId", "name", "brand", "barcode", "source", "servings", "nutrients", "favorite",
                     "lastUsed", "useCount", "createdAt", "estimate", "ingredients", "makeup"],
        "foodDayMark": ["deviceId", "day", "complete"],
    ]

    /// Sources whose days, nights and workouts this app reads under the same id. A WHOOP is always known, and so is
    /// every device the backup's own registry lists.
    static let knownSources: Set<String> = [
        "apple-health", "health-connect", "xiaomi-band", "oura-api", "oura-import", "garmin-import", "fitbit-import",
        "nutrition-csv", "activity-file", "lifting", "hevy", "hydration", "manual-hrv", "noop-mood",
    ]
    /// Series this store writes itself from the rows behind them.
    static let projectedSources: Set<String> = ["lab-book", "noop-weight", "noop-food"]
    static let cycleSource = "noop-cycle"

    static let computedSuffix = DeviceRegistryStore.computedSuffix

    /// The id a row is kept under here: one WHOOP per person (`WhoopRowFold`), every other source as it is.
    static func target(_ source: String) -> String {
        let computed = source.hasSuffix(computedSuffix)
        let base = computed ? String(source.dropLast(computedSuffix.count)) : source
        let kept = isWhoop(base) ? WhoopRowFold.canonicalId : base
        return computed ? kept + computedSuffix : kept
    }

    static func isWhoop(_ base: String) -> Bool { base == WhoopRowFold.canonicalId || base.hasPrefix("whoop-") }

    // MARK: ids of data that came from this app

    static let ownFoodPrefix = "m-food-forge-", ownWeightPrefix = "forge-weight-", ownWorkoutPrefix = "forge-tw-",
               ownRoutinePrefix = "forge-tr-"

    /// This app's own id behind an id the fork gave to a row it took from here; nil for the fork's own rows.
    static func ownId(_ id: String, prefix: String) -> String? {
        id.hasPrefix(prefix) && id.count > prefix.count ? String(id.dropFirst(prefix.count)) : nil
    }

    // MARK: the day log

    static let soberItems: Set<String> = ["detox", "detoxSlip", "soberPlan", "soberUrge", "soberDay", "soberGoal"]
    static let medicationItems: Set<String> = [
        "painMeds", "sleepMeds", "antiAnxiety", "adhdMeds", "birthControl", "weightLossMeds",
    ]
    static let periodItem = "period", cyclePrefix = "cycle."
    /// The fork's cycle symptoms with the same meaning here (`CycleLog.symptomIds`). The others are counted, not guessed.
    static let cycleSymptoms: [String: String] = [
        "cycle.cramps": "symptom.cramps", "cycle.headache": "symptom.headache", "cycle.bloating": "symptom.bloating",
        "cycle.breast": "symptom.tender_breasts", "cycle.lowerBack": "symptom.back_pain", "cycle.acne": "symptom.acne",
        "cycle.fatigue": "symptom.tired",
    ]
    static let flowKey = "flow", periodStartKey = "period_start"

    /// Log items `SiblingStoreAdoption.itemQuestions` does not carry, with the name the fork shows.
    static let moreItemQuestions: [String: String] = [
        "hotNight": "Too hot in the night", "nightNoise": "Noise in the night", "partnerWoke": "Woken by my partner",
        "headache": "Headache", "fatigue": "Fatigue", "soreMuscles": "Sore muscles", "brainFog": "Brain fog",
        "anxiety": "Anxious", "lowMood": "Low mood", "nausea": "Nausea", "bloating": "Bloating",
        "heartburn": "Heartburn", "upsetStomach": "Upset stomach", "congestion": "Stuffy nose",
        "soreThroat": "Sore throat", "cough": "Cough", "backPain": "Back pain", "jointPain": "Joint pain",
        "dizziness": "Dizziness", "poorSleep": "Restless night", "vape": "Vape or pouch",
    ]

    /// The journal question a log item answers, or nil for an item this store does not know.
    static func journalQuestion(_ item: String) -> String? {
        if item.hasPrefix("q:") { return item.count > 2 ? String(item.dropFirst(2)) : nil }
        return SiblingStoreAdoption.itemQuestions[item] ?? moreItemQuestions[item]
    }

    // MARK: the body

    /// The fork's body measurements → the Lab Book's marker (key, unit). Weight has its own table.
    static let bodyMarkers: [String: (key: String, unit: String)] = [
        "bodyFat": ("body_fat", "%"), "neck": ("neck", "cm"), "shoulders": ("shoulders", "cm"), "chest": ("chest", "cm"),
        "waist": ("waist", "cm"), "hips": ("hips", "cm"), "leftBicep": ("biceps_l", "cm"), "rightBicep": ("biceps_r", "cm"),
        "leftForearm": ("forearm_l", "cm"), "rightForearm": ("forearm_r", "cm"), "leftThigh": ("thigh_l", "cm"),
        "rightThigh": ("thigh_r", "cm"), "leftCalf": ("calf_l", "cm"), "rightCalf": ("calf_r", "cm"),
    ]
    static let bodyCategory = "bodyMeasurement"

    /// Why a weigh-in's water may be off, where one mark here means the same. "Creatine" does not say whether it was
    /// started or stopped, and travel has no mark.
    static func waterMark(_ note: String?) -> BodyWeightRow.WaterMark? {
        for reason in (note ?? "").split(separator: ",") {
            switch reason {
            case "period": return .period
            case "salty": return .saltyOrParty
            case "medicine": return .newMedicine
            default: continue
            }
        }
        return nil
    }

    // MARK: strength

    static let strengthSport = "Strength Training"

    static func muscleGroup(_ token: String?) -> HevyMuscleGroup? {
        guard let muscle = token.flatMap(LiftMuscle.init(rawValue:)) else { return nil }
        switch muscle {
        case .chest: return .chest
        case .frontDelts, .sideDelts, .rearDelts: return .shoulders
        case .triceps: return .triceps
        case .lats: return .lats
        case .upperBack: return .upperBack
        case .traps: return .traps
        case .biceps: return .biceps
        case .forearms: return .forearms
        case .quads: return .quadriceps
        case .hamstrings: return .hamstrings
        case .glutes: return .glutes
        case .adductors: return .adductors
        case .abductors: return .abductors
        case .calves: return .calves
        case .abs: return .abdominals
        case .obliques: return .obliques
        case .lowerBack: return .lowerBack
        case .neck: return .neck
        }
    }

    static func setType(isWarmup: Bool, kind: String?) -> HevySetType {
        if isWarmup { return .warmup }
        switch kind {
        case "drop", "dropSet", "dropset": return .dropset
        case "failure": return .failure
        default: return .normal
        }
    }
}
