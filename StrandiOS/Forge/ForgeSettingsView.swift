#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore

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
    /// How the watch app opens and how workouts run on it; listed only with a paired watch.
    case appleWatch
}

/// The redesign's Settings (opened from the profile photo): profile and strap first, then the existing
/// Settings pages grouped as in the prototype. Every row opens a page that already exists
/// (`MoreDestination.settingsPage`), so this is a new index, not new settings.
struct ForgeSettingsView<DeviceRow: View>: View {
    /// False when pushed from the "You" page: the back button leads there, so no close button beside it.
    var closes = true
    @ViewBuilder var deviceRow: () -> DeviceRow

    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var watch: WatchSessionBridge
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTab) private var tab
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachEnabled = false
    @AppStorage(AppLanguage.storageKey) private var languageRaw = AppLanguage.system.rawValue

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // What this page is, in one line, so the index reads as a map rather than a list of names.
                Text("Set up your device, your plan, how NOOP looks and what happens to your data.")
                    .font(.system(.subheadline))
                    .foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
                SettingsList {
                    NavigationLink(value: MoreDestination.settingsPage(.profile)) {
                        HStack(spacing: SettingsListMetrics.gap) {
                            ProfileAvatarView(imageData: profile.avatarImageData, size: SettingsListMetrics.tile,
                                              fallbackTint: ForgeColor.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Your profile").font(.system(.body)).foregroundStyle(ForgeColor.text)
                                Text(SettingsPage.profile.subtitle)
                                    .font(.system(.subheadline)).foregroundStyle(ForgeColor.secondary)
                                    .lineLimit(2)
                            }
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
                StrapOnly {
                    SettingsList {
                        NavigationLink(value: ForgeSettingsRoute.strap) {
                            ForgeStrapRow()
                        }
                        .buttonStyle(.plain)
                    }
                }
                // Goals live on the "You" page since 2026-12-05; one home, not two.
                group("Plan and coach") {
                    pageRow(.training)
                    pageRow(.coach, value: coachEnabled ? String(localized: "On") : String(localized: "Off"))
                }
                group(repo.activeDeviceIsAppleWatch ? "Devices" : "Strap and devices") {
                    StrapOnly { pageRow(.strapActions) }
                    NavigationLink(value: ForgeSettingsRoute.devicesSources) {
                        ForgeHubRowLabel(icon: SettingsIcon("arrow.triangle.branch", tint: .teal),
                                         title: Text("Devices and data sources"),
                                         subtitle: Text("Devices, imports and where steps come from"))
                    }
                    .buttonStyle(.plain)
                    // The watch row is the NOOP app on the watch, named so, because the watch can be the data
                    // source (through Apple Health) while that app is not installed. It is always listed; when this installation cannot use the watch app it
                    // is greyed out with the one reason `AppleWatchAvailability` gives (signature, bundle,
                    // pairing), so a sideloaded install says why instead of hiding the option.
                    if case .unusable(let reason) = AppleWatchAvailability.watchApp(
                        AppleWatchAvailabilityReader.facts(watch: watch)) {
                        ForgeHubRowLabel(icon: SettingsIcon("applewatch", tint: .gray),
                                         title: Text("NOOP on Apple Watch"),
                                         subtitle: Text(verbatim: AppleWatchAvailabilityReader.text(reason)))
                            .opacity(0.5)
                            .accessibilityElement(children: .combine)
                    } else {
                        NavigationLink(value: ForgeSettingsRoute.appleWatch) {
                            ForgeHubRowLabel(icon: SettingsIcon("applewatch", tint: .orange),
                                             title: Text("NOOP on Apple Watch"),
                                             subtitle: Text("Start page, zones, splits, animations"))
                        }
                        .buttonStyle(.plain)
                    }
                }
                group("Look and language") {
                    pageRow(.appearance, value: profileValue)
                    pageRow(.todayTrends)
                    pageRow(.languageUnits, value: languageValue)
                }
                group("Reminders and shortcuts") {
                    pageRow(.notifications, title: "Alerts and reminders")
                    pageRow(.siri)
                }
                group("Data and calculation") {
                    pageRow(.dataBackup)
                    pageRow(.calculations)
                }
                group("Help and more") {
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
        .background(alignment: .top) {
            // The page takes its area's wash at the top, as the tabs do, so Settings belongs to the app.
            ZStack(alignment: .top) {
                ForgeColor.canvas
                LinearGradient(colors: [ForgeColor.wash(tab), ForgeColor.wash(tab).opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 320)
            }
            .ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom) { searchBar }
        .settingsHeader("Settings", close: closes ? { dismiss() } : nil)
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

    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = NoopVisualStyle.ForgeColorProfile.colorful.rawValue

    private var profileValue: String {
        switch NoopVisualStyle.ForgeColorProfile.resolve(profileRaw) {
        case .colorful: return String(localized: "Colorful")
        case .stone: return String(localized: "Stone")
        case .slate: return String(localized: "Slate")
        case .sage: return String(localized: "Sage")
        case .ember: return String(localized: "Ember")
        }
    }

    /// The language the wearer picked, in its own name; nothing while the app follows the system.
    private var languageValue: String? {
        let language = AppLanguage.resolve(languageRaw)
        return language == .system ? nil : language.autonym
    }

    /// A page's row: its name and, in grey under it, what the page holds (`SettingsPage.subtitle`, the same
    /// line the Settings search shows, so the two never describe a page differently).
    private func pageRow(_ page: SettingsPage, title: LocalizedStringKey? = nil, value: String? = nil) -> some View {
        NavigationLink(value: MoreDestination.settingsPage(page)) {
            ForgeHubRowLabel(icon: SettingsIcon(page.icon, tint: page.forgeTint),
                             title: title.map { Text($0) } ?? Text(page.title),
                             subtitle: Text(page.subtitle), value: value)
        }
        .buttonStyle(.plain)
    }

    private func group<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        SettingsListGroup(title: title) { content() }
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

/// A row of the index: the page's tile and name, and in grey under the name what the page holds. Also used
/// by the grouped pages (`ForgeSettingsHubs`), so a link row reads the same wherever it sits.
struct ForgeHubRowLabel: View {
    let icon: SettingsIcon
    let title: Text
    let subtitle: Text
    var value: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: SettingsListMetrics.gap) {
                SettingsTile(icon: icon)
                VStack(alignment: .leading, spacing: 2) {
                    title
                        .font(.system(.body))
                        .foregroundStyle(ForgeColor.text)
                        .multilineTextAlignment(.leading)
                    subtitle
                        .font(.system(.subheadline))
                        .foregroundStyle(ForgeColor.secondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if let value {
                Text(value).font(.system(.body)).foregroundStyle(ForgeColor.secondary).lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(ForgeColor.tertiary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: SettingsListMetrics.rowHeight - 16)
        .contentShape(Rectangle())
    }
}

/// The strap's row at the head of the index with its state under the name. Its own view, so the strap's
/// ticks redraw only this row. The state is the one strap battery status (`StrapBatteryStatusReader`)
/// the battery page and the strap settings show, so this row cannot claim a level they do not.
private struct ForgeStrapRow: View {
    var body: some View {
        StrapBatteryStatusReader { status, _ in
            row(status)
        }
    }

    private func row(_ status: StrapBatteryStatus) -> some View {
        let fraction = status.strapIsActive ? status.percent.map { CGFloat($0 / 100) } : nil
        return HStack(spacing: 14) {
            ZStack {
                Circle().stroke(ForgeColor.fill, lineWidth: 5)
                if let fraction {
                    // Full colour for a level from the live link; a level from an earlier link is drawn
                    // quieter, so the ring never looks like a current reading it is not.
                    Circle().trim(from: 0, to: fraction)
                        .stroke(ForgeColor.charge.opacity(status.isLive ? 1 : 0.4),
                                style: StrokeStyle(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
            }
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Strap").font(.system(.headline)).foregroundStyle(ForgeColor.text)
                Text(StrapBatteryCopy.summary(status)).font(.system(.subheadline)).foregroundStyle(ForgeColor.secondary)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(.footnote, weight: .semibold))
                .foregroundStyle(ForgeColor.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}
#endif
