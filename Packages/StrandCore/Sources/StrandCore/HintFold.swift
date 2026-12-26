/// Which of the hints above Today's rings stand in full and which wait behind "2 more hints" (usability round,
/// 2026-12-26). A warning, about an illness or a strap that sends too little, never waits. Of the others the first one
/// stands, the rest is one tap away. Kotlin twin: `ForgeHintFold`.
///
/// Analysis migration required: no. Presentation only.
public enum HintFold {
    /// `present`: the places of the hints that have something to say. The first `warnings` places are warnings.
    public static func shown(present: Set<Int>, warnings: Int) -> Set<Int> {
        var shown = present.filter { $0 < warnings }
        if let first = present.filter({ $0 >= warnings }).min() { shown.insert(first) }
        return shown
    }
}
