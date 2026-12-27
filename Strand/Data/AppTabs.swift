import Foundation

/// The one tab of the wearer's choice: Today, Training, Sleep and Health always stand in the bar, Nutrition's place can go
/// to another main page. The page that gave way stays a page: every way to it asks here whether it is the tab or not, so
/// a widget, a notification or the search never lands on a tab that is not shown.
///
/// Android mirrors the few lines in `FreeTab` (the bar draws before the core is loaded); `Tools/test_free_tab.py` keeps
/// the two lists alike. The Mac has a sidebar with every page and does not read this.
///
/// Analysis migration required: no. Presentation only.
enum AppTabs {
    static let storageKey = "tabs.choice"

    /// The main pages that hold their own as a tab, Nutrition first, which stays the default.
    static let offered: [AppPages.ID] = [.food, .trends, .coach, .goals, .journal, .weight]

    /// The page in the free place. An unknown word and the coach while the coach is off leave Nutrition there.
    static func chosen(_ stored: String?, coachOn: Bool) -> AppPages.ID {
        guard let stored, let page = AppPages.ID(rawValue: stored), offered.contains(page),
              page != .coach || coachOn else { return .food }
        return page
    }

    /// What can be chosen now: the coach only while it is on.
    static func choices(coachOn: Bool) -> [AppPages.ID] { offered.filter { $0 != .coach || coachOn } }

    /// Whether a way to `page` leads to its tab; else it opens the page where it lives.
    static func isTab(_ page: AppPages.ID, stored: String?, coachOn: Bool) -> Bool {
        chosen(stored, coachOn: coachOn) == page
    }
}
