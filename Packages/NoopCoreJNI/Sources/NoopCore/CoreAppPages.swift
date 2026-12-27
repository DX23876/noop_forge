import Foundation

/// The app's pages for Android (`pages.all`): the search's rows and every tab's "All in" list, from the table the iPhone
/// reads (`AppPages`), in the loaded language. Kotlin adds the symbol and opens the page. Needs no store.
/// Analysis migration required: no.
enum CoreAppPages {
    private struct Wire: Encodable {
        struct Page: Encodable {
            let id, title, place: String
            let keywords: [String]
            /// The `HelpTarget` the search opens for something that is no page of its own.
            let opens: String?
        }
        struct Row: Encodable { let id, title, subtitle, topic: String; let hue: String? }
        struct Group: Encodable { let title: String?; let rows: [Row] }
        let search: [Page]
        let lists: [String: [Group]]
        /// The pages and parts that have their content (`PageReady`). Android draws the others nowhere.
        let ready: [String]
    }

    private struct Permissions: Encodable {
        struct Row: Encodable { let id, title, purpose: String }
        let heading, note: String
        let states: [String: String]
        let rows: [Row]
    }

    /// The Data page's permissions with what each is for (`AppPermissions`); Kotlin looks their state up.
    static func permissions() -> String? {
        CoreRead.json(Permissions(
            heading: AppPermissions.heading, note: AppPermissions.note,
            states: Dictionary(uniqueKeysWithValues: AppPermissions.State.allCases.map { ($0.rawValue, $0.title) }),
            rows: AppPermissions.kinds(apple: false).map {
                .init(id: $0.rawValue, title: AppPermissions.title($0, apple: false), purpose: AppPermissions.purpose($0, apple: false))
            }))
    }

    static func all(_ args: [String: Any]) -> String? {
        func on(_ key: String, _ fallback: Bool) -> Bool { args[key] as? Bool ?? fallback }
        let switches = AppPages.Switches(cycle: on("cycle", false), ageless: on("ageless", true),
                                         dailyRhythm: on("dailyRhythm", false), beatToBeat: on("beatToBeat", true),
                                         coach: on("coach", true), nutritionTab: on("nutritionTab", true), apple: false,
                                         cycleOffered: on("cycleOffered", false), sober: on("sober", false),
                                         medication: on("medication", false), forgecore: on("forgecore", false))
        let search = AppPages.searchable(switches).map {
            Wire.Page(id: $0.rawValue, title: AppPages.title($0), place: AppPages.place($0, nutritionTab: switches.nutritionTab), keywords: AppPages.keywords($0),
                      opens: $0.opens?.rawValue)
        }
        let lists = AppPages.Tab.allCases.map { tab in
            (tab.rawValue, AppPages.list(tab, switches).map { group in
                Wire.Group(title: group.title, rows: group.rows.map {
                    Wire.Row(id: $0.id.rawValue, title: AppPages.title($0.id),
                             subtitle: $0.lab ? String(localized: "Experiment · \($0.subtitle)") : $0.subtitle,
                             topic: $0.topic.rawValue, hue: $0.hue?.rawValue)
                })
            })
        }
        return CoreRead.json(Wire(search: search, lists: Dictionary(uniqueKeysWithValues: lists), ready: PageReady.names))
    }
}
