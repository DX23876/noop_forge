import Foundation

/// Puts back the pieces of a stored layout that an older build could not see.
///
/// Today's widgets are stored twice: the whole list, and a copy holding only the kinds every older build decodes. An
/// older build edits the copy alone (it removes, moves or adds a widget), so on the next start the copy is the truth
/// for every widget it holds, and the whole list only says where the hidden ones stood. `restore` keeps `base` as it
/// is and puts each hidden element of `full` back after the element it followed there.
///
/// Analysis migration required: no. Layout storage only.
public enum LayoutMerge {
    /// `base` with every element of `full` that `hidden` selects put back after the element it followed in `full`
    /// (a hidden element that led the list leads again). A hidden element whose predecessor is gone follows the
    /// nearest earlier one still there. Elements of `base` are never moved, removed or repeated.
    public static func restore<T, ID: Hashable>(base: [T], full: [T], id: (T) -> ID, hidden: (T) -> Bool) -> [T] {
        var out = base
        var present = Set(base.map(id))
        var anchor: ID?
        for element in full {
            let key = id(element)
            if hidden(element) {
                guard !present.contains(key) else { anchor = key; continue }
                let at = anchor.flatMap { a in out.firstIndex { id($0) == a } }.map { $0 + 1 } ?? 0
                out.insert(element, at: at)
                present.insert(key)
                anchor = key
            } else if present.contains(key) {
                anchor = key
            }
        }
        return out
    }
}
