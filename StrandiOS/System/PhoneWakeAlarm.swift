import Foundation
import StrandAnalytics
import SwiftUI
#if canImport(AlarmKit)
import AlarmKit
#endif

/// The alarm this iPhone rings beside the strap's buzz. From iOS 26 an app may set a real one (AlarmKit): it sounds
/// through silent mode and a Focus and rings whether or not Forge is running.
///
/// Which alarms it holds is decided in the core (`WakeSchedule`, `PhoneRing`), from the schedule the strap is armed
/// with. This class only carries that out: it asks for permission when the wearer switches the phone on and at no other
/// time, cancels and sets, and reads the system's own list afterwards, so "set" means the phone holds the alarm.
///
/// Only an alert, no countdown and no snooze: a countdown would need its own Live Activity in the widget extension, and
/// Apple warns that the system may drop alarms without it.
@MainActor
final class PhoneWakeAlarm: ObservableObject {
    static let shared = PhoneWakeAlarm()

    enum Status: String, Sendable {
        /// Nothing asked of the phone.
        case off
        /// The phone holds the alarms of the schedule.
        case set
        /// The wearer did not allow alarms, took it back in Settings, or was not asked on this phone yet (a restored
        /// backup brings the switch along but not the permission).
        case notAllowed
        /// Allowed, and the phone still did not take the alarm.
        case refused
        /// No alarm is wanted any more, and the phone still holds one or does not say.
        case mayStillRing
    }

    @Published private(set) var status: Status {
        didSet { UserDefaults.standard.set(status == .set, forKey: NextStrapAlarm.phoneRingsKey) }
    }

    private var waiting: (rings: [WeeklyRing], done: (Bool) -> Void)?
    private var working = false

    private init() {
        // What the last run left; the first `hold` of this run reads the system again.
        status = UserDefaults.standard.bool(forKey: NextStrapAlarm.phoneRingsKey) ? .set : .off
    }

    /// Whether this iPhone's system can ring for an app at all.
    nonisolated static var isSupported: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26, *) { return true }
        #endif
        return false
    }

    /// Whether this build carries the reason the system shows when it asks. Without it the system refuses every alarm,
    /// so the setting is not offered.
    nonisolated static var isBuiltIn: Bool {
        (Bundle.main.object(forInfoDictionaryKey: "NSAlarmKitUsageDescription") as? String)?.isEmpty == false
    }

    /// Asks the wearer and says whether alarms are allowed. After the first answer the system returns it without
    /// asking again.
    func askPermission() async -> Bool {
        var allowed = false
        #if canImport(AlarmKit)
        if #available(iOS 26, *), Self.isBuiltIn { allowed = await Self.requestPermission() }
        #endif
        if !allowed { status = .notAllowed }
        return allowed
    }

    /// Whether the system lets Forge ring at this moment.
    nonisolated static func isAllowedNow() async -> Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26, *), isBuiltIn { return AlarmManager.shared.authorizationState == .authorized }
        #endif
        return false
    }

    /// Calls `changed` whenever the wearer allows alarms in Settings or takes that back, so the backup notification
    /// takes over and no page goes on naming an alarm that will not ring. Never asks for anything.
    func followPermission(_ changed: @escaping () -> Void) {
        #if canImport(AlarmKit)
        guard #available(iOS 26, *), Self.isBuiltIn else { return }
        Task {
            var last = AlarmManager.shared.authorizationState
            for await state in AlarmManager.shared.authorizationUpdates where state != last {
                last = state
                changed()
            }
        }
        #endif
    }

    /// Makes the phone hold exactly these alarms, then says whether it does. A newer call replaces one that still
    /// waits, so turning the time wheel sets the last time and not every one in between.
    func hold(_ rings: [WeeklyRing], done: @escaping (Bool) -> Void) {
        guard Self.isSupported, Self.isBuiltIn else {
            if status != .off { status = .off }
            done(false)
            return
        }
        waiting = (rings, done)
        guard !working else { return }
        working = true
        Task {
            while let next = waiting {
                waiting = nil
                let result = await Self.carryOut(next.rings, before: status)
                // An older answer is not shown when a newer call is already waiting.
                guard waiting == nil else { continue }
                if status != result { status = result }
                next.done(result == .set)
            }
            working = false
        }
    }

    /// Off the main thread: every call here waits for the system's alarm service.
    nonisolated private static func carryOut(_ rings: [WeeklyRing], before: Status) async -> Status {
        #if canImport(AlarmKit)
        if #available(iOS 26, *) { return await setAlarms(rings, before: before) }
        #endif
        return .off
    }
}

#if canImport(AlarmKit)
@available(iOS 26, *)
extension PhoneWakeAlarm {
    /// AlarmKit wants a type for extra details; the wake alarm has none.
    nonisolated struct NoDetails: AlarmMetadata {}

    nonisolated fileprivate static func requestPermission() async -> Bool {
        (try? await AlarmManager.shared.requestAuthorization()) == .authorized
    }

    /// `before` keeps the reason on the page while the answer in Settings is still no, and says whether an alarm was
    /// there that a failed removal can leave behind.
    nonisolated fileprivate static func setAlarms(_ rings: [WeeklyRing], before: Status) async -> Status {
        let manager = AlarmManager.shared
        let wasSet = before == .set || before == .mayStillRing
        guard let held = try? heldAlarms(manager) else {
            guard rings.isEmpty else { return .refused }
            return PhoneRing.mayStillRing(held: nil, wasSet: wasSet) ? .mayStillRing : .off
        }
        let changes = PhoneRing.changes(wanted: rings, held: held)
        // The old alarms go first: a phone that then refuses the new time must not ring at the old one.
        for id in changes.cancel { try? manager.cancel(id: id) }
        guard !rings.isEmpty else {
            // Without the permission nothing of ours rings, whatever the list still says.
            if manager.authorizationState == .denied { return before == .notAllowed ? .notAllowed : .off }
            let left = changes.cancel.isEmpty ? held : try? heldAlarms(manager)
            return PhoneRing.mayStillRing(held: left, wasSet: wasSet || !changes.cancel.isEmpty) ? .mayStillRing : .off
        }
        // Never let `schedule` ask by itself; the wearer is asked at the switch.
        guard manager.authorizationState == .authorized else { return .notAllowed }
        do {
            for ring in changes.schedule { _ = try await manager.schedule(id: UUID(), configuration: configuration(ring)) }
            return PhoneRing.changes(wanted: rings, held: try heldAlarms(manager)).isEmpty ? .set : .refused
        } catch {
            return .refused
        }
    }

    nonisolated private static func heldAlarms(_ manager: AlarmManager) throws -> [PhoneRing.Held] {
        try manager.alarms.map { PhoneRing.Held(id: $0.id, ring: weeklyRing($0.schedule)) }
    }

    nonisolated private static func configuration(_ ring: WeeklyRing) -> AlarmManager.AlarmConfiguration<NoDetails> {
        // Resolved here, so the ringing screen speaks the language chosen in the app.
        let title = LocalizedStringResource(stringLiteral: String(localized: "Time to get up"))
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            let stop = AlarmButton(text: LocalizedStringResource(stringLiteral: String(localized: "Stop")),
                                   textColor: .white, systemImageName: "stop.fill")
            alert = AlarmPresentation.Alert(title: title, stopButton: stop)
        }
        let schedule = Alarm.Schedule.Relative(time: .init(hour: ring.minute / 60, minute: ring.minute % 60),
                                               repeats: .weekly(ring.weekdays.sorted().map { days[$0 - 1] }))
        return .alarm(schedule: .relative(schedule),
                      attributes: AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: NoDetails(),
                                                  tintColor: .indigo))
    }

    /// Calendar order, 1 = Sunday.
    nonisolated private static let days: [Locale.Weekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]

    nonisolated private static func weeklyRing(_ schedule: Alarm.Schedule?) -> WeeklyRing? {
        guard case .relative(let relative)? = schedule, case .weekly(let weekdays) = relative.repeats else { return nil }
        return WeeklyRing(minute: relative.time.hour * 60 + relative.time.minute,
                          weekdays: Set(weekdays.compactMap { day in days.firstIndex(of: day).map { $0 + 1 } }))
    }
}
#endif
