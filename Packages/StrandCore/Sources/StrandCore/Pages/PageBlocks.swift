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
