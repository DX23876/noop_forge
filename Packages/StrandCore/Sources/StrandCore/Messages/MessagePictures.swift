import Foundation

/// Which photograph stands on a message of Today's card (backlog plan "Bilder für die Nachrichtenkarte"). Decided here
/// once, so both phones show the same picture for the same message: the group of the message, what fits the hour and the
/// season, the wearer's version, not one shown in the last three days while another is left, and from the rest a fixed
/// sum over the day and the message. Never chance, and never a guess about the wearer or the weather.
///
/// Analysis migration required: no. Presentation only.
public enum MessagePictures {
    public enum Hour: Sendable { case any, morning, daytime, evening }
    public enum Season: Sendable { case spring, summer, autumn, winter }
    public enum Weather: String, Sendable { case rain, snow }

    public struct Picture: Sendable {
        public let name: String
        public let group: String
        let hour: Hour
        let seasons: [Season]
        let weather: Weather?
        /// Only for a goal known to be about training or sleep (`harmless`): a cake never stands beside a goal about
        /// weight, food or drinking.
        let careful: Bool
        /// The one sport it shows (`PlannedDay.Family`): only beside a message about a session of that sport, so a bicycle
        /// never stands beside a swim. Nil for a picture that shows none.
        let sport: String?

        init(_ name: String, _ group: String, _ hour: Hour, seasons: [Season] = [], weather: Weather? = nil, careful: Bool = false,
             sport: String? = nil) {
            self.name = name
            self.group = group
            self.hour = hour
            self.seasons = seasons
            self.weather = weather
            self.careful = careful
            self.sport = sport
        }

        /// "female" and "male" for the two versions of a scene with a person in it, nil for a picture for everybody.
        var version: String? { name.hasSuffix("_f") ? "female" : name.hasSuffix("_m") ? "male" : nil }
    }

    /// What the choice stands on. Everything the phone does not know stays nil and leaves the picture that needs it out.
    public struct Context: Sendable {
        /// The hour of the wearer's clock, 0 to 23.
        public var hour: Int
        public var month: Int
        /// The region's code ("DE"); nil or a tropical one gives no seasonal picture.
        public var region: String?
        /// What the wearer entered themselves, nil when nothing was ever entered: never the app's fallback.
        public var sex: String?
        /// Only when the weather may be asked for and it is so.
        public var weather: Weather?
        /// The pictures the app carries. A name that is not among them is never chosen.
        public var available: Set<String>

        public init(hour: Int, month: Int, region: String?, sex: String?, weather: Weather? = nil, available: Set<String>) {
            self.hour = hour
            self.month = month
            self.region = region
            self.sex = sex
            self.weather = weather
            self.available = available
        }
    }

    /// What a goal may measure for a careful picture to stand beside it: training, movement and sleep. Whatever is not in
    /// this list, or not known, is taken for a goal about the body or about eating and drinking.
    static let harmless: Set<String> = [
        "workouts", "trainingMinutes", "distance", "stepDays", "sleepNights", "sleepAverage", "zoneMinutes", "workingSets",
        "restDays", "strengthMinutes", "moderateMinutes", "vigorousMinutes",
        "distanceTotal", "minutesTotal", "workoutsTotal", "stepsTotal", "longestDistance", "paceAverage", "stepsAverage",
        "sleepConsistency", "weeklyAdherence", "liftSquat", "liftBench", "liftDeadlift", "liftPress", "liftRow"]

    /// How many days a picture rests before it may stand there again.
    public static let restDays = 3

    /// Regions south of the equator with four seasons, half a year from ours.
    static let southern: Set<String> = ["AR", "AU", "BW", "CL", "FK", "LS", "MZ", "NA", "NZ", "PY", "SZ", "UY", "ZA", "ZW"]
    /// Regions around the equator: neither summer nor winter as these pictures mean it.
    static let tropical: Set<String> = [
        "AO", "BB", "BF", "BI", "BJ", "BN", "BO", "BR", "BZ", "CD", "CF", "CG", "CI", "CM", "CO", "CR", "CU", "CV", "DJ", "DM",
        "DO", "EC", "ET", "FJ", "GA", "GD", "GF", "GH", "GM", "GN", "GP", "GQ", "GT", "GW", "GY", "HN", "HT", "ID", "IN", "JM",
        "KE", "KH", "KI", "KM", "LA", "LC", "LK", "LR", "MG", "ML", "MM", "MQ", "MR", "MU", "MV", "MW", "MY", "NE", "NG", "NI",
        "PA", "PE", "PG", "PH", "PR", "RE", "RW", "SB", "SC", "SD", "SG", "SL", "SN", "SO", "SR", "SS", "SV", "TD", "TG", "TH",
        "TL", "TO", "TT", "TV", "TZ", "UG", "VC", "VE", "VN", "VU", "WS", "YE", "ZM"]

    static func season(month: Int, region: String?) -> Season? {
        guard let region, region.count == 2, !tropical.contains(region), (1...12).contains(month) else { return nil }
        let m = southern.contains(region) ? (month + 5) % 12 + 1 : month
        switch m {
        case 3...5: return .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }

    static func fits(_ hour: Hour, at h: Int) -> Bool {
        switch hour {
        case .any: return true
        case .morning: return (4..<12).contains(h)
        case .daytime: return (8..<19).contains(h)
        case .evening: return h >= 17 || h < 4
        }
    }

    /// The picture for the message `id` of `group` on `day`, or nil when none fits: the card is complete without one.
    /// `recent`: the pictures of the last days, which rest while another is left. `subject`: what the message's goal
    /// measures or the sport of its session, nil when it is not known.
    public static func pick(group: String, day: String, id: String, context: Context, recent: Set<String> = [],
                            subject: String? = nil) -> String? {
        let season = season(month: context.month, region: context.region)
        let fitting = all.filter { p in
            guard p.group == group, context.available.contains(p.name), fits(p.hour, at: context.hour) else { return false }
            if !p.seasons.isEmpty, !(season.map(p.seasons.contains) ?? false) { return false }
            if let weather = p.weather, weather != context.weather { return false }
            if p.careful, !(subject.map(harmless.contains) ?? false) { return false }
            if let sport = p.sport, sport != subject { return false }
            if let version = p.version, let sex = context.sex, sex == "female" || sex == "male" { return version == sex }
            return true
        }.map(\.name).sorted()
        let rested = fitting.filter { !recent.contains($0) }
        let from = rested.isEmpty ? fitting : rested
        guard !from.isEmpty else { return nil }
        return from[Int(fnv1a(day + "|" + id) % UInt64(from.count))]
    }

    /// FNV-1a over the UTF-16 units, the platform-neutral sum the fork uses wherever both phones must agree.
    static func fnv1a(_ text: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for unit in text.utf16 { h = (h ^ UInt64(unit)) &* 0x100_0000_01b3 }
        return h
    }

    /// Every picture by name, whether the app carries its file yet or not (`Context.available`).
    public static let all: [Picture] = [
        .init("msg_ready_door_f", "ready", .morning),
        .init("msg_ready_door_m", "ready", .morning),
        .init("msg_ready_bike", "ready", .morning),
        .init("msg_ready_stairs", "ready", .morning),
        .init("msg_normal_bag", "normal", .morning),
        .init("msg_normal_kitchen", "normal", .morning),
        .init("msg_easy_window_rain", "easy", .morning, weather: .rain),
        .init("msg_easy_dog", "easy", .morning),
        .init("msg_easy_kettle", "easy", .morning),
        .init("msg_rest_sofa", "rest", .any),
        .init("msg_rest_shoes", "rest", .any),
        .init("msg_strength_bar_f", "strength", .any),
        .init("msg_strength_bar_m", "strength", .any),
        .init("msg_cardio_ride", "cardio", .daytime),
        .init("msg_done_bench_f", "done", .any),
        .init("msg_done_bench_m", "done", .any),
        .init("msg_done_shoes", "done", .any),
        .init("msg_bed_lamp", "bed", .evening),
        .init("msg_bed_curtain", "bed", .evening),
        .init("msg_morningletter_table", "morningletter", .morning),
        .init("msg_eveningletter_chair", "eveningletter", .evening),
        .init("msg_record_hill_f", "record", .daytime),
        .init("msg_record_hill_m", "record", .daytime),
        .init("msg_journal_kitchen_table", "journal", .evening),
        .init("msg_food_cook_f", "food", .evening),
        .init("msg_food_cook_m", "food", .evening),
        .init("msg_move_stairs", "move", .daytime),
        .init("msg_ready_stretch_f", "ready", .morning),
        .init("msg_ready_stretch_m", "ready", .morning),
        .init("msg_ready_field_spring", "ready", .morning, seasons: [.spring]),
        .init("msg_ready_lake_summer", "ready", .morning, seasons: [.summer]),
        .init("msg_ready_leaves_autumn", "ready", .morning, seasons: [.autumn]),
        .init("msg_ready_breath_winter", "ready", .morning, seasons: [.winter]),
        .init("msg_normal_locker_f", "normal", .daytime),
        .init("msg_normal_locker_m", "normal", .daytime),
        .init("msg_normal_street", "normal", .daytime),
        .init("msg_normal_gym_empty", "normal", .daytime),
        .init("msg_easy_porch_f", "easy", .morning),
        .init("msg_easy_porch_m", "easy", .morning),
        .init("msg_easy_roll", "easy", .evening),
        .init("msg_easy_bench_autumn", "easy", .daytime, seasons: [.autumn]),
        .init("msg_easy_towpath_summer", "easy", .evening, seasons: [.summer]),
        .init("msg_easy_snow_walk", "easy", .daytime, seasons: [.winter], weather: .snow),
        .init("msg_rest_reading_f", "rest", .daytime),
        .init("msg_rest_reading_m", "rest", .daytime),
        .init("msg_rest_bath", "rest", .evening),
        .init("msg_rest_hammock_summer", "rest", .daytime, seasons: [.summer]),
        .init("msg_rest_blanket_winter", "rest", .daytime, seasons: [.winter]),
        .init("msg_rest_cat", "rest", .any),
        .init("msg_strength_kettlebell", "strength", .any),
        .init("msg_strength_row_f", "strength", .any),
        .init("msg_strength_row_m", "strength", .any),
        .init("msg_cardio_path", "cardio", .daytime),
        .init("msg_cardio_pool", "cardio", .any),
        .init("msg_cardio_rower", "cardio", .any),
        .init("msg_done_run_f", "done", .daytime, sport: "running"),
        .init("msg_done_run_m", "done", .daytime, sport: "running"),
        .init("msg_done_bike_wall", "done", .daytime, sport: "cycling"),
        .init("msg_done_pool_edge", "done", .any, sport: "swimming"),
        .init("msg_done_hiker", "done", .daytime, sport: "hiking"),
        .init("msg_done_towel_evening", "done", .evening),
        .init("msg_bed_teeth", "bed", .evening),
        .init("msg_bed_stairs", "bed", .evening),
        .init("msg_bed_cup", "bed", .evening),
        .init("msg_bed_window_summer", "bed", .evening, seasons: [.summer]),
        .init("msg_bed_bottle_winter", "bed", .evening, seasons: [.winter]),
        .init("msg_bed_early", "bed", .evening),
        .init("msg_morningletter_sill", "morningletter", .morning),
        .init("msg_morningletter_doormat", "morningletter", .morning),
        .init("msg_morningletter_bed_edge", "morningletter", .morning),
        .init("msg_eveningletter_balcony", "eveningletter", .evening, seasons: [.spring, .summer]),
        .init("msg_eveningletter_desk", "eveningletter", .evening),
        .init("msg_week_monday", "week", .morning),
        .init("msg_week_shoes_row", "week", .morning),
        .init("msg_week_calendar_window", "week", .morning),
        .init("msg_record_bar_done_f", "record", .any),
        .init("msg_record_bar_done_m", "record", .any),
        .init("msg_record_cairn", "record", .daytime),
        .init("msg_goal_gate", "goal", .daytime),
        .init("msg_goal_cake", "goal", .daytime, careful: true),
        .init("msg_goal_map", "goal", .daytime),
        .init("msg_goal_notebook", "goal", .evening),
        .init("msg_journal_tram", "journal", .evening),
        .init("msg_journal_yesterday", "journal", .morning),
        .init("msg_food_board", "food", .evening),
        .init("msg_food_breakfast", "food", .morning),
        .init("msg_food_lunchbox", "food", .daytime),
        .init("msg_food_market", "food", .daytime),
        .init("msg_water_tap", "water", .daytime),
        .init("msg_move_chair", "move", .daytime),
        .init("msg_move_evening_walk", "move", .evening),
        .init("msg_move_errand_rain", "move", .daytime, weather: .rain),
        .init("msg_session_keys", "session", .daytime),
        .init("msg_session_lights", "session", .evening),
        .init("msg_session_track", "session", .daytime),
        .init("msg_stress_breath", "stress", .daytime),
        .init("msg_stress_window", "stress", .daytime),
        .init("msg_morningtalk_bed", "morningtalk", .morning),
        .init("msg_morningtalk_feet", "morningtalk", .morning),
        .init("msg_habit_path_worn", "habit", .daytime),
        .init("msg_comeback_coat", "comeback", .daytime),
        .init("msg_ready_dawn_city", "ready", .morning, seasons: [.autumn, .winter]),
        .init("msg_normal_swimbag", "normal", .daytime, seasons: [.summer]),
        .init("msg_easy_nap", "easy", .daytime),
        .init("msg_rest_workshop", "rest", .daytime),
        .init("msg_done_rain", "done", .daytime, weather: .rain),
        .init("msg_measure_tape", "measure", .morning),
        .init("msg_cycle_calendar_plant", "cycle", .any),
        .init("msg_medication_glass", "medication", .morning),
        .init("msg_counter_boat", "counter", .any),
        .init("msg_heat_fountain", "heat", .daytime, seasons: [.summer]),
        .init("msg_heat_shade", "heat", .morning, seasons: [.summer]),
        .init("msg_pause_boots_waiting", "pause", .any),
        .init("msg_pause_suitcase", "pause", .any),
        .init("msg_runwalk_two", "runwalk", .daytime),
        .init("msg_testweek_chalk", "testweek", .any),
        .init("msg_route_signpost", "route", .daytime),
        .init("msg_mealplan_pot", "mealplan", .evening),
        .init("msg_mealplan_fridge", "mealplan", .daytime),
        .init("msg_fasting_plate", "fasting", .any),
        .init("msg_medal_hook_f", "medal", .evening),
        .init("msg_medal_hook_m", "medal", .evening),
        .init("msg_quest_stones", "quest", .morning),
        .init("msg_sportyear_box", "sportyear", .any, seasons: [.winter]),
        .init("msg_race_eve_chair", "race", .evening),
        .init("msg_race_waiting_f", "race", .morning),
        .init("msg_race_waiting_m", "race", .morning),
        .init("msg_trip_window_seat", "trip", .any),
        .init("msg_learned_pebbles", "learned", .daytime),
        .init("msg_newyear_frost", "newyear", .morning, seasons: [.winter]),
        .init("msg_birthday_candle", "birthday", .any),
        // In the app already, for pages of their own.
        .init("yearLetterHero", "yearletter", .any),
        .init("jetLagHero", "trip", .any),
        .init("jetLagPlanPhoto", "trip", .any),
        .init("fastingHero", "fasting", .any),
    ]
}
