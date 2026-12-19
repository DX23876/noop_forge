import SwiftUI
import StrandDesign
import StrandCore

/// Today's warning when the strap's data stops arriving (`StrapSyncHealth`, shared with Android).
///
/// 2026-12-09: a WHOOP MG sent only live heart rate for two days after its handshake was switched off, and the
/// only words about it sat on the Devices page. Sleep, steps and recovery quietly went thin. This card says it
/// where the wearer looks, names the cause the link knows, and offers the one step that helps. Its own leaf, so
/// the live stream does not re-render Today; it re-reads every minute and whenever the link changes.
struct StrapSyncWarningCard: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var live: LiveState
    @EnvironmentObject private var router: NavRouter
    @State private var warning: StrapSyncWarning?

    var body: some View {
        Group {
            if let warning {
                NoopCard(padding: 14, tint: StrandPalette.statusWarning, kind: .state) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: warning.kind == .outOfRange ? "antenna.radiowaves.left.and.right.slash"
                                                                           : "exclamationmark.triangle.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(StrandPalette.statusWarningForeground)
                                .frame(width: 30, height: 30)
                                .background(StrandPalette.statusWarning.opacity(0.16), in: Circle())
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(Self.title(warning))
                                    .font(StrandFont.headline)
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Text(Self.detail(warning))
                                    .font(StrandFont.subhead)
                                    .foregroundStyle(StrandPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        action(warning)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .transition(.opacity)
            }
        }
        .task(id: live.connected) {
            while !Task.isCancelled {
                let next = await repo.strapSyncWarning(facts: model.ble.strapLinkFacts)
                if next != warning { withAnimation(.snappy) { warning = next } }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    @ViewBuilder
    private func action(_ warning: StrapSyncWarning) -> some View {
        if warning.cause == .locked {
            // Reconnecting does not help a locked strap; the firmware page says what does.
            Link(destination: StrapHistoryAccess.helpURL) {
                Label(String(localized: "What you can do"), systemImage: "arrow.up.right.square")
            }
            .buttonStyle(.bordered)
            .tint(StrandPalette.statusWarning)
        } else if warning.kind == .noHistory, warning.cause != .pairingRefused {
            Button {
                // An explicit Connect: one fresh handshake even while it is switched off (`BLEManager.connect`).
                model.ble.connect()
            } label: {
                Label(String(localized: "Reconnect strap"), systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(.borderedProminent)
            .tint(StrandPalette.statusWarning)
        } else {
            Button {
                router.openDevices()
            } label: {
                Label(String(localized: "Open Devices"), systemImage: "sensor.tag.radiowaves.forward")
            }
            .buttonStyle(.bordered)
            .tint(StrandPalette.statusWarning)
        }
    }

    static func title(_ warning: StrapSyncWarning) -> String {
        if warning.cause == .locked { return String(localized: "Your strap is locked") }
        switch warning.kind {
        case .noHistory: return String(localized: "Your strap only sends live heart rate")
        case .outOfRange: return String(localized: "Your strap is out of reach")
        }
    }

    static func detail(_ warning: StrapSyncWarning) -> String {
        let since = warning.since.map {
            $0.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()
                .locale(AppLanguage.activeLocale))
        }
        var lines: [String] = []
        switch (warning.kind, warning.cause) {
        case (.outOfRange, _):
            lines.append(since.map { String(localized: "Last contact \($0). Bring your phone close to the strap and keep NOOP open for a moment.") }
                ?? String(localized: "Bring your phone close to the strap and keep NOOP open for a moment."))
        case (.noHistory, .locked):
            lines.append(StrapHistoryAccess.locked.detail ?? "")
            lines.append(String(localized: "Strap Lab (straplab.org) can unlock it."))
        case (.noHistory, .pairingRefused):
            lines.append(String(localized: "It refuses to pair, so sleep, steps and recovery stay on the strap. Close the WHOOP app, remove the strap from your phone's Bluetooth settings, tap it until it flashes blue, then connect it in Devices."))
        case (.noHistory, _):
            lines.append(since.map { String(localized: "Sleep, steps and recovery need its history, and none has arrived since \($0).") }
                ?? String(localized: "Sleep, steps and recovery need its history, and none has arrived yet."))
            lines.append(String(localized: "Reconnecting tries the handshake again."))
        }
        if warning.urgent, warning.kind == .noHistory {
            lines.append(String(localized: "The strap keeps its data for a while, but not forever: reconnect soon."))
        }
        return lines.joined(separator: " ")
    }
}
