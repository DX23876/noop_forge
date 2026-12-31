import Foundation

/// The words the coach chat puts beside a reply, shared by the iOS chat (`CoachView`) and the Android one through
/// the core, so the two never word the same evidence or the same unprompted message differently. English source
/// strings: each screen translates them through the app's catalogue.
extension CoachTool {
    /// What this tool read, as the reply's evidence chain names it.
    var evidenceTitle: String {
        switch self {
        case .dataCatalog: return "Data catalog"
        case .dataOverview: return "What the coach knows"
        case .biometricSummary: return "Your metrics"
        case .recentWorkouts: return "Recent workouts"
        case .strengthHistory: return "Strength history"
        case .bodyMetrics: return "Body & energy"
        case .stressIndex: return "Stress index"
        case .personalPatterns: return "Your patterns"
        case .plotMetric: return "Chart"
        case .rememberFact, .updateFact, .forgetFact: return "Memory"
        case .searchPastConversations: return "Past conversations"
        case .logCaffeine: return "Caffeine log"
        case .logJournal: return "Journal"
        case .logLabMarker: return "Lab Book"
        case .logWeight: return "Weigh-in"
        case .energyBalance: return "Energy"
        case .sleepDetail: return "Sleep detail"
        case .rangeReport: return "Range report"
        case .trainingPreferences: return "Training preferences"
        case .metricHistory: return "Long-term trend"
        case .readiness: return "Readiness"
        case .chargeDrivers: return "Charge breakdown"
        case .proposePlan: return "Plan proposal"
        case .proposeGoalSetup: return "Goal and routine draft"
        case .proposeDietChange: return "Diet plan change"
        case .proposeStrengthPlan: return "Strength plan wishes"
        case .planContext: return "Training Studio context"
        case .findExercises: return "Your exercise library"
        case .solvePlan: return "Plan strategies"
        case .auditPlan: return "Plan check"
        case .proposeTrainingPlan: return "Training plan draft"
        case .reviseTrainingPlan: return "Training plan revision"
        case .importTrainingPlan: return "Imported training plan"
        case .foodLog: return "Food log"
        case .tonightSleep: return "Tonight's sleep"
        case .showCard: return "A card from your data"
        case .findHevyExercises: return "Your exercise list"
        case .hevyRoutines: return "Your routines"
        case .proposeHevyRoutine: return "Routine draft"
        case .proposeHevyWorkout: return "Workout draft"
        case .sessionOutlook: return "Session outlook"
        case .simulateDay: return "Simulation"
        case .planAdherence: return "Plan adherence"
        case .trainingPlan: return "Training plan"
        case .myLogs: return "Your logs"
        case .sensitiveLogs: return "Sensitive journal"
        case .zoneMinutes: return "Zone minutes"
        case .trainingLoad: return "Training load"
        case .estimateSessionEffort: return "Session Effort estimate"
        }
    }
}

extension CoachTool {
    /// What this source contributed, in one line under its name.
    var evidenceDetail: String {
        switch self {
        case .dataCatalog: return "Which locally stored metrics and sources are available"
        case .dataOverview: return "Which of your data the coach can see, and what it remembers"
        case .biometricSummary: return "Recovery, HRV, resting HR and sleep"
        case .recentWorkouts: return "Your last few sessions and their strain"
        case .strengthHistory: return "Your exercises, sets, weights, reps and strength trends"
        case .bodyMetrics: return "Your measurements, and the three daily-energy estimates with their sources"
        case .stressIndex: return "Autonomic load from today's heart-rate variability"
        case .personalPatterns: return "Your own strongest n-of-1 correlations"
        case .plotMetric: return "A metric plotted over time"
        case .rememberFact, .updateFact, .forgetFact: return "Facts you've asked the coach to keep"
        case .searchPastConversations: return "Earlier things you discussed"
        case .logCaffeine: return "Caffeine you logged"
        case .logJournal: return "A journal note you logged"
        case .logLabMarker: return "A lab marker you logged"
        case .logWeight: return "A weigh-in you logged"
        case .energyBalance: return "Today's energy burn and how much was measured"
        case .sleepDetail: return "Last night's stages, timing and debt"
        case .rangeReport: return "Trends across a range of weeks or months"
        case .trainingPreferences: return "Repeated accepts, declines and skips around suggested sessions"
        case .metricHistory: return "A compact local trend across months or years"
        case .readiness: return "Today's push / maintain / rest call"
        case .chargeDrivers: return "What moved your Charge up or down"
        case .proposePlan: return "A session proposed for you to accept or change"
        case .proposeGoalSetup: return "A goal and routines prepared for your review"
        case .proposeDietChange: return "A change to your diet plan, waiting on the plan page"
        case .proposeStrengthPlan: return "Your wishes for a strength plan, waiting in the planner"
        case .planContext: return "Your athlete profile, safety limits and Training Studio plans"
        case .findExercises: return "The exercises in your Forge library"
        case .solvePlan: return "Three plan strategies from the planning engine"
        case .auditPlan: return "The app's check of a training plan"
        case .proposeTrainingPlan: return "A training plan drafted for your review in Training Studio"
        case .reviseTrainingPlan: return "Changes to a plan, saved as a draft for your review"
        case .importTrainingPlan: return "Your plan from elsewhere, saved as a draft for your review"
        case .foodLog: return "What you logged eating, its notes and goals"
        case .tonightSleep: return "Tonight's sleep need and bedtime"
        case .showCard: return "One of your own figures, shown as a card"
        case .findHevyExercises: return "The exercises in your Hevy catalogue"
        case .hevyRoutines: return "The routines saved in your Hevy account"
        case .proposeHevyRoutine: return "A routine drafted for your review — not sent to Hevy"
        case .proposeHevyWorkout: return "A completed workout or correction drafted for your review"
        case .sessionOutlook: return "What a session would cost, from your history"
        case .simulateDay: return "Tomorrow's Charge under a plan"
        case .planAdherence: return "How closely you've kept to your plan"
        case .trainingPlan: return "Your programme and the planned days ahead"
        case .myLogs: return "What you logged — caffeine, journal, lab, mood"
        case .sensitiveLogs: return "Only separately approved sensitive journal entries"
        case .zoneMinutes: return "Time spent in each heart-rate zone"
        case .trainingLoad: return "Your strength and cardio load against your usual"
        case .estimateSessionEffort: return "What a planned session is worth, from your zones"
        }
    }
}

extension ChatMessage.LocalContextCategory {
    /// What Forge itself sent along for a provider without tools: a category, never a value.
    var label: String {
        switch self {
        case .biometricSnapshot: return "Your metrics"
        case .readiness: return "Readiness"
        case .recentWorkouts: return "Recent workouts"
        case .bodyMetrics: return "Body & energy"
        case .planning: return "Your plan"
        case .trainingPreferences: return "Training preferences"
        case .stress: return "Stress index"
        case .personalPatterns: return "Your patterns"
        case .conversationMemory: return "Past conversations"
        case .semanticMemory: return "Semantic memory (on device)"
        case .keywordMemory: return "Keyword memory fallback"
        case .longTermHistory: return "Long-term trend"
        case .dataOverview: return "What the coach knows"
        }
    }
}

extension ChatMessage.Origin {
    /// The line over a message the coach started, nil for a reply.
    var gotInTouchLine: String? {
        switch self {
        case .brief:        return "Your daily brief — the coach got in touch"
        case .checkIn:      return "Check-in — the coach got in touch"
        case .nudge:        return "The coach got in touch"
        case .weeklyReview: return "Your weekly review — the coach got in touch"
        case .afterWorkout: return "After your workout — the coach got in touch"
        case .evening:      return "Your evening recap — the coach got in touch"
        case .reply:        return nil
        }
    }
}
