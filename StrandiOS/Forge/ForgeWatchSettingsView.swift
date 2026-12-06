#if os(iOS)
import SwiftUI
import StrandWatchLink

/// Settings › Apple Watch: how the watch app opens and how a workout behaves on the wrist. Listed only
/// while a watch is paired. Each change goes to the watch at once (`WatchWorkoutPrefs`).
struct ForgeWatchSettingsView: View {
    @AppStorage(WatchWorkoutPrefs.startPageKey) private var startPage = WatchWorkoutSettings.standard.startPage.rawValue
    @AppStorage(WatchWorkoutPrefs.zoneAlertsKey) private var zoneAlerts = WatchWorkoutSettings.standard.zoneAlerts
    @AppStorage(WatchWorkoutPrefs.splitAlertsKey) private var splitAlerts = WatchWorkoutSettings.standard.splitAlerts
    @AppStorage(WatchWorkoutPrefs.showsZonesKey) private var showsZones = WatchWorkoutSettings.standard.showsZones

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                section("When the app opens", footer: "Swipe up or turn the Digital Crown for the other pages.") {
                    Picker(selection: $startPage) {
                        Text("Workouts").tag(WatchWorkoutSettings.StartPage.workouts.rawValue)
                        Text("Today").tag(WatchWorkoutSettings.StartPage.today.rawValue)
                    } label: {
                        Label { Text("Start page") } icon: { Image(systemName: "applewatch").foregroundStyle(ForgeColor.accent) }
                    }
                    .tint(ForgeColor.accent)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
                section("During a workout",
                        footer: "Zones come from your heart rate settings in your profile. Splits follow your distance unit.") {
                    toggle($showsZones, "Heart rate zones", "Show the zone view among the workout views",
                           symbol: "heart.circle.fill", tint: .red)
                    ForgeRowDivider()
                    toggle($zoneAlerts, "Tap when the zone changes", "Off if you just want to train without zones",
                           symbol: "waveform.path", tint: .orange)
                        .disabled(!showsZones)
                    ForgeRowDivider()
                    toggle($splitAlerts, "Split alerts", "A tap and the time at every kilometre or mile",
                           symbol: "flag.checkered", tint: .green)
                }
                ForgeGroup {
                    ForgeWatchMediaToggle()
                        .padding(14)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .navigationTitle(Text(verbatim: "Apple Watch"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: startPage) { changed() }
        .onChange(of: zoneAlerts) { changed() }
        .onChange(of: splitAlerts) { changed() }
        .onChange(of: showsZones) { changed() }
    }

    private func changed() {
        NotificationCenter.default.post(name: WatchWorkoutPrefs.changedNotification, object: nil)
    }

    private func toggle(_ isOn: Binding<Bool>, _ title: LocalizedStringKey, _ subtitle: LocalizedStringKey,
                        symbol: String, tint: Color) -> some View {
        Toggle(isOn: isOn) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    Text(subtitle).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
        }
        .tint(ForgeColor.accent)
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private func section<Content: View>(_ title: LocalizedStringKey, footer: LocalizedStringKey,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(.footnote, weight: .semibold))
                .textCase(.uppercase)
                .foregroundStyle(ForgeColor.secondary)
                .padding(.leading, 16)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            ForgeGroup { content() }
            Text(footer)
                .settingsCaption()
                .padding(.horizontal, 16)
        }
    }
}
#endif
