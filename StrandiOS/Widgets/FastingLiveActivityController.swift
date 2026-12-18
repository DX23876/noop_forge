#if os(iOS)
import ActivityKit
import Foundation
import StrandCore
import WhoopStore

/// Starts, updates and ends the fasting Live Activity (`FastingActivityAttributes`), following the fast the core
/// stores (`FastingTimer`). The wearer starts and stops a fast in the app, in the foreground, which is where iOS lets
/// an app start a Live Activity; a fast that is already running keeps its activity across launches (re-adopted).
///
/// No pushes while the fast runs: the elapsed time and the countdown tick on their own from dates. A push goes out
/// only when the fast changes (its length) or its length was reached while the app was looked at.
@MainActor
final class FastingLiveActivityController {
    static let shared = FastingLiveActivityController()

    private var activity: Activity<FastingActivityAttributes>?
    private let authInfo = ActivityAuthorizationInfo()

    private init() {}

    /// Brings the activity in line with `running`: started for a fast, updated when its length moved or was
    /// reached, ended when no fast runs.
    func follow(_ running: FastingWindow?, now: Date = Date()) {
        if activity == nil { activity = Activity<FastingActivityAttributes>.activities.first }
        guard let running else {
            if let activity { end(activity) }
            return
        }
        let state = Self.state(running, now: now)
        if let activity {
            // Another fast than the one shown (a restart in between): end the old one and start afresh.
            if activity.content.state.startedAt != state.startedAt {
                end(activity)
            } else {
                if activity.content.state != state {
                    Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
                }
                return
            }
        }
        guard authInfo.areActivitiesEnabled else { return }
        activity = try? Activity.request(attributes: FastingActivityAttributes(title: String(localized: "Fasting")),
                                         content: ActivityContent(state: state, staleDate: nil), pushType: nil)
    }

    static func state(_ fast: FastingWindow, now: Date) -> FastingActivityAttributes.ContentState {
        let status = FastingTimer.status(fast, now: Int(now.timeIntervalSince1970))
        return .init(startedAt: Date(timeIntervalSince1970: TimeInterval(fast.startTs)),
                     targetEnd: status.targetEndTs.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                     leftLabel: String(localized: "Left"),
                     reachedLabel: status.targetReached ? String(localized: "Length reached") : nil)
    }

    private func end(_ activity: Activity<FastingActivityAttributes>) {
        let last = activity.content.state
        Task { await activity.end(ActivityContent(state: last, staleDate: nil), dismissalPolicy: .immediate) }
        self.activity = nil
    }
}
#endif
