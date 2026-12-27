import Foundation
import StrandCore

/// A `CatalogPhrase` in the app's language, read from the same catalogue and filled the same way as `l10n.format`. A
/// key the catalogue does not have yet is the English text.
enum CorePhrase {
    static func text(_ phrase: CatalogPhrase) -> String {
        let values: [AndroidLocalizedString.Argument] = phrase.args.map {
            switch $0 {
            case .int(let v): return .int(Int64(v))
            case .double(let v): return .double(v)
            case .text(let v): return .text(v)
            }
        }
        guard !values.isEmpty else { return CoreLocalization.translation(phrase.key, values) ?? phrase.key }
        return CoreLocalization.format(CoreLocalization.translation(phrase.key, values) ?? phrase.key, values)
    }

    /// A phrase as the answer carries it: the stable id and the finished text.
    struct Wire: Encodable {
        var id: String
        var text: String
        /// `id` for a choice the wearer picks: what is sent back is the choice, not the phrase.
        init(id: String? = nil, _ phrase: CatalogPhrase) {
            self.id = id ?? phrase.id
            text = CorePhrase.text(phrase)
        }
    }
}

/// The clock and the zone an operation runs with: what the host passes, else the phone's.
struct CoreClock {
    let now: Int
    let timeZone: TimeZone
    let firstWeekday: Int

    init(_ args: [String: Any]) {
        now = (args["now"] as? NSNumber)?.intValue ?? Int(Date().timeIntervalSince1970)
        timeZone = (args["timeZone"] as? String).flatMap(TimeZone.init(identifier:)) ?? .current
        let day = (args["firstWeekday"] as? NSNumber)?.intValue ?? 2
        firstWeekday = (1...7).contains(day) ? day : 2
    }

    /// Gregorian, in the zone and with the first day of the week the phone passed in.
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        c.firstWeekday = firstWeekday
        return c
    }

    func offset(at ts: Int) -> Int { timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(ts))) }
}
