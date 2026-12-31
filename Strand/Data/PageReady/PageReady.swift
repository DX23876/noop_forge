import Foundation

/// What of round B can already be opened. Every feature has a page or a place before it has content, so that the packages
/// can be built side by side; until its content is there, no list shows it, no search finds it and Extras does not offer it.
///
/// Each package keeps its own words in its own file beside this one (`PageReadyWays.swift`) and turns them to `true` in the
/// commit that fills the page. Nothing else has to change: the lists, the search and Extras of both phones read these.
/// The photo tools open a page by its route whether it is ready or not.
///
/// Analysis migration required: no.
enum PageReady {
    /// The names of what is ready, for Android (`pages.all`). `Tools/test_all_in_lists.py` holds it against the files beside this one.
    static var names: [String] { all.filter(\.1).map(\.0) }

    private static let all: [(String, Bool)] = [
        ("bodyScan", bodyScan), ("forgecore", forgecore), ("figure", figure), ("strapHelp", strapHelp), ("labReport", labReport),
        ("followRoute", followRoute), ("stepBeat", stepBeat), ("trackMode", trackMode), ("mealPlan", mealPlan), ("shoppingList", shoppingList),
        ("programmes", programmes), ("daySession", daySession), ("runWalk", runWalk), ("moveSession", moveSession), ("planPause", planPause), ("sober", sober),
        ("medication", medication), ("ageSliders", ageSliders), ("speed", speed), ("heat", heat), ("reserve", reserve),
        ("strengthTest", strengthTest), ("ways", ways), ("planRoute", planRoute), ("privatePlaces", privatePlaces), ("newRoutes", newRoutes),
        ("restoreWorkout", restoreWorkout), ("sharePicture", sharePicture), ("yearInSport", yearInSport), ("medals", medals),
        ("weekSuggestion", weekSuggestion),
        ("recordDay", recordDay), ("skillLadders", skillLadders), ("repCounter", repCounter)
    ]
}
