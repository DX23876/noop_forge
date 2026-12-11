#if os(iOS) && DEBUG
import SwiftUI
import StrandTraining

// Screenshots only (DEBUG): `--demo-studio <page>` opens one Studio page over the Training tab once the followed plan
// has loaded, so a photo round needs no taps. Pages: plan, audit, forecast, profile, guided, builder.
//
// Analysis migration required: no. Nothing outside DEBUG changes.

enum StudioDemoPage: String, Identifiable {
    case plan, audit, forecast, profile, guided, builder
    var id: String { rawValue }

    /// Opens once per launch.
    @MainActor private static var opened = false

    @MainActor static var requested: StudioDemoPage? {
        guard !opened else { return nil }
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--demo-studio"), i + 1 < args.count else { return nil }
        opened = true
        return StudioDemoPage(rawValue: args[i + 1])
    }
}

struct StudioDemoPageView: View {
    let page: StudioDemoPage
    @ObservedObject var studio: StudioController
    let limits: PlanLimits
    @EnvironmentObject private var appModel: AppModel

    var body: some View {
        if let plan = studio.active {
            switch page {
            case .plan:
                NavigationStack { StudioPlanView(studio: studio, plan: plan, limits: limits) }
                .tint(ForgeColor.trainingAccent)
            case .audit:
                NavigationStack {
                    StudioAuditView(plan: plan, audit: studio.audit(plan, limits: limits),
                                    experience: studio.profile.experience)
                }
                .tint(ForgeColor.trainingAccent)
            case .forecast:
                NavigationStack { StudioForecastPage(studio: studio, plan: plan) }
                .tint(ForgeColor.trainingAccent)
            case .profile:
                NavigationStack {
                    StudioAthleteProfileView(profile: plan.setup.effectiveProfile(studio.profile),
                                             detailed: plan.setup.detailed,
                                             exerciseName: studio.exerciseName)
                }
                .tint(ForgeColor.trainingAccent)
            case .guided:
                let week = studio.currentWeekIndex(of: plan) ?? 0
                if let session = plan.week(week).first(where: { if case .endurance = $0.content { return true }; return false }) {
                    StudioGuidedSessionView(session: session, profile: studio.profile, heartRate: { appModel.bpm })
                }
            case .builder:
                EmptyView()
            }
        }
    }
}
#endif
