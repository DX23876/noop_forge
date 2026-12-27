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

    struct LinkWords: Equatable, Encodable {
        let link: StrapLinkState
        let title: String
        /// What it means or what to do.
        let detail: String
    }

    /// The words for the link alone (`StrapLinkState`): the strap pill in Settings, Data Sources, the Mac's sidebar and
    /// Android. `known` is a strap this phone was paired with before.
    static func link(_ link: StrapLinkState, known: Bool = true) -> LinkWords {
        switch link {
        case .notConnected:
            return LinkWords(link: link, title: words(.notConnected).title,
                             detail: known ? String(localized: "Put your strap nearby and tap Re-scan to reconnect.")
                                 : String(localized: "Put your WHOOP nearby and tap Re-scan to pair."))
        case .searching:
            return LinkWords(link: link, title: words(.searching).title,
                             detail: String(localized: "Make sure it is charged and near your phone and that the official WHOOP app is not connected to it."))
        case .connecting:
            return LinkWords(link: link, title: words(.connecting).title,
                             detail: String(localized: "This can take a few seconds."))
        case .partlyPaired:
            return LinkWords(link: link, title: String(localized: "Connected, not fully paired"),
                             detail: String(localized: "Your pulse arrives. Motion, skin temperature, blood oxygen and breathing rate only come once the strap is fully paired, so sleep is judged from your pulse alone. Buzzing, alarms and sync need it too."))
        case .connected:
            return LinkWords(link: link, title: String(localized: "Connected"),
                             detail: String(localized: "Your strap is paired and sending data. Open Live for a real-time heart rate."))
        }
    }
}
