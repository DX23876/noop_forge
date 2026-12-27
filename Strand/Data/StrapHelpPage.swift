import Foundation
import StrandAnalytics
import StrandCore

/// The connection help as every device shows it: what is wrong, the steps from easy to laborious with the next one marked,
/// and what to do when none helped. iPhone and Mac read it here, Android through the core op `strap.help`. The judgement is
/// `StrapHelp`'s and most words are `StrapHelpText`'s; this puts them on one page.
///
/// Analysis migration required: no. Presentation only.
struct StrapHelpPage: Codable, Equatable {
    struct Step: Codable, Equatable, Identifiable {
        /// `StrapHelp.Step`
        let step: String
        let title: String
        let detail: String
        let done: Bool
        /// The app sees for itself whether this is done, so it cannot be ticked by hand.
        let seen: Bool
        /// Who ticks it, said only where the app does.
        let note: String?
        /// `StrapHelp.Action`
        let action: String?
        let button: String?
        var id: String { step }
    }

    /// `StrapHelp.Reason`; nil when there is nothing to fix.
    let reason: String?
    /// The Bluetooth state its step fixes.
    let radio: String?
    let text: String
    let detail: String?
    let steps: [Step]
    let next: String?
    /// "2 of 8 done"
    let progress: String?
    /// Set when every step is done and the strap still does not work.
    let nothingHelped: String?
    /// The way to the report, which shows itself before it is sent. Nil while nothing is wrong.
    let report: String?

    /// A tick by hand, kept for a day and only for this reason. False for a step that is not on the page.
    @discardableResult
    static func tick(_ step: String, _ done: Bool, _ input: StrapHelp.Input, now: Date, defaults: UserDefaults = .standard) -> Bool {
        guard let step = StrapHelp.Step(rawValue: step), let reason = StrapHelp.reason(input) else { return false }
        StrapHelpProgress.tick(step, done, reason: reason, now: now, defaults: defaults)
        return true
    }

    static func read(_ input: StrapHelp.Input, now: Date, defaults: UserDefaults = .standard) -> StrapHelpPage {
        guard let reason = StrapHelp.reason(input),
              let plan = StrapHelp.plan(input, ticked: StrapHelpProgress.ticked(reason, now: now, defaults: defaults)) else {
            let none = input.reading.finding == .noStrap
            return StrapHelpPage(reason: nil, radio: nil,
                                 text: none ? String(localized: "No strap in use") : String(localized: "Your strap is connected"),
                                 detail: none ? String(localized: "Connect a strap under Devices, or make it the active device again. Then this page can help.")
                                     : String(localized: "There is nothing to fix here. How your strap is doing stands under Strap Health."),
                                 steps: [], next: nil, progress: nil, nothingHelped: nil, report: nil)
        }
        // The Bluetooth reasons keep the words every other page has for them.
        let radio: StrapRadioState? = reason == .bluetoothOff ? .off : reason == .bluetoothNotAllowed ? .notAllowed
            : reason == .bluetoothUnsupported ? .unsupported : nil
        let words = radio.flatMap { StrapRadioText.words($0, host: StrapRadioText.Host(rawValue: input.host.rawValue) ?? .current) }
        let steps = plan.items.map { item in
            Step(step: item.step.rawValue,
                 title: StrapHelpText.title(item.step)?.words
                     ?? (item.step == .allowBluetooth ? String(localized: "Allow Bluetooth") : String(localized: "Turn on Bluetooth")),
                 detail: StrapHelpText.detail(item.step, host: input.host)?.words ?? words?.detail ?? "",
                 done: item.done, seen: item.seen,
                 note: item.seen ? (item.done ? String(localized: "Forge can see that this is done.") : String(localized: "Forge ticks this by itself.")) : nil,
                 action: item.action?.rawValue, button: item.action.map { button($0, words) })
        }
        let done = steps.filter(\.done).count
        return StrapHelpPage(reason: reason.rawValue, radio: radio?.rawValue,
                             text: StrapHelpText.reason(reason)?.words ?? words?.title ?? "",
                             detail: steps.isEmpty ? words?.detail : nil,
                             steps: steps, next: plan.next?.rawValue,
                             progress: steps.count > 1 ? String(localized: "\(done) of \(steps.count) done") : nil,
                             nothingHelped: plan.next == nil && !steps.isEmpty ? StrapHelpText.nothingHelped.words : nil,
                             report: steps.isEmpty ? nil : String(localized: "Report a problem"))
    }

    private static func button(_ action: StrapHelp.Action, _ words: StrapRadioText.Words?) -> String {
        switch action {
        case .bluetooth: return words?.button ?? String(localized: "Open Settings")
        case .connect: return String(localized: "Connect")
        case .devices: return String(localized: "Open Devices")
        case .batterySettings: return String(localized: "Open Settings")
        case .firmwareHelp: return String(localized: "What you can do")
        }
    }
}

extension StrapHealthDemo {
    /// The connection help of a strap the demo does not have: any state of `reading`, and the ones only the help tells
    /// apart (`--demo-strap held`, `forgotten`, `silent`, `pairing`, `empty`, `drops`, `noHistory`, `clock`, `locked`).
    static func help(kind: String, now: Date, host: StrapHelp.Host) -> StrapHelp.Input {
        let nowTs = Int(now.timeIntervalSince1970)
        let pairings: [String: StrapHelp.Pairing] = ["held": .refused, "forgotten": .lost, "silent": .unanswered, "pairing": .running]
        let causes: [String: StrapSyncWarning.Cause] = ["drops": .linkDrops, "noHistory": .unknown, "clock": .clockWrong, "locked": .locked]
        var reading = Self.reading(kind: pairings[kind] == nil ? kind : "apart", now: now)
        if let cause = causes[kind] {
            let since = nowTs - 30_000
            reading = .init(facts: facts(now), strap: .init(warning: StrapSyncWarning(kind: .noHistory, cause: cause, since: Date(timeIntervalSince1970: TimeInterval(since)), urgent: false),
                                                            lastContactTs: nowTs - 420, lastHistoryTs: since, lastArrivalTs: since, nowTs: nowTs),
                            battery: battery(now), night: nil)
        } else if kind == "empty" {
            reading = .init(facts: facts(now, away: true), strap: reading.strap,
                            battery: .resolve(strapIsActive: true, link: .notConnected, livePercent: nil, liveReadAt: nil, liveCharging: false,
                                              stored: .init(percent: 6, readAt: nowTs - 30_000), wristThisLink: nil, now: nowTs, calendar: .current),
                            night: nil)
        }
        return StrapHelp.Input(reading: reading, pairing: pairings[kind], pairingSince: nowTs, pairs: true, host: host)
    }
}
