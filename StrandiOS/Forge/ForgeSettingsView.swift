#if os(iOS)
import SwiftUI
import StrandDesign

/// Pushes inside the redesign's Settings sheet that are not a `MoreDestination`.
enum ForgeSettingsRoute: Hashable {
    /// The full former More index (every screen, with search). No longer listed in Settings, where the one
    /// search covers every screen; kept as a route for deep links.
    case allFeatures
    /// How Charge, Effort and Rest are scored: the guide and the model, as one page.
    case scoringGuide
    /// The grouped Strap page and the Devices and data sources page.
    case strap
    case devicesSources
}

/// The redesign's Settings (opened from the profile photo): profile and strap first, then the existing
/// Settings pages grouped as in the prototype. Every row opens a page that already exists
/// (`MoreDestination.settingsPage`), so this is a new index, not new settings.
struct ForgeSettingsView<DeviceRow: View>: View {
    @ViewBuilder var deviceRow: () -> DeviceRow

    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SettingsList {
                    NavigationLink(value: MoreDestination.settingsPage(.profile)) {
                        HStack(spacing: SettingsListMetrics.gap) {
                            ProfileAvatarView(imageData: profile.avatarImageData, size: SettingsListMetrics.tile,
                                              fallbackTint: ForgeColor.accent)
                            Text("Your profile").font(.system(.body)).foregroundStyle(ForgeColor.text)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.system(.footnote, weight: .semibold))
                                .foregroundStyle(ForgeColor.tertiary)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                SettingsList {
                    NavigationLink(value: ForgeSettingsRoute.strap) {
                        ForgeStrapRow()
                    }
                    .buttonStyle(.plain)
                }
                group {
                    pageRow(.goals)
                    pageRow(.training)
                    pageRow(.coach)
                }
                group {
                    pageRow(.strapActions)
                    NavigationLink(value: ForgeSettingsRoute.devicesSources) {
                        SettingsLinkLabel(icon: SettingsIcon("arrow.triangle.branch", tint: .teal),
                                          title: Text("Devices and data sources"))
                    }
                    .buttonStyle(.plain)
                }
                group {
                    pageRow(.appearance)
                    pageRow(.todayTrends)
                    pageRow(.languageUnits)
                    pageRow(.notifications, title: "Alerts and reminders")
                    pageRow(.siri)
                }
                group {
                    pageRow(.dataBackup)
                    pageRow(.calculations)
                }
                group {
                    pageRow(.help)
                    pageRow(.roadmap)
                    pageRow(.lab)
                    pageRow(.about)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { searchBar }
        .settingsHeader("Settings") { dismiss() }
    }

    /// The one search, floating over the foot of the index where a thumb reaches it.
    private var searchBar: some View {
        NavigationLink(value: ForgeRoute.search) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                Text("Search").lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(.body))
            .foregroundStyle(ForgeColor.secondary)
            .padding(.horizontal, 20)
            .frame(minHeight: 54)
            .modifier(SearchGlass())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
        .padding(.top, NoopMetrics.space5)
        .padding(.bottom, 4)
        // The rows fade out under the capsule, so no name shows through it.
        .background(LinearGradient(stops: [.init(color: ForgeColor.canvas.opacity(0), location: 0),
                                           .init(color: ForgeColor.canvas.opacity(0.94), location: 0.6)],
                                   startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false))
    }

    private func pageRow(_ page: SettingsPage, title: LocalizedStringKey? = nil) -> some View {
        NavigationLink(value: MoreDestination.settingsPage(page)) {
            SettingsLinkLabel(icon: SettingsIcon(page.icon, tint: page.forgeTint),
                              title: title.map { Text($0) } ?? Text(page.title))
        }
        .buttonStyle(.plain)
    }

    private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        SettingsList { content() }
    }
}

private struct SearchGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            content.background(Capsule().fill(.ultraThinMaterial))
        }
    }
}

/// The strap's row at the head of the index with its state at the end. Its own view, so the strap's ticks
/// redraw only this row.
private struct ForgeStrapRow: View {
    @EnvironmentObject private var live: LiveState

    private var state: String {
        guard live.connected else { return String(localized: "Not connected") }
        guard let battery = live.batteryPct else { return String(localized: "Connected") }
        return "\(Int(battery.rounded())) %"
    }

    var body: some View {
        SettingsLinkLabel(icon: SettingsIcon("sensor.tag.radiowaves.forward.fill", tint: .blue),
                          title: Text("Strap"), value: state)
    }
}
#endif
