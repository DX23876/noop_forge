import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The words of the lively moments (memory coach plan 2026-12-12, package 7), one text for both phones: the
/// Momentum rows of the morning talk and of an honoured workout. Android reaches them through the core's Momentum
/// feed, which builds the same rows. Each headline comes in two wordings; `LivelyMoments.RepeatGuard` picks the first
/// one not said in the last three weeks and keeps silent when both were.
enum LivelyMomentsText {
    /// The rows for now, read from the store, with the repeat log updated.
    /// `dismissedDetectedSpans` are the detected workouts the wearer deleted; `patternsShown` and `distance` are the
    /// owner's patterns switch and the exercise distance unit where the host keeps them itself (Android), else read
    /// from the defaults.
    static func messages(reader: StoreReader, now: Date = Date(), defaults: UserDefaults = .standard,
                         dismissedDetectedSpans: [String] = [], patternsShown: Bool? = nil,
                         distance: UnitSystem? = nil) async -> [MomentumMessage] {
        let facts = await LivelyMoments.read(reader: reader, now: now, dismissedDetectedSpans: dismissedDetectedSpans)
        let today = StoreReader.localDayKey(now)
        let unit = distance ?? UnitPrefs.resolveDistance(system: UnitPrefs.currentSystem(),
                                                         override: defaults.string(forKey: UnitPrefs.distanceSystemKey) ?? "")
        var log = LivelyMoments.RepeatGuard.load(defaults)
        var out: [MomentumMessage] = []
        if let morning = facts.morning,
           let headline = LivelyMoments.RepeatGuard.choose(morningHeadlines(morning), kind: MomentumKind.morningTalk.rawValue,
                                                           moment: "night:" + morning.day, log: log, today: today) {
            log = LivelyMoments.RepeatGuard.logging(headline, kind: MomentumKind.morningTalk.rawValue,
                                                    moment: "night:" + morning.day, into: log, today: today)
            out.append(message(morning, headline: headline))
        }
        if let workout = facts.workout,
           let headline = LivelyMoments.RepeatGuard.choose(workoutHeadlines(workout, distance: unit),
                                                           kind: MomentumKind.workoutMoment.rawValue,
                                                           moment: "session:\(workout.start)", log: log, today: today) {
            log = LivelyMoments.RepeatGuard.logging(headline, kind: MomentumKind.workoutMoment.rawValue,
                                                    moment: "session:\(workout.start)", into: log, today: today)
            out.append(message(workout, headline: headline))
        }
        LivelyMoments.RepeatGuard.save(log, defaults)
        // Running experiments (package 8), under the owner's patterns switch like the rest of them.
        if patternsShown ?? defaults.bool(forKey: PatternSuggestionsText.showKey) {
            out += await experimentReminders(store: reader.store, today: today)
        }
        return out
    }

    // MARK: - A running experiment

    /// One row per experiment that runs today: the day of the two weeks and what to keep to. No answer buttons: the
    /// journal and the strap count whether the day kept to it.
    static func experimentReminders(store: WhoopStore, today: String) async -> [MomentumMessage] {
        let running = ((try? await store.patternExperiments()) ?? []).filter {
            $0.state == PatternSuggestions.State.running.rawValue && ($0.startDay ?? today) <= today
                && today <= ($0.endDay ?? today)
        }
        guard !running.isEmpty else { return [] }
        let settings = Dictionary(((try? await store.journalBehaviourSettings()) ?? []).map { ($0.id, $0) },
                                  uniquingKeysWith: { _, b in b })
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let name: (String) -> String = { JournalAnswers.displayName($0, languageTag: language, settings: settings) }
        let total = PatternExperiment.durationDays
        return running.map { e in
            let day = PatternSuggestions.day(of: e, on: today) ?? 1
            let headline = String(localized: "Experiment, day \(day) of \(total)")
            return MomentumMessage(kind: .experimentReminder, tone: .neutral, headline: headline,
                                   detail: PatternSuggestionsText.proposal(e, name: name),
                                   progress: MomentumProgress(fraction: Double(day) / Double(total), label: headline))
        }
    }

    // MARK: - The morning talk

    static func morningHeadlines(_ m: LivelyMoments.Morning) -> [String] {
        let slept = MomentumBuilder.durationText(m.asleepMinutes)
        guard let delta = m.usualDelta else {
            return [String(localized: "You slept \(slept) last night."),
                    String(localized: "Last night brought \(slept) of sleep.")]
        }
        let difference = MomentumBuilder.durationText(abs(delta))
        return delta > 0
            ? [String(localized: "You slept \(slept), \(difference) longer than usual."),
               String(localized: "Last night: \(slept) of sleep, \(difference) above your usual.")]
            : [String(localized: "You slept \(slept), \(difference) less than usual."),
               String(localized: "Last night: \(slept) of sleep, \(difference) under your usual.")]
    }

    static func morningDetail(_ m: LivelyMoments.Morning) -> String {
        if m.answer != nil {
            return String(localized: "Noted in your journal. Over the weeks you see whether how you feel matches the measured night.")
        }
        switch m.yesterdayAnswer {
        case 1: return String(localized: "Yesterday you said you slept poorly. How was this night?")
        case 3: return String(localized: "Yesterday you woke up rested. And this night?")
        default: return String(localized: "How did you sleep?")
        }
    }

    static func message(_ m: LivelyMoments.Morning, headline: String) -> MomentumMessage {
        MomentumMessage(kind: .morningTalk, tone: .neutral, headline: headline, detail: morningDetail(m),
                        answers: [MomentumAnswer(value: 1, title: String(localized: "Poorly")),
                                  MomentumAnswer(value: 2, title: String(localized: "Okay")),
                                  MomentumAnswer(value: 3, title: String(localized: "Rested"))],
                        answerKey: m.day, answered: m.answer)
    }

    // MARK: - Honouring a workout

    static func workoutHeadlines(_ w: LivelyMoments.Workout, distance unit: UnitSystem = .metric) -> [String] {
        let sport = WorkoutSource.localizedDisplaySport(w.sport)
        let length = MomentumBuilder.durationText(w.minutes)
        switch w.highlight {
        case .farthest(_, let km):
            // In the wearer's exercise distance unit, as every other distance.
            let distance = UnitFormatter.distanceFromKilometers(km, system: unit)
            return [String(localized: "\(sport): your farthest in three months, \(distance)."),
                    String(localized: "\(sport), \(distance): farther than any in the last three months.")]
        case .longest:
            return [String(localized: "\(sport): your longest session in three months, \(length)."),
                    String(localized: "\(sport) for \(length): none of the last three months lasted this long.")]
        case .hardest:
            return [String(localized: "Your hardest session this month: \(sport), \(length)."),
                    String(localized: "No session of the last 30 days asked more of you: \(sport), \(length).")]
        case .calmer(let bpm, _):
            return [String(localized: "\(sport): your heart worked less than in similar sessions."),
                    String(localized: "\(sport), \(length): your pulse stayed \(bpm) beats a minute lower than in sessions like it.")]
        case .daysInRow(let days):
            return [String(localized: "Training days in a row: \(days). Today: \(sport)."),
                    String(localized: "\(sport) today keeps the run going: training days in a row, \(days).")]
        }
    }

    static func workoutDetail(_ w: LivelyMoments.Workout) -> String {
        if w.feel != nil { return String(localized: "Noted. It stays with this session.") }
        if case .calmer(let bpm, _) = w.highlight {
            return String(localized: "On average \(bpm) beats a minute lower than in your similar sessions. How did it feel?")
        }
        return String(localized: "How did it feel?")
    }

    static func message(_ w: LivelyMoments.Workout, headline: String) -> MomentumMessage {
        MomentumMessage(kind: .workoutMoment, tone: .positive, headline: headline, detail: workoutDetail(w),
                        answers: [MomentumAnswer(value: 1, title: String(localized: "Easy")),
                                  MomentumAnswer(value: 2, title: String(localized: "Just right")),
                                  MomentumAnswer(value: 3, title: String(localized: "Hard"))],
                        answerKey: String(w.start), answered: w.feel)
    }

    // MARK: - Answering

    /// The row once answered: the answer marked and the line that says what happens with it.
    static func answering(_ m: MomentumMessage, value: Int) -> MomentumMessage {
        let detail: String
        switch m.kind {
        case .morningTalk:
            detail = String(localized: "Noted in your journal. Over the weeks you see whether how you feel matches the measured night.")
        case .workoutMoment:
            detail = String(localized: "Noted. It stays with this session.")
        default:
            detail = m.detail
        }
        return MomentumMessage(kind: m.kind, tone: m.tone, headline: m.headline, detail: detail, actionLine: m.actionLine,
                               progress: m.progress, deltaText: m.deltaText, action: m.action, answers: m.answers,
                               answerKey: m.answerKey, answered: value)
    }

    /// Stores a tapped answer: the morning talk's under its day, a workout's under its start.
    static func answer(store: WhoopStore, kind: MomentumKind, key: String, value: Int) async {
        switch kind {
        case .morningTalk:
            try? await LivelyMoments.answerMorning(store: store, day: key, answer: value)
        case .workoutMoment:
            guard let start = Int(key) else { return }
            try? await LivelyMoments.answerWorkout(store: store, start: start, feel: value)
        default:
            return
        }
    }
}
