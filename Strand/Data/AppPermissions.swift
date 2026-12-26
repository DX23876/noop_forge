import Foundation

/// Every permission Forge can use, what each is for and how its state reads, once for both phones (usability round,
/// 2026-12-26). The Data page lists them; the iPhone reads the words here, Android through `pages.permissions`. Each phone
/// looks its state up when the page opens and never asks for anything from there.
///
/// Analysis migration required: no. Presentation only.
enum AppPermissions {
    enum Kind: String, CaseIterable {
        case bluetooth, notifications, location, health, microphone, speech, camera, calendar, motion
        case alarms, wristAlerts, calls, quiet
    }

    enum State: String, CaseIterable {
        case allowed, partly, notAllowed, notAsked, unavailable

        var title: String {
            switch self {
            case .allowed: return String(localized: "Allowed")
            case .partly: return String(localized: "Partly allowed")
            case .notAllowed: return String(localized: "Not allowed")
            case .notAsked: return String(localized: "Not asked yet")
            case .unavailable: return String(localized: "Not available here")
            }
        }
    }

    static func kinds(apple: Bool) -> [Kind] {
        Kind.allCases.filter {
            switch $0 {
            case .speech, .motion, .alarms: return apple
            case .wristAlerts, .calls, .quiet: return !apple
            default: return true
            }
        }
    }

    static var heading: String { String(localized: "Permissions") }
    static var note: String { String(localized: "What Forge may use on this phone. A row opens the place where you change it.") }

    static func title(_ kind: Kind, apple: Bool) -> String {
        switch kind {
        case .bluetooth: return "Bluetooth"
        case .notifications: return String(localized: "Notifications")
        case .location: return String(localized: "Location")
        case .health: return apple ? "Apple Health" : "Health Connect"
        case .microphone: return String(localized: "Microphone")
        case .speech: return String(localized: "Speech recognition")
        case .camera: return String(localized: "Camera")
        case .calendar: return String(localized: "Calendar")
        case .motion: return String(localized: "Motion")
        case .alarms: return String(localized: "Alarms")
        case .wristAlerts: return String(localized: "Notifications of other apps")
        case .calls: return String(localized: "Phone calls")
        case .quiet: return String(localized: "Do Not Disturb")
        }
    }

    static func purpose(_ kind: Kind, apple: Bool) -> String {
        switch kind {
        case .bluetooth: return String(localized: "Connects your strap, ring or chest strap.")
        case .notifications: return String(localized: "Reminders, the morning note and warnings about the battery.")
        case .location: return String(localized: "Draws the route of an outdoor workout. Only while one runs.")
        case .health: return String(localized: "Brings in what other apps measured and shares your values, if you want.")
        case .microphone: return String(localized: "Lets you ask the coach by voice.")
        case .speech: return String(localized: "Turns what you say to the coach into text on this phone.")
        case .camera: return String(localized: "Scans the code on food packs and takes your progress photos.")
        case .calendar: return String(localized: "Reads only when you are busy, so training fits into your free time.")
        case .motion: return String(localized: "Counts steps and height during a workout.")
        case .alarms: return String(localized: "Rings your wake alarm on this phone too.")
        case .wristAlerts: return String(localized: "Buzzes your strap for the apps you choose.")
        case .calls: return String(localized: "Buzzes your strap when somebody calls.")
        case .quiet: return String(localized: "Keeps the phone quiet during your sleep hours, if you want.")
        }
    }
}
