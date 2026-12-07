import Foundation

/// Asks the app to show "How was yesterday?" (effort and soreness) as a sheet from wherever the wearer is: a tap on
/// the session rating notification or on the row in the inbox. `YesterdayCheckSheetHost` presents it.
@MainActor
final class YesterdayCheckCenter: ObservableObject {
    static let shared = YesterdayCheckCenter()
    /// Counts up on every request, so asking twice in a row opens the sheet twice.
    @Published private(set) var requests = 0
    init() {}
    func open() { requests += 1 }
}
