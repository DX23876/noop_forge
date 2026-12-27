import Foundation

/// Everything that may speak to the wearer on Today's one message card ("Voice", owner 2026-12-26) and what holds for it
/// on both phones: who speaks, whether it is a warning, when it makes sense, which group its picture comes from and
/// where a tap leads. A kind is a plain key: an `AppMessageKind` or `MomentumKind` raw value as it is, "advice.<reason>",
/// "state.<state>" or "hint.<what>".
///
/// Analysis migration required: no. Presentation only.
public enum MessageKinds {
    /// Who speaks: the ring the card's tip points at, the coach's face, the strap's picture, or nobody.
    public enum Speaker: String, Codable, Sendable { case charge, effort, rest, coach, strap, none }

    /// When a message makes sense. Outside of it a message is not on the card; when it is over it goes to the inbox.
    public enum Window: Equatable, Sendable {
        /// As long as whoever raised it still raises it.
        case always
        case hours(Int)
        case days(Int)
        /// From when it came until this hour of its day.
        case until(Int)
        /// Between two hours of the day.
        case between(Int, Int)
        /// From this hour until the bedtime.
        case evening(from: Int)
        /// From this many hours before the bedtime until this many after it.
        case aroundBedtime(before: Int, after: Int)
        /// From when it came until this many hours before the bedtime.
        case untilBeforeBedtime(Int)
        /// Never on the card: news for the list only.
        case inboxOnly
    }

    public struct Traits: Equatable, Sendable {
        public var speaker: Speaker
        /// 0 for a message, 1 for the strap's warnings, 2 for health and safety: a warning stands before everything else.
        public var warning: Int
        public var window: Window
        /// The group its picture comes from (`MessagePictures`), nil for a kind that has none.
        public var picture: String?
        /// What it is about: of two messages about one matter only the first speaks.
        public var matter: String?
        /// The page a tap opens, a key both shells know. Nil leaves it to the message.
        public var page: String?
        /// Its place among messages that came in one go: advice, question, letter, the rest.
        public var rank: Int

        init(_ speaker: Speaker, _ window: Window, picture: String? = nil, matter: String? = nil, page: String? = nil,
             warning: Int = 0, rank: Int = 3) {
            self.speaker = speaker
            self.window = window
            self.picture = picture
            self.matter = matter
            self.page = page
            self.warning = warning
            self.rank = rank
        }
    }

    /// The matters said once a day: when one of their messages was read, no other wording of it follows that day.
    static let oncePerDay: Set<String> = ["advice", "bed", "session"]

    /// The traits of a kind; one nobody listed speaks for itself, for a day, without a picture.
    public static func traits(_ kind: String) -> Traits { table[kind] ?? Traits(.none, .days(1)) }

    public static func isKnown(_ kind: String) -> Bool { table[kind] != nil }

    static let table: [String: Traits] = {
        var t: [String: Traits] = [:]
        // The strap.
        for k in ["battery-low", "battery-runtime", "battery-stale"] {
            t[k] = Traits(.strap, .always, matter: "strap", page: "devices")
        }
        for k in ["battery-critical", "battery-bedtime", "strap-locked", "not-worn", "strapBattery", "hint.strapSync"] {
            t[k] = Traits(.strap, .always, matter: "strap", page: "devices", warning: 1)
        }
        t["night-missing"] = Traits(.strap, .always, matter: "night", page: "devices", warning: 1)
        t["battery-full"] = Traits(.strap, .hours(2), matter: "strap", page: "devices")
        t["caughtUp"] = Traits(.strap, .days(1), page: "sleep")
        t["hint.olderRecords"] = Traits(.strap, .always, page: "devices")
        t["hint.firstSync"] = Traits(.strap, .always, page: "devices")
        // Health.
        for k in ["illness", "healthAlert"] { t[k] = Traits(.charge, .always, matter: "illness", page: "charge", warning: 2) }
        t["advice.safety"] = Traits(.charge, .always, matter: "advice", page: "advice", warning: 2)
        t["resting-hr-up"] = Traits(.charge, .until(20), page: "health")
        t["skin-temp-up"] = Traits(.charge, .until(20), page: "health")
        t["hrvTrend"] = Traits(.charge, .days(1), page: "charge")
        // The advice of the day. One matter whatever words it comes in.
        func advice(_ reasons: [String], _ speaker: Speaker, _ picture: String?) {
            for r in reasons {
                t["advice." + r] = Traits(speaker, .untilBeforeBedtime(3), picture: picture, matter: "advice", page: "advice", rank: 0)
            }
        }
        advice(["planned", "behindGoal"], .charge, "ready")
        advice(["steady", "noNight"], .charge, "normal")
        advice(["plannedShorter", "lowCharge", "bothWellAbove"], .charge, "easy")
        advice(["strainedRecovery", "illness"], .charge, "rest")
        advice(["cardioWellAbove"], .effort, "strength")
        advice(["strengthWellAbove"], .effort, "cardio")
        t["advice.done"] = Traits(.effort, .hours(3), picture: "done", matter: "done", page: "training", rank: 2)
        for k in ["recoveryRead", "trainingSuggestion", "trainingAdvice", "restDayNeeded"] {
            t[k] = Traits(.charge, .untilBeforeBedtime(3), picture: k == "restDayNeeded" ? "rest" : "normal", matter: "advice",
                          page: "charge", rank: 1)
        }
        // The state of the day.
        t["state.unwell"] = Traits(.charge, .days(1), picture: "rest", matter: "advice", page: "status", rank: 0)
        t["statusOverride"] = t["state.unwell"]
        t["state.welcomeBack"] = Traits(.none, .days(1), picture: "comeback")
        t["state.nightPending"] = Traits(.rest, .always, matter: "night", page: "sleep", rank: 0)
        for k in ["state.strapSilent", "state.recalibrating", "state.noRings", "calibrating"] {
            t[k] = Traits(.strap, .always, matter: k == "state.strapSilent" ? "strap" : "calibrating", page: "devices")
        }
        t["backOnFeet"] = Traits(.charge, .until(12), picture: "comeback", page: "momentum", rank: 1)
        // Sleep.
        t["sleep-debt"] = Traits(.rest, .evening(from: 17), picture: "bed", matter: "bed", page: "sleep")
        t["sleepCatchUp"] = Traits(.rest, .aroundBedtime(before: 1, after: 1), picture: "bed", matter: "bed", page: "sleep")
        t["bedtimeTarget"] = t["sleepCatchUp"]
        t["morningTalk"] = Traits(.rest, .until(12), picture: "morningtalk", page: "momentum", rank: 1)
        t["smart-alarm"] = Traits(.rest, .inboxOnly)
        t["hint.firstWeek"] = Traits(.rest, .always, page: "whatIsComing")
        t["hint.jetLag"] = Traits(.rest, .always, picture: "trip", page: "jetLag")
        // Training and movement.
        t["inactivity"] = Traits(.effort, .hours(1), picture: "move")
        t["personal-best"] = Traits(.effort, .days(1), picture: "record", page: "training")
        t["workoutMoment"] = Traits(.effort, .hours(3), picture: "done", matter: "done", page: "momentum", rank: 1)
        t["trainingNote"] = Traits(.effort, .days(1), picture: "comeback", page: "training")
        t["planDeviation"] = Traits(.effort, .between(12, 21), picture: "session", matter: "session", page: "training")
        t["weeklyTrainingGoal"] = Traits(.effort, .between(8, 20), picture: "session", matter: "session", page: "training")
        t["stepGoal"] = Traits(.effort, .between(15, 20), picture: "move", matter: "steps", page: "momentum")
        t["stepsBelowUsual"] = t["stepGoal"]
        t["stepGoalReached"] = Traits(.effort, .until(22), picture: "habit", page: "momentum")
        // Goals and habits.
        for k in ["goal-achieved", "goal-milestone", "goal-review", "milestone", "weightMilestone", "goalCheckIn"] {
            t[k] = Traits(.none, .days(1), picture: "goal", page: "goals")
        }
        t["day-streak"] = Traits(.none, .days(1), picture: "habit", page: "goals")
        t["streak"] = t["day-streak"]
        t["hint.weighIn"] = Traits(.none, .days(1), page: "weight")
        t["cyclePhase"] = Traits(.none, .days(1), picture: "cycle", page: "momentum")
        t["firstCharge"] = Traits(.none, .days(1), picture: "learned", page: "charge")
        t["learnedNew"] = Traits(.none, .days(1), picture: "learned", page: "momentum")
        // The coach.
        t["week-recap"] = Traits(.coach, .until(20), picture: "week", rank: 2)
        t["morning-letter"] = Traits(.coach, .until(12), picture: "morningletter", rank: 2)
        t["evening-letter"] = Traits(.coach, .aroundBedtime(before: 3, after: 1), picture: "eveningletter", rank: 2)
        t["year-letter"] = Traits(.coach, .days(14), picture: "yearletter", rank: 2)
        for k in ["coach-question", "coach-pattern", "coach-plan", "coach-suggestion", "experiment-result"] {
            t[k] = Traits(.coach, .days(2), rank: 1)
        }
        t["experimentReminder"] = Traits(.coach, .until(20), page: "momentum")
        t["hint.proposal"] = Traits(.coach, .always, page: "plan", rank: 1)
        // The app itself.
        for k in ["backup-device-only", "backup-failing"] { t[k] = Traits(.none, .days(1), page: "backupSync") }
        for k in ["help-tip", "did-you-know"] { t[k] = Traits(.none, .days(1)) }
        for k in ["hint.moved", "hint.tour"] { t[k] = Traits(.none, .always) }
        t["hint.finishSetup"] = Traits(.none, .always, page: "finishSetup")
        t["hint.whatsNew"] = Traits(.none, .days(7), page: "whatsNew")
        return t
    }()
}
