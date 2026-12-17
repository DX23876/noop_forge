#if os(iOS)
import SwiftUI
import StrandDesign
import StrandCore

// The redesign's grouped Settings pages (navigation proposal, 2026-11): one entry where there used to be
// several. Each row opens the page that already holds those controls, so no setting moves or disappears;
// only the index gets shorter.

/// Strap: the one entry for the strap (navigation round 2026-12-17): syncing its history, the connection,
/// recording and battery, what it does on a double-tap, the devices and heart-rate sharing. Before, these were
/// four rows in Settings, and "Sync now" stood only on the Health Monitor.
struct ForgeStrapSettingsView<DeviceRow: View>: View {
    @ViewBuilder var deviceRow: () -> DeviceRow

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                SyncStatusSection()
                SettingsView(embedded: [.strap])
                PowerSavingView(embedded: true)
                SettingsList {
                    link(.settingsPage(.strapActions), SettingsPage.strapActions.icon, "Strap Actions",
                         subtitle: Text(SettingsPage.strapActions.subtitle))
                    link(.devices, "sensor.tag.radiowaves.forward", "Devices",
                         subtitle: Text("Strap, chest strap, ring, Apple Watch"))
                }
                SettingsView(embedded: [.heartRateSharing])
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .environment(\.settingsTint, .blue)
        .settingsHeader("Strap")
    }

    private func link(_ destination: MoreDestination, _ symbol: String, _ title: LocalizedStringKey,
                      subtitle: Text) -> some View {
        NavigationLink(value: destination) {
            ForgeHubRowLabel(icon: SettingsIcon(symbol), title: Text(title), subtitle: subtitle)
        }
        .buttonStyle(.plain)
    }
}

/// Data sources: the imports and readers that feed NOOP and where the steps come from. The devices themselves are
/// under Strap.
struct ForgeDevicesSourcesView: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var intelligence: IntelligenceEngine
    @AppStorage(StepsSource.defaultsKey) private var stepsSourceRaw = StepsSource.automatic.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Devices are one tap from Strap, their one home (navigation round 2026-12-17).
                SettingsListGroup(title: "Bring in history") {
                    link(.dataSources, "square.and.arrow.down.fill", .indigo, Text("Imports"))
                    link(.appleHealth, "heart.fill", .red, Text(verbatim: "Apple Health"))
                    link(.miBand, "figure.walk.motion", .orange, Text(verbatim: "Mi Band"))
                    link(.fusedRecord, "square.stack.3d.up.fill", .purple, Text("Values by source"))
                }
                stepsSourcePicker
                SettingsView(embedded: [.steps])
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .environment(\.settingsTint, .teal)
        .settingsHeader("Data sources")
    }

    private func link(_ destination: MoreDestination, _ symbol: String, _ tint: Color, _ title: Text,
                      info: Text? = nil) -> some View {
        NavigationLink(value: destination) {
            SettingsLinkLabel(icon: SettingsIcon(symbol, tint: tint), title: title, info: info)
        }
        .buttonStyle(.plain)
    }

    /// Where the daily steps come from (`StepsSource`), read by the one steps resolver. A new choice rebuilds the
    /// AgeLess weeks, the only stored values that read steps, and refreshes the screens.
    private var stepsSourcePicker: some View {
        SettingsListGroup(title: "Steps from",
                          info: Text("Automatic takes the strap's count first, then the phone's.")) {
            SettingsSegments(options: [
                (StepsSource.automatic.rawValue, Text("Automatic")),
                (StepsSource.strap.rawValue, Text("Strap")),
                (StepsSource.phone.rawValue, Text(verbatim: "Apple Health")),
            ], selection: $stepsSourceRaw)
            .padding(.vertical, NoopMetrics.space1)
            .accessibilityLabel(Text("Steps from"))
        }
        .onChange(of: stepsSourceRaw) { _, _ in
            Task {
                if let store = await repo.storeHandle() {
                    try? await DailyAnalysis.deleteHealthspanWeeks(store: store, deviceId: repo.deviceId)
                }
                await intelligence.analyzeRecent(allowDayReuse: false)
                await repo.refresh()
            }
        }
    }
}

/// How NOOP scores: the guide in words and the model working on this iPhone, as two tabs of one page.
/// Before, the guide was "How scores work" in Settings and the model "How Scoring Works" in More.
struct ForgeHowScoresView: View {
    let onClose: () -> Void
    @State private var part = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("Part", selection: $part) {
                Text("Explained").tag(0)
                Text("Your model").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            if part == 0 {
                ScoringGuideView(onClose: onClose)
            } else {
                IntelligenceView()
            }
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .navigationTitle(Text("How NOOP scores"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
