import Foundation
import StrandCore

/// The app's pages, once for both phones: what each is called, the words it is found by, and the "All in <tab>" lists
/// they stand in, in order and with their explaining lines. The iPhone reads it here, Android through `pages.all`.
/// Each app keeps only what is its own: the symbol, and how the page opens.
///
/// Why one table: until 2026-12-23 both phones kept their lists and their search by hand. Rows went missing on Android,
/// and pages that were given a place in a list ("Weekly report") were found by neither search.
///
/// Analysis migration required: no. Presentation only.
enum AppPages {
    enum ID: String, CaseIterable {
        // Today
        case charge, momentum, messages, arrangeToday
        // Training
        case trainingStudio, race, exercises, weekPlan, routines, goals, workouts, strength, muscles, endurance, trainingLoad, fitness, trainingSettings
        // Nutrition
        case energyDay, energyPlan, water, foodData
        // Sleep
        case alarms, addSleep, jetLag
        // Health
        case vitals, live, heartDay, ecg, heartRhythm, weight, body, healthRecords, cycle, stress, mood, breathe
        case ageless, history
        // History and comparison, the page behind Health's row
        case trends, weeklyReport, dailyRhythm, whatWorks, allMetrics, compare
        // You
        case achievements, strap, data, learned, help
        // Data, the page behind You's row
        case dataSources, appleHealth, miBand, valuesBySource, sourceChoice, backup, exportAll, shortcutsExport, storage, deleteAll, yourData
        // In no list: found by the search, and from the pages they belong to
        case food, journal, coach, scoringModel, devices, powerSaving, automations
        case intervalsICU, selfHostedPush, testCentre, whatNoopReads, siri
        // Things to do rather than pages: the search carries them out (`HelpTarget`)
        case startWorkout, status, addDevice
        // Round B (`PageReady`): in no list and in no search until the page has its content
        case programmes, movementCheck, daySession, runWalk, planPause, speed, heat, strengthTest, ways, planRoute, privatePlaces, newRoutes, yearInSport
        case mealPlan, shoppingList, labReport, sober, medication, ageSliders, strapHelp, forgecore, bodyScan
        // The record in reach today, skills step by step, repetitions in between
        case recordDay, skillLadders, repCounter
        // What a person has to want first, behind one row in You
        case extras

        /// An action of its tab (a settings sheet, an add sheet) the tab itself carries out.
        var isAction: Bool { [.trainingSettings, .foodData, .addSleep].contains(self) }

        /// What the search does instead of opening a page; both phones already know the way (`HelpTarget`).
        var opens: HelpTarget? {
            switch self {
            case .arrangeToday: return .todayEdit
            case .startWorkout: return .startWorkout
            case .status: return .status
            case .addDevice: return .devices
            case .addSleep: return .addSleep
            default: return nil
            }
        }

        /// Pages only an Apple phone has. Android keeps what the strap does by itself under Strap Actions.
        var appleOnly: Bool { [.shortcutsExport, .siri, .automations].contains(self) }
    }

    /// The tabs, and the pages that are a list themselves: `history` behind Health, `data` behind You.
    enum Tab: String, CaseIterable { case today, training, nutrition, sleep, health, you, history, data }

    /// The topic whose colour a row's symbol takes, and a free hue where its group already shows that colour. The names
    /// are `MenuTopic`'s and `AppleInspiredColorRole`'s (`MenuHue` on Android).
    enum Topic: String { case heart, sleep, training, food, water, coach, body, device, mind, journal, goals, neutral }
    enum Hue: String { case blue, teal, cyan, indigo, purple, pink, red, orange, yellow, green, mint, brown, gray }

    struct Row {
        let id: ID
        let subtitle: String
        let topic: Topic
        var hue: Hue? = nil
        /// A Lab feature: the row says so before its subtitle.
        var lab = false
    }

    struct Group {
        /// Nil for a short list that needs no headings.
        let title: String?
        let rows: [Row]
    }

    /// What a phone decides before a list is drawn: the switches and the device some rows depend on.
    struct Switches: Hashable {
        var cycle = false
        var ageless = true
        var dailyRhythm = false
        /// False with a watch as the source: it never stores the R-R intervals the beat-to-beat picture reads.
        var beatToBeat = true
        var coach = true
        /// False while another page has Nutrition's place in the tab bar (`AppTabs`): Nutrition then leads the You page.
        var nutritionTab = true
        /// False on Android, which has no page for `appleOnly` ids.
        var apple = true
        /// The cycle can be switched on under Extras: the profile allows it, or it is on.
        var cycleOffered = false
        /// Switched on by the wearer under Extras.
        var sober = false
        var medication = false
        /// Switched on by the wearer under Experiments.
        var forgecore = false

        /// Whether Extras has anything to offer. An empty page is no page.
        var extras: Bool { cycleOffered || PageReady.sober || PageReady.medication || PageReady.figure }

        func shows(_ id: ID) -> Bool {
            if id.appleOnly, !apple { return false }
            switch id {
            case .cycle: return cycle
            case .ageless: return ageless
            case .dailyRhythm: return dailyRhythm
            case .heartRhythm: return beatToBeat
            case .coach: return coach
            case .extras: return extras
            case .sober: return PageReady.sober && sober
            case .medication: return PageReady.medication && medication
            case .forgecore: return PageReady.forgecore && forgecore
            case .programmes, .movementCheck: return PageReady.programmes
            case .daySession: return PageReady.daySession
            case .runWalk: return PageReady.runWalk
            case .planPause: return PageReady.planPause
            case .speed: return PageReady.speed
            case .heat: return PageReady.heat
            case .strengthTest: return PageReady.strengthTest
            case .ways: return PageReady.ways
            case .planRoute: return PageReady.planRoute
            case .privatePlaces: return PageReady.privatePlaces
            case .newRoutes: return PageReady.newRoutes
            case .yearInSport: return PageReady.yearInSport
            case .mealPlan: return PageReady.mealPlan
            case .shoppingList: return PageReady.shoppingList
            case .labReport: return PageReady.labReport
            case .ageSliders: return PageReady.ageSliders && ageless
            case .strapHelp: return PageReady.strapHelp && beatToBeat
            case .bodyScan: return PageReady.bodyScan
            case .recordDay: return PageReady.recordDay
            case .skillLadders: return PageReady.skillLadders
            case .repCounter: return PageReady.repCounter
            default: return true
            }
        }

        /// The search finds two private pages before they are switched on: somebody who looks for them is led to Extras.
        func finds(_ id: ID) -> Bool {
            switch id {
            case .sober: return PageReady.sober
            case .medication: return PageReady.medication
            default: return shows(id)
            }
        }
    }

    // MARK: - Names

    static func title(_ id: ID) -> String {
        switch id {
        case .charge: return String(localized: "Charge")
        case .momentum: return String(localized: "Momentum")
        case .messages: return String(localized: "Inbox")
        case .arrangeToday: return String(localized: "Arrange Today")
        case .trainingStudio: return "Training Studio"
        case .race: return String(localized: "Race")
        case .weekPlan: return String(localized: "This week's plan")
        case .exercises: return String(localized: "Exercise library")
        case .routines: return String(localized: "Plans and routines")
        case .goals: return String(localized: "Goals")
        case .workouts: return String(localized: "Workouts")
        case .strength: return String(localized: "Strength")
        case .muscles: return String(localized: "Muscles")
        case .endurance: return String(localized: "Cardio")
        case .trainingLoad: return String(localized: "Training load")
        case .fitness: return String(localized: "Fitness and progress")
        case .trainingSettings: return TrainingFlagshipText.trainingSettings
        case .energyDay: return String(localized: "Energy")
        case .energyPlan: return String(localized: "Energy plan")
        case .water: return String(localized: "Water")
        case .foodData: return String(localized: "Food data")
        case .alarms: return String(localized: "Alarms")
        case .addSleep: return String(localized: "Add a sleep")
        case .jetLag: return String(localized: "Plan a time zone change")
        case .vitals: return String(localized: "Your vitals")
        case .live: return String(localized: "Live readings")
        case .heartDay: return String(localized: "Heart rate")
        case .ecg: return String(localized: "ECG")
        case .heartRhythm: return String(localized: "Heart rhythm")
        case .weight: return String(localized: "Weight")
        case .body: return String(localized: "Body")
        case .healthRecords: return String(localized: "Lab values and blood pressure")
        case .cycle: return String(localized: "Cycle")
        case .stress: return String(localized: "Stress")
        case .mood: return String(localized: "Mood")
        case .breathe: return String(localized: "Breathe")
        case .ageless: return "AgeLess"
        case .trends: return String(localized: "Trends")
        case .weeklyReport: return String(localized: "Weekly report")
        case .dailyRhythm: return String(localized: "Daily rhythm")
        case .whatWorks: return String(localized: "What works")
        case .allMetrics: return String(localized: "All metrics")
        case .compare: return String(localized: "Compare")
        case .food: return String(localized: "Nutrition")
        case .journal: return String(localized: "Journal")
        case .coach: return String(localized: "Coach")
        case .scoringModel: return String(localized: "Your scoring model")
        case .valuesBySource: return String(localized: "Values by source")
        case .devices: return String(localized: "Devices")
        case .dataSources: return String(localized: "Data sources")
        case .strap: return String(localized: "Strap")
        case .powerSaving: return String(localized: "Power saving")
        case .backup: return String(localized: "Backup")
        case .automations: return String(localized: "Automations")
        case .intervalsICU: return "intervals.icu"
        case .selfHostedPush: return String(localized: "Self-hosted push")
        case .testCentre: return String(localized: "Test Centre")
        case .whatNoopReads: return String(localized: "What each strap can do")
        case .appleHealth: return "Apple Health"
        case .miBand: return "Mi Band"
        case .siri: return String(localized: "Siri and Shortcuts")
        case .history: return String(localized: "History and comparison")
        case .achievements: return String(localized: "Achievements")
        case .data: return String(localized: "Data")
        case .learned: return String(localized: "What Forge learned")
        case .help: return String(localized: "Help")
        case .sourceChoice: return String(localized: "Which source counts")
        case .exportAll: return String(localized: "Export everything")
        case .shortcutsExport: return String(localized: "Shortcuts Export")
        case .storage: return String(localized: "Storage")
        case .deleteAll: return String(localized: "Delete everything")
        case .yourData: return String(localized: "Your data")
        case .startWorkout: return String(localized: "Start workout")
        case .status: return String(localized: "Sick, injured or a break")
        case .addDevice: return String(localized: "Add a device")
        case .extras: return String(localized: "Extras")
        case .programmes: return String(localized: "Ready programmes")
        case .movementCheck: return String(localized: "Movement check")
        case .daySession: return String(localized: "Your session for today")
        case .runWalk: return String(localized: "Run with walking breaks")
        case .planPause: return String(localized: "Pause the plan")
        case .speed: return String(localized: "Speed and best times")
        case .heat: return String(localized: "Used to heat")
        case .strengthTest: return String(localized: "Find your weights")
        case .ways: return String(localized: "Routes")
        case .planRoute: return String(localized: "Plan a route")
        case .privatePlaces: return String(localized: "Private places")
        case .newRoutes: return String(localized: "New routes")
        case .yearInSport: return String(localized: "Your year in sport")
        case .mealPlan: return String(localized: "Meal plan")
        case .shoppingList: return String(localized: "Shopping list")
        case .labReport: return String(localized: "Read a report")
        case .sober: return String(localized: "Sober counter")
        case .medication: return String(localized: "Medication plan")
        case .ageSliders: return String(localized: "What if")
        case .strapHelp: return String(localized: "Connection help")
        // One name in every language.
        case .forgecore: return "Core Battery"
        case .bodyScan: return String(localized: "Body scan")
        case .recordDay: return RecordDayText.title.words
        case .skillLadders: return SkillLadderText.title.words
        case .repCounter: return RepCounterText.title.words
        }
    }

    /// Where the search says a page lives. Without its tab, Nutrition lives behind You.
    static func place(_ id: ID, nutritionTab: Bool = true) -> String {
        switch id {
        case .food where !nutritionTab: return String(localized: "You")
        case .charge, .momentum, .messages, .arrangeToday, .status, .forgecore: return String(localized: "Today")
        case .trainingStudio, .race, .exercises, .weekPlan, .routines, .goals, .workouts, .strength, .muscles, .endurance, .trainingLoad, .fitness,
             .trainingSettings, .startWorkout, .programmes, .movementCheck, .daySession, .runWalk, .planPause, .speed, .heat, .strengthTest, .ways, .planRoute, .privatePlaces,
             .newRoutes, .yearInSport, .recordDay, .skillLadders, .repCounter:
            return String(localized: "Training")
        case .energyDay, .energyPlan, .water, .foodData, .food, .mealPlan, .shoppingList: return String(localized: "Nutrition")
        case .alarms, .addSleep, .jetLag: return String(localized: "Sleep")
        case .vitals, .live, .heartDay, .ecg, .heartRhythm, .weight, .body, .healthRecords, .cycle, .stress, .mood, .breathe,
             .ageless, .history, .coach, .labReport, .sober, .medication, .ageSliders, .bodyScan:
            return String(localized: "Health")
        case .trends, .weeklyReport, .whatWorks, .allMetrics, .compare: return title(.history)
        case .journal, .achievements, .strap, .data, .learned, .help, .extras: return String(localized: "You")
        case .dataSources, .appleHealth, .miBand, .valuesBySource, .sourceChoice, .backup, .exportAll, .shortcutsExport, .storage,
             .deleteAll, .yourData:
            return title(.data)
        case .scoringModel, .automations, .intervalsICU, .testCentre, .whatNoopReads, .siri: return String(localized: "Settings")
        case .devices, .addDevice, .powerSaving, .strapHelp: return title(.strap)
        case .dailyRhythm, .selfHostedPush: return String(localized: "Experiments")
        }
    }

    /// The English words a page is found by beside its title; `SearchWordTable` carries them into the other languages.
    static func keywords(_ id: ID) -> [String] { ownKeywords(id) + readyKeywords(id) }

    /// What a page is also found by once a part of it has its content (`PageReady`).
    private static func readyKeywords(_ id: ID) -> [String] {
        let parts: [(Bool, [String])]
        switch id {
        case .workouts:
            parts = [(PageReady.restoreWorkout, ["restore workout", "shorten workout"]), (PageReady.sharePicture, ["share picture"])]
        case .weekPlan: parts = [(PageReady.moveSession, ["move session", "another day"])]
        case .startWorkout:
            parts = [(PageReady.followRoute, ["follow route"]), (PageReady.stepBeat, ["cadence", "metronome"]),
                     (PageReady.trackMode, ["track", "laps", "400 m"])]
        case .endurance: parts = [(PageReady.reserve, ["reserve", "w prime"])]
        case .goals: parts = [(PageReady.weekSuggestion, ["challenge"])]
        default: parts = []
        }
        return parts.filter(\.0).flatMap(\.1)
    }

    private static func ownKeywords(_ id: ID) -> [String] {
        switch id {
        case .charge: return ["recovery", "charge", "readiness", "calibration", "getting to know you"]
        case .momentum: return ["priority", "what matters", "levers", "today"]
        case .messages: return ["inbox", "letters", "coach letter", "updates", "notifications", "news", "messages", "bell"]
        case .trainingStudio: return ["studio", "plan builder", "training plan", "new plan", "hybrid"]
        case .race: return ["race", "competition", "marathon", "half marathon", "triathlon", "target time", "pacing", "taper",
                            "fuelling", "running shoes", "sweat test"]
        case .weekPlan: return ["plan", "schedule", "week"]
        case .exercises: return ["exercise library", "exercises", "technique", "instructions", "how to", "muscle"]
        case .routines: return ["routine", "import", "hevy", "training plan", "start workout"]
        case .goals: return ["target", "milestone", "weekly goal", "monthly goal", "journey", "progress"]
        case .workouts: return ["sessions", "history", "activity", "activities", "exercise", "training"]
        case .strength: return ["lifting", "gym", "volume", "routine", "records", "sessions", "muscle load", "strength analysis",
                                "hevy", "sets", "reps", "1rm", "soreness"]
        case .muscles: return ["body map", "fatigue", "balance", "soreness"]
        case .endurance: return ["endurance", "cardio", "running", "pace", "ride", "cycling", "swimming", "rowing", "distance", "speed", "km"]
        case .trainingLoad: return ["load", "injury", "acute", "chronic", "session RPE", "training stress", "strength load", "cardio load"]
        case .fitness: return ["fitness test", "walk test", "vo2max", "progress"]
        case .energyDay: return ["calories", "kcal", "food", "eaten", "burned"]
        case .energyPlan: return ["maintenance", "deficit", "diet", "tdee", "surplus", "bmr", "calories", "kcal", "intake"]
        case .water: return ["hydration", "drink", "fluid"]
        case .alarms: return ["alarm", "smart alarm", "wake", "wake-up window", "nap"]
        case .jetLag: return ["jet lag", "time zone", "travel", "trip", "flight"]
        case .vitals: return ["heart and vitals", "usual range", "hrv", "resting heart rate", "blood oxygen", "skin temperature"]
        case .live: return ["live heart rate", "live", "zones", "bpm", "now", "start workout"]
        case .heartDay: return ["the whole day", "day chart", "timeline"]
        case .ecg: return ["ekg", "electrocardiogram", "rhythm", "heart", "atrial fibrillation", "WHOOP MG"]
        case .heartRhythm: return ["beat rhythm", "beat-to-beat", "irregular", "beta", "R-R", "regularity", "experimental"]
        case .weight: return ["weigh-in", "kg", "lb", "scale", "forecast"]
        case .body: return ["photos", "waist", "measurements", "blood pressure", "body fat", "composition", "tape", "circumference", "weight", "scale"]
        case .healthRecords: return ["lab book", "biomarkers", "blood tests", "blood pressure", "cholesterol", "imaging", "appointment", "lab results", "health records", "lab values"]
        case .cycle: return ["cycle awareness", "period"]
        case .stress: return ["tension", "calm", "strain"]
        case .mood: return ["mood", "feeling"]
        case .breathe: return ["breathing", "box breathing", "calm", "relax", "biofeedback"]
        case .ageless: return ["age", "healthspan", "fitness age", "biological age", "levers"]
        case .trends: return ["months", "history", "recap"]
        case .weeklyReport: return ["weekly report", "week in review", "recap", "summary"]
        case .dailyRhythm: return ["rhythm age", "circadian", "CosinorAge", "daily rhythm", "day and night"]
        case .whatWorks: return ["insights", "habits", "alcohol", "patterns", "effects", "correlations", "weekly review"]
        case .allMetrics: return ["explore", "metrics", "every signal", "history", "trends"]
        case .compare: return ["correlation", "two metrics", "overlay"]
        case .food: return ["food", "nutrition", "meal", "diary", "protein", "barcode", "calories", "fasting"]
        case .journal: return ["log", "behaviour", "experiment", "caffeine", "alcohol", "supplement", "medication", "mood", "habit"]
        case .coach: return ["chat", "ask", "ai", "svea"]
        case .scoringModel: return ["how scoring works", "intelligence", "forecast", "tomorrow", "scoring", "on-device"]
        case .valuesBySource: return ["your data, fused", "fused", "merged record", "all sources", "sources", "one timeline"]
        case .devices: return ["strap", "pair", "add device", "battery", "bluetooth", "strap health", "training sensors", "power meter",
                               "smart trainer", "chest strap"]
        case .dataSources: return ["import", "apple health", "conflict"]
        case .strap: return ["sync now", "sync", "connection", "strap actions", "heart rate sharing", "battery"]
        case .powerSaving: return ["battery", "recording"]
        case .backup: return ["restore", "export", "icloud"]
        case .automations: return ["shortcuts", "rules"]
        case .intervalsICU: return ["intervals", "icu", "wellness", "upload", "training plan", "activities", "sync"]
        case .selfHostedPush: return ["push", "server", "agent", "tailscale", "inbox", "export"]
        case .testCentre: return ["bug", "log", "diagnostics"]
        case .whatNoopReads: return ["limitations", "4.0", "5.0", "mg"]
        case .appleHealth: return ["health app", "sync", "import"]
        case .miBand: return ["xiaomi", "zepp"]
        case .siri: return ["voice", "shortcut"]
        case .arrangeToday: return ["tiles", "tile", "widgets", "arrange", "edit today", "customize"]
        case .addSleep: return ["add a sleep", "nap", "missed night"]
        case .history: return ["history", "comparison", "trends", "analysis"]
        case .achievements: return ["badges", "medals", "records", "streak"]
        case .data: return ["your data", "data and backup", "import", "export", "backup", "privacy"]
        case .learned: return ["what forge learned", "memory", "patterns"]
        case .help: return ["guide", "how it works", "how to", "support"]
        case .sourceChoice: return ["steps from", "wearable", "watch or strap", "sources"]
        case .exportAll: return ["export", "download my data", "csv", "take along"]
        case .shortcutsExport: return ["shortcuts", "sideload", "health app"]
        case .storage: return ["space", "clean up", "database size"]
        case .deleteAll: return ["delete data", "erase", "reset", "remove everything"]
        case .yourData: return ["privacy", "data protection", "what is recorded", "tracking"]
        case .startWorkout: return ["start training", "record workout", "start workout", "new workout"]
        case .status: return ["sick", "ill", "illness", "injured", "break", "rest day", "status", "active"]
        case .addDevice: return ["add device", "pair", "new strap", "connect strap"]
        case .extras: return ["extras", "private", "optional", "hide"]
        case .programmes: return ["mobility", "stretching", "core", "warm up", "ready plans", "programmes", "abs"]
        case .movementCheck: return ["mobility test", "flexibility", "movement check"]
        case .daySession: return ["session today", "what should I train", "no plan"]
        case .runWalk: return ["couch to 5k", "walk run", "run walk", "start running"]
        case .planPause: return ["pause", "ill", "holiday"]
        case .speed: return ["best times", "personal best", "5k", "10k", "marathon time", "am I getting fitter", "segments"]
        case .heat: return ["heat", "hot", "acclimatisation"]
        case .strengthTest: return ["test week", "one rep max", "find weights"]
        case .ways: return ["map", "ways", "heatmap", "where I ran", "GPX"]
        case .planRoute: return ["route planner", "draw a route", "GPX", "run", "ride", "walk"]
        case .privatePlaces: return ["private place", "home", "hide"]
        case .newRoutes: return ["new route", "loop"]
        case .yearInSport: return ["year", "wrapped", "year in review"]
        case .mealPlan: return ["meal plan", "recipes", "what to eat"]
        case .shoppingList: return ["shopping list", "groceries"]
        case .labReport: return ["blood test", "lab", "report", "scan a report"]
        case .sober: return ["alcohol", "nicotine", "quit", "smoking", "sober"]
        case .medication: return ["medication", "medicine", "pills", "reminder"]
        case .ageSliders: return ["body age what if", "what if", "sliders"]
        case .strapHelp: return ["not connecting", "connection", "troubleshooting", "strap not found"]
        case .forgecore: return ["energy today", "how much is left", "forgecore"]
        case .bodyScan: return ["scan", "3D"]
        case .recordDay: return ["record today", "personal best", "best day", "new record"]
        case .skillLadders: return ["first pull-up", "push-up", "dip", "pistol squat", "handstand", "calisthenics", "skills"]
        case .repCounter: return ["push-ups", "counter", "squats", "daily target", "in between"]
        case .trainingSettings, .foodData: return []
        }
    }

    /// What the search offers, in the order it lists it: every page, and the things to do both phones know a way to.
    static func searchable(_ switches: Switches) -> [ID] {
        ID.allCases.filter { (!$0.isAction || $0.opens != nil) && switches.finds($0) }
    }

    // MARK: - All in <tab>

    /// A list's groups. No page stands under two of them. No colour appears twice in one group.
    static func list(_ tab: Tab, _ switches: Switches = Switches()) -> [Group] {
        groups(tab).map { group in
            Group(title: group.title, rows: group.rows.filter { switches.shows($0.id) && ($0.id != .food || !switches.nutritionTab) }.map { row in
                // Someone who wears a watch has no strap page; their devices take its place on "You".
                guard row.id == .strap, !switches.beatToBeat else { return row }
                return Row(id: .devices, subtitle: String(localized: "Strap, chest strap, ring, Apple Watch"), topic: .device)
            })
        }
    }

    private static func groups(_ tab: Tab) -> [Group] {
        switch tab {
        case .today:
            // Arranging Today stands under its tiles, where the wish comes up, and not in this list.
            return [Group(title: nil, rows: [
                Row(id: .charge, subtitle: String(localized: "What moved it today"), topic: .heart),
                Row(id: .momentum, subtitle: String(localized: "What is next"), topic: .goals),
                Row(id: .messages, subtitle: String(localized: "Letters from the coach and app messages"), topic: .coach),
                Row(id: .forgecore, subtitle: String(localized: "How much is left of today"), topic: .device, lab: true),
            ])]
        case .training:
            // Its settings are the sliders in the tab's header; the muscles are a page of Strength.
            return [Group(title: String(localized: "Train"), rows: [
                Row(id: .trainingStudio, subtitle: String(localized: "Your training planner"), topic: .training, hue: .mint),
                Row(id: .race, subtitle: String(localized: "Target time, course and fuelling"), topic: .training, hue: .cyan),
                Row(id: .exercises, subtitle: String(localized: "Find exercises, instructions and your records"), topic: .training, hue: .blue),
                Row(id: .programmes, subtitle: MovementText.rowLine.words, topic: .training, hue: .indigo),
                Row(id: .weekPlan, subtitle: String(localized: "What is planned for each day"), topic: .training),
                Row(id: .routines, subtitle: String(localized: "Schedule, routines, imports, past sessions"), topic: .training, hue: .brown),
                Row(id: .goals, subtitle: String(localized: "Week, month and long term"), topic: .goals),
                Row(id: .ways, subtitle: String(localized: "Map, routes and private places"), topic: .training, hue: .teal),
                Row(id: .recordDay, subtitle: RecordDayText.subtitle.words, topic: .training, hue: .red),
                Row(id: .skillLadders, subtitle: SkillLadderText.subtitle.words, topic: .training, hue: .purple),
                Row(id: .repCounter, subtitle: RepCounterText.subtitle.words, topic: .training, hue: .pink),
            ]), Group(title: String(localized: "Understand"), rows: [
                Row(id: .workouts, subtitle: String(localized: "Thirteen weeks at a glance"), topic: .training, hue: .green),
                Row(id: .strength, subtitle: String(localized: "Volume, sessions and muscles"), topic: .training, hue: .indigo),
                Row(id: .endurance, subtitle: String(localized: "Load, pace and bests"), topic: .heart),
                Row(id: .trainingLoad, subtitle: String(localized: "Strength and cardio against your usual week"), topic: .training, hue: .teal),
                Row(id: .fitness, subtitle: String(localized: "What your training builds"), topic: .training, hue: .purple),
            ])]
        case .nutrition:
            return [Group(title: nil, rows: [
                Row(id: .energyDay, subtitle: String(localized: "Burned and eaten"), topic: .food),
                Row(id: .energyPlan, subtitle: String(localized: "Maintenance, deficit and what it takes"), topic: .goals),
                Row(id: .water, subtitle: String(localized: "Today and the last week"), topic: .water),
                Row(id: .foodData, subtitle: String(localized: "Targets, sources and reminders"), topic: .device),
            ])]
        case .sleep:
            return [Group(title: nil, rows: [
                Row(id: .alarms, subtitle: String(localized: "Wake alarm and wind-down"), topic: .sleep),
                Row(id: .addSleep, subtitle: String(localized: "A night or a nap the strap missed"), topic: .sleep, hue: .purple),
                Row(id: .jetLag, subtitle: String(localized: "Light and sleep times for a trip"), topic: .sleep, hue: .teal),
            ])]
        case .health:
            return [Group(title: String(localized: "Heart"), rows: [
                Row(id: .vitals, subtitle: String(localized: "Each vital against your usual"), topic: .heart),
                Row(id: .heartDay, subtitle: String(localized: "Through the day, and live"), topic: .heart, hue: .orange),
                Row(id: .ecg, subtitle: String(localized: "Saved readings"), topic: .heart, hue: .cyan),
                Row(id: .heartRhythm, subtitle: String(localized: "Beat to beat, experimental"), topic: .heart, hue: .indigo),
            ]), Group(title: String(localized: "Body"), rows: [
                Row(id: .weight, subtitle: String(localized: "Weigh-ins and trend"), topic: .body),
                Row(id: .body, subtitle: String(localized: "Measurements and composition"), topic: .body, hue: .teal),
                Row(id: .healthRecords, subtitle: String(localized: "Blood tests, blood pressure, appointments"), topic: .body, hue: .blue),
                Row(id: .cycle, subtitle: String(localized: "Phase, period and your nights"), topic: .body, hue: .brown),
                Row(id: .medication, subtitle: String(localized: "What to take and when"), topic: .body, hue: .cyan),
            ]), Group(title: String(localized: "Mind"), rows: [
                Row(id: .stress, subtitle: String(localized: "Through the day"), topic: .mind),
                Row(id: .mood, subtitle: String(localized: "How your days felt"), topic: .mind, hue: .green),
                Row(id: .breathe, subtitle: String(localized: "Guided breathing"), topic: .mind, hue: .indigo),
                Row(id: .sober, subtitle: String(localized: "Your days without"), topic: .mind, hue: .teal),
            ]), Group(title: String(localized: "Over time"), rows: [
                Row(id: .ageless, subtitle: String(localized: "Your body age"), topic: .goals),
                Row(id: .history, subtitle: String(localized: "Trends, weekly report, every measure side by side"), topic: .neutral),
            ])]
        case .history:
            return [Group(title: String(localized: "Over time"), rows: [
                Row(id: .trends, subtitle: String(localized: "Charge, Effort and Rest over months"), topic: .heart),
                Row(id: .weeklyReport, subtitle: String(localized: "Your week read back"), topic: .journal),
                Row(id: .dailyRhythm, subtitle: String(localized: "When you move over the day"), topic: .sleep, lab: true),
            ]), Group(title: String(localized: "Look closer"), rows: [
                Row(id: .whatWorks, subtitle: String(localized: "What went together with your scores"), topic: .coach),
                Row(id: .allMetrics, subtitle: String(localized: "Every measure and its history"), topic: .device),
                Row(id: .compare, subtitle: String(localized: "Measures side by side"), topic: .water),
            ])]
        case .you:
            return [Group(title: nil, rows: [
                // Only while another page has its place in the tab bar.
                Row(id: .food, subtitle: String(localized: "Meals, calories and nutrients"), topic: .food),
                Row(id: .achievements, subtitle: String(localized: "What you reached so far"), topic: .training),
                Row(id: .extras, subtitle: String(localized: "Off until you want it"), topic: .mind),
                Row(id: .strap, subtitle: String(localized: "Battery, sync, devices"), topic: .device),
                Row(id: .data, subtitle: String(localized: "Bring in, back up, export or delete"), topic: .water),
                Row(id: .learned, subtitle: String(localized: "What your answers changed, and how to take it back"), topic: .coach),
                Row(id: .help, subtitle: String(localized: "Short answers and the tour"), topic: .neutral),
            ])]
        case .data:
            return [Group(title: String(localized: "Bring in"), rows: [
                Row(id: .dataSources, subtitle: String(localized: "WHOOP, Fitbit, Oura, Garmin, Hevy, workout files and other apps"), topic: .device),
                Row(id: .appleHealth, subtitle: String(localized: "What Forge reads there"), topic: .body),
                Row(id: .miBand, subtitle: String(localized: "What came from your Mi Band"), topic: .training),
                Row(id: .valuesBySource, subtitle: String(localized: "The same value from each device, side by side"), topic: .coach),
                Row(id: .sourceChoice, subtitle: String(localized: "Which device Forge counts when several measure"), topic: .neutral),
            ]), Group(title: String(localized: "Back up"), rows: [
                Row(id: .backup, subtitle: String(localized: "Folder, daily backup, restore"), topic: .water),
            ]), Group(title: String(localized: "Take along or delete"), rows: [
                Row(id: .exportAll, subtitle: String(localized: "Everything as files you can open"), topic: .device),
                Row(id: .shortcutsExport, subtitle: String(localized: "For an install that has no access to Apple Health"), topic: .sleep),
                Row(id: .storage, subtitle: String(localized: "What takes up space, and a clean-up"), topic: .neutral),
                Row(id: .deleteAll, subtitle: String(localized: "Removes everything Forge stored on this phone"), topic: .heart),
            ]), Group(title: String(localized: "Privacy"), rows: [
                Row(id: .yourData, subtitle: String(localized: "What is recorded, where it is kept and every way out"), topic: .journal),
            ])]
        }
    }
}
