import Foundation
import StrandCore

/// The plain words for `StrapReadingState`: how it is, and what helps when it is not good. One text for the iPhone, the Mac and
/// Android (core op `strap.signal`). No word for the radio, the bond or the packets; those stand under Details.
///
/// Analysis migration required: no. Presentation only.
enum StrapReadingText {
    struct Words: Equatable, Encodable {
        let signal: StrapReadingState
        let title: String
        /// The step that helps; nil when nothing is needed.
        let detail: String?
    }

    static func words(_ signal: StrapReadingState) -> Words {
        switch signal {
        case .notConnected:
            return Words(signal: signal, title: String(localized: "Not connected"),
                         detail: String(localized: "Keep the strap near your phone, then connect."))
        case .searching:
            return Words(signal: signal, title: String(localized: "Searching…"),
                         detail: String(localized: "Keep your strap near your phone with the app open."))
        case .connecting:
            return Words(signal: signal, title: String(localized: "Connecting…"),
                         detail: String(localized: "This can take a few seconds."))
        case .offWrist:
            return Words(signal: signal, title: String(localized: "Connected, not worn"),
                         detail: String(localized: "Put it on to see your pulse."))
        case .waiting:
            return Words(signal: signal, title: String(localized: "Connected, waiting for your pulse"),
                         detail: String(localized: "Wear it snug, a finger's width above the wrist bone, and hold still for a moment."))
        case .pulseOnly:
            return Words(signal: signal, title: String(localized: "Pulse is good, pairing is not finished"),
                         detail: String(localized: "Buzzing, alarms and sync work once the strap is fully paired."))
        case .good:
            return Words(signal: signal, title: String(localized: "Connected, good reading"), detail: nil)
        }
    }
}
