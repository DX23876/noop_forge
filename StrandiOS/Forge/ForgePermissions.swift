#if os(iOS)
import AVFoundation
import CoreBluetooth
import CoreLocation
import CoreMotion
import EventKit
import Speech
import SwiftUI
import UserNotifications
import StrandDesign
#if canImport(AlarmKit)
import AlarmKit
#endif

/// Every permission on the Data page: what it is for, whether the phone granted it and the way to change it. The state is
/// read as the page opens and when the wearer comes back from the settings; nothing here ever asks the system.
struct ForgePermissionsGroup: View {
    @EnvironmentObject private var health: HealthKitBridge
    @Environment(\.scenePhase) private var scenePhase
    @State private var states: [AppPermissions.Kind: AppPermissions.State] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: AppPermissions.heading).font(ForgeFont.overDate).foregroundStyle(ForgeColor.secondary)
                .accessibilityAddTraits(.isHeader)
            ForgeGroup {
                ForEach(Array(shown.enumerated()), id: \.element) { i, kind in
                    if i > 0 { ForgeRowDivider(inset: ForgeRowDivider.menuInset) }
                    row(kind)
                }
            }
            Text(verbatim: AppPermissions.note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .task(id: scenePhase) { if scenePhase == .active { await read() } }
    }

    private var shown: [AppPermissions.Kind] {
        AppPermissions.kinds(apple: true).filter { kind in
            if kind == .alarms, #unavailable(iOS 26) { return false }
            return true
        }
    }

    @ViewBuilder private func row(_ kind: AppPermissions.Kind) -> some View {
        let state = kind == .health ? healthState : states[kind]
        let label = ForgeRow(systemImage: symbol(kind), tint: ForgeColor.secondary, title: AppPermissions.title(kind, apple: true),
                             subtitle: AppPermissions.purpose(kind, apple: true), value: state?.title, valueIsWord: true, compact: true,
                             menuRole: hue(kind).role)
        if kind == .health {
            // Apple Health keeps its switches in its own app and never tells what may be read; its page here says both.
            NavigationLink { MoreDestination.appleHealth.destination } label: { label }.buttonStyle(.plain)
        } else {
            Button { open(kind) } label: { label }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Opens the iPhone's settings"))
        }
    }

    private func open(_ kind: AppPermissions.Kind) {
        let address = kind == .notifications ? UIApplication.openNotificationSettingsURLString : UIApplication.openSettingsURLString
        if let url = URL(string: address) { UIApplication.shared.open(url) }
    }

    private var healthState: AppPermissions.State {
        switch health.auth {
        case .authorized: return .allowed
        case .denied: return .notAllowed
        case .unknown: return .notAsked
        case .unavailable, .entitlementMissing: return .unavailable
        }
    }

    private func read() async {
        var now: [AppPermissions.Kind: AppPermissions.State] = [:]
        now[.bluetooth] = Self.state(allowed: CBCentralManager.authorization == .allowedAlways, asked: CBCentralManager.authorization != .notDetermined)
        let notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        now[.notifications] = Self.state(allowed: [.authorized, .provisional, .ephemeral].contains(notifications), asked: notifications != .notDetermined)
        let location = CLLocationManager().authorizationStatus
        now[.location] = Self.state(allowed: location == .authorizedWhenInUse || location == .authorizedAlways, asked: location != .notDetermined)
        let microphone = AVAudioApplication.shared.recordPermission
        now[.microphone] = Self.state(allowed: microphone == .granted, asked: microphone != .undetermined)
        let speech = SFSpeechRecognizer.authorizationStatus()
        now[.speech] = Self.state(allowed: speech == .authorized, asked: speech != .notDetermined)
        let camera = AVCaptureDevice.authorizationStatus(for: .video)
        now[.camera] = Self.state(allowed: camera == .authorized, asked: camera != .notDetermined)
        let calendar = EKEventStore.authorizationStatus(for: .event)
        now[.calendar] = Self.state(allowed: calendar == .fullAccess, asked: calendar != .notDetermined)
        let motion = CMPedometer.authorizationStatus()
        now[.motion] = CMPedometer.isStepCountingAvailable()
            ? Self.state(allowed: motion == .authorized, asked: motion != .notDetermined) : .unavailable
        #if canImport(AlarmKit)
        if #available(iOS 26, *) {
            let alarms = AlarmManager.shared.authorizationState
            now[.alarms] = Self.state(allowed: alarms == .authorized, asked: alarms != .notDetermined)
        }
        #endif
        states = now
    }

    private static func state(allowed: Bool, asked: Bool) -> AppPermissions.State {
        allowed ? .allowed : asked ? .notAllowed : .notAsked
    }

    private func symbol(_ kind: AppPermissions.Kind) -> String {
        switch kind {
        case .bluetooth: return "antenna.radiowaves.left.and.right"
        case .notifications, .wristAlerts: return "bell"
        case .location: return "location"
        case .health: return "heart"
        case .microphone: return "mic"
        case .speech: return "text.bubble"
        case .camera: return "camera"
        case .calendar: return "calendar"
        case .motion: return "figure.walk"
        case .alarms: return "alarm"
        case .calls: return "phone"
        case .quiet: return "moon"
        }
    }

    private func hue(_ kind: AppPermissions.Kind) -> MenuTopic {
        switch kind {
        case .bluetooth: return .device
        case .notifications, .wristAlerts: return .neutral
        case .location: return .food
        case .health: return .heart
        case .microphone, .speech: return .coach
        case .camera: return .body
        case .calendar: return .journal
        case .motion: return .training
        case .alarms, .quiet: return .sleep
        case .calls: return .water
        }
    }
}
#endif
