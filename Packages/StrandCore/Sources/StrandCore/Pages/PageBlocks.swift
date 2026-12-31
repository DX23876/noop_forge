// The blocks of a page, in their order, named once for both phones.
//
// Both apps draw a page by walking its enum and switching over every case without a default. A block added here for the
// iPhone therefore stops Android from compiling until it draws it too (`Tools/gen_page_blocks.py` writes the Kotlin twin).
// A case says that the page HAS the block and where it stands; whether there is something to show today is the block's
// own business.

/// The diet plan under Nutrition (iPhone `DietPlanView`, Android `ForgeDietPlanPage`).
public enum DietPlanPageBlock: String, CaseIterable, Sendable {
    case header, progress, week, change, advice, coach, forecast, burn, numbers, foods, notes, actions
}

/// Daily rhythm under Health (iPhone `RhythmAgeDetailView`, Android `ForgeRhythmAgePage`).
public enum RhythmAgePageBlock: String, CaseIterable, Sendable {
    case age, day, facts, lever, trend, about
}

/// Record day under Training (iPhone `ForgeRecordDayPage`, Android `ForgeRecordDayPage`): today's card or why there is none, how it comes about, every attempt.
public enum RecordDayPageBlock: String, CaseIterable, Sendable {
    case today, how, attempts
}

/// Skill ladders under Training (iPhone and Android `ForgeSkillLaddersPage`): what they are, the open one, the others, how fast.
public enum SkillLaddersPageBlock: String, CaseIterable, Sendable {
    case intro, current, others, pace
}

/// Quick counter under Training (iPhone and Android `ForgeRepCounterPage`): the first movement large, undo, the others, the note.
public enum RepCounterPageBlock: String, CaseIterable, Sendable {
    case first, undo, others, note
}

/// Ready programmes under Training (iPhone and Android `ForgeProgrammesPage`).
public enum ProgrammesPageBlock: String, CaseIterable, Sendable {
    case choices, suggestion, check, kinds, strength, nothing
}

/// Movement check under Training (iPhone and Android `ForgeMovementCheckPage`): the start, what fits, the last check.
public enum MovementCheckPageBlock: String, CaseIterable, Sendable {
    case start, suggestion, last
}

/// Core Battery under Today once there is a reading (iPhone and Android `ForgeDayBatteryPage`).
public enum DayBatteryPageBlock: String, CaseIterable, Sendable {
    case now, uses, notes
}

/// Correcting a night's stages (iPhone and Android `ForgeSleepStageEditor`): the night, the stretch, every stretch, what stays.
public enum SleepStageEditorPageBlock: String, CaseIterable, Sendable {
    case night, choice, list, note
}

// The three tabs the wearer arranges (`ArrangeablePage`): the cases stand in the default order and their names are what
// both phones store, so a case is never renamed. The pages switch over the stored name read back as a case.

/// Sleep under its head: the stages chart, the week strip, the night card with naps, the night in detail, tonight, the weeks.
public enum SleepPageBlock: String, CaseIterable, Sendable {
    case stages, week, night, details, tonight, history
}

/// Training under its start button: today's advice, the plans, routines and exercises, the muscle map, the body, the week.
public enum TrainingPageBlock: String, CaseIterable, Sendable {
    case advice, plans, library, muscles, body, week
}

/// Health: the vitals with their tiles, the cycle, the long term, the areas.
public enum HealthPageBlock: String, CaseIterable, Sendable {
    case vitals, cycle, longTerm, areas
}
