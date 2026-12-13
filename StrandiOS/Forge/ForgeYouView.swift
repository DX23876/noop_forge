#if os(iOS)
import SwiftUI
import UIKit
import StrandDesign

/// Pushes inside the "You" sheet that are neither a `MoreDestination` nor a Settings route.
enum ForgeYouRoute: Hashable {
    case settings
    case badges
}

/// The page behind the profile photo (owner, 2026-12-05): the personal things that had no place in the
/// five tabs, each as a large illustrated tile, and Settings as one quiet row at the foot. A feature that
/// already lives in a tab (Live, alarms, AgeLess, stress, ECG, cycle, food) is not repeated here, so no
/// screen has two homes. Every tile opens a page that already exists.
struct ForgeYouView: View {
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.forgeTab) private var tab

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: NoopMetrics.space6) {
                VStack(alignment: .leading, spacing: NoopMetrics.space4) {
                    head
                    ForgeYouGroundFacts()
                }
                HStack(spacing: NoopMetrics.space3) {
                    ForgeYouFeatureTile(item: .journal, tall: true)
                    ForgeYouFeatureTile(item: .goals, tall: true)
                }
                // Everything else in one quiet grid, so the whole page fits one screen: progress first,
                // then the records, then the tools.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: NoopMetrics.space2), count: 4),
                          spacing: NoopMetrics.space2) {
                    ForEach(ForgeYouItem.grid) { ForgeYouFeatureTile(item: $0) }
                }
                NavigationLink(value: ForgeYouRoute.settings) {
                    HStack(spacing: NoopMetrics.space3) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 17, weight: .regular))
                            .foregroundStyle(ForgeColor.secondary)
                        Text("Settings").font(.system(.body)).foregroundStyle(ForgeColor.text)
                        Spacer(minLength: NoopMetrics.space2)
                        Image(systemName: "chevron.right")
                            .font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(ForgeColor.tertiary)
                    }
                    .padding(.horizontal, NoopMetrics.space4)
                    .padding(.vertical, 14)
                    // Follows Card transparency and Reduce Transparency, as every card.
                    .background(ForgeCardSurface(radius: 20, tone: StrandPalette.surfaceRaised))
                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, NoopMetrics.space2)
            .padding(.bottom, NoopMetrics.space6)
        }
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                ForgeColor.canvas
                LinearGradient(colors: [ForgeColor.wash(tab), ForgeColor.wash(tab).opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 320)
            }
            .ignoresSafeArea()
        }
        .settingsHeader("You") { dismiss() }
    }

    /// The photo large, so the page reads as the person's own; a tap opens the profile. Beside it the strap's
    /// ring, always here (unlike the tab headers, which show it only when it needs attention), the same ring
    /// with the same charging pulse as on Today, and a tap opens the battery page.
    private var head: some View {
        HStack(spacing: NoopMetrics.space4) {
            NavigationLink(value: MoreDestination.settingsPage(.profile)) {
                HStack(spacing: NoopMetrics.space4) {
                    ProfileAvatarView(imageData: profile.avatarImageData, size: 64, fallbackTint: ForgeColor.accent)
                    Text(profile.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                         ? String(localized: "Your profile") : profile.name)
                        .font(.system(.title3, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    Spacer(minLength: NoopMetrics.space2)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            ForgeYouStrapRuntime()
            DashboardBatteryButton(size: 52, plainGround: true, showsPercent: false, percentInside: true)
                .forgeGlassCapsule()
        }
    }
}

/// The strap's runtime left beside its ring ("~9 days left"), from the same estimate Today's battery row uses
/// (`StrapBatteryCopy.runtimeBadge`). Its own view, so the live state's once-a-second updates redraw this line and
/// not the whole page; empty while charging or before an estimate can be trusted (#713).
private struct ForgeYouStrapRuntime: View {
    @EnvironmentObject private var live: LiveState

    var body: some View {
        if let text = StrapBatteryCopy.runtimeBadge(hoursRemaining: live.batteryEstimate?.hoursRemaining,
                                                    charging: live.charging == true) {
            Text(text)
                .font(.system(.footnote, weight: .medium)).monospacedDigit()
                .foregroundStyle(ForgeColor.secondary)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// Two quiet facts the app's sleep advice rests on, under the head: the sleep need and tonight's bedtime,
/// each with where it comes from. Both read the existing sources and compute nothing: the need is the one
/// the Sleep tab states (`WindDownNudge.sleepNeedMinutes`, kept in step with `SleepModel.currentNeedMin`),
/// and the bedtime is `ForgeToday.plannedBedtime`, the one function every screen that names a bedtime reads.
private struct ForgeYouGroundFacts: View {
    var body: some View {
        let now = Date()
        let needLearned = WindDownNudge.hasLearnedSleepNeed
        let wakeSet = WindDownNudge.hasSetWakeTime
        let bed = ForgeToday.plannedBedtime(now: now)
        HStack(spacing: NoopMetrics.space3) {
            fact(symbol: "moon.zzz.fill", tint: ForgeColor.rest,
                 label: Text("Sleep need"),
                 value: Text(verbatim: ForgeSleepView.durationText(Double(WindDownNudge.sleepNeedMinutes))),
                 source: needLearned ? Text("learned") : Text("starting value"))
            NavigationLink(value: MoreDestination.alarms) {
                fact(symbol: "bed.double.fill", tint: ForgeColor.rest,
                     label: Text("Bedtime"),
                     value: bed.map { Text($0, format: .dateTime.hour().minute().locale(AppLanguage.activeLocale)) }
                        ?? Text("Not set yet"),
                     source: wakeSet ? Text("from your wake time") : Text("starting value"))
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Opens alarms, where the wake time is set."))
        }
    }

    private func fact(symbol: String, tint: Color, label: Text, value: Text, source: Text) -> some View {
        HStack(alignment: .center, spacing: NoopMetrics.space2) {
            Image(systemName: symbol)
                .font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(Circle().fill(tint.opacity(ForgeOpacity.wash)))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                label
                    .font(.system(.caption))
                    .foregroundStyle(ForgeColor.secondary)
                    .lineLimit(1)
                value
                    .font(ForgeFont.rounded(17))
                    .monospacedDigit()
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(1)
                source
                    .font(.system(.caption2))
                    .foregroundStyle(ForgeColor.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, NoopMetrics.space3)
        .padding(.vertical, NoopMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ForgeCardSurface(radius: 16, tone: StrandPalette.surfaceRaised))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// One entry on the "You" page: its words, its colour, its picture and where it leads.
enum ForgeYouItem: String, Identifiable, CaseIterable {
    case journal, goals, whatWorks, momentum, badges, records, body, breathe, explore, compare

    var id: String { rawValue }

    /// The small tiles, in reading order: progress, records, tools.
    static let grid: [ForgeYouItem] = [.whatWorks, .momentum, .badges, .explore, .records, .body, .breathe, .compare]

    var title: String {
        switch self {
        case .journal: String(localized: "Journal")
        case .goals: String(localized: "My goals")
        case .whatWorks: String(localized: "What works")
        case .momentum: String(localized: "Momentum")
        case .badges: String(localized: "Achievements")
        case .records: String(localized: "Health records")
        case .body: String(localized: "Body")
        case .breathe: String(localized: "Breathe")
        case .explore: String(localized: "Explore")
        case .compare: String(localized: "Compare")
        }
    }

    var subtitle: String {
        switch self {
        case .journal: String(localized: "Habits and experiments")
        case .goals: String(localized: "Week, month and long term")
        // The small tiles carry these under their names, so each says in a few words what the page behind
        // it holds: the habits that go with Charge, the ranked list of what to do next, badges with personal
        // records, every measure's history, the lab values the wearer keeps, dated body measurements, the
        // paced-breathing trainer, and two to four measures on one chart.
        case .whatWorks: String(localized: "What goes with your scores")
        case .momentum: String(localized: "What is next")
        case .badges: String(localized: "Badges and records")
        case .records: String(localized: "Your lab values")
        case .body: String(localized: "Weight and measurements")
        case .breathe: String(localized: "Paced breathing")
        case .explore: String(localized: "Every measure")
        case .compare: String(localized: "Measures side by side")
        }
    }

    /// Each entry's own colour, the one its illustration is drawn in, so tile and picture belong together.
    var tint: Color {
        switch self {
        case .journal: ForgeColor.effort
        case .goals: ForgeColor.charge
        case .whatWorks: ForgeColor.fat
        case .momentum: ForgeColor.trainingAccent
        case .badges: StrandPalette.metricAmber
        case .records: ForgeColor.protein
        case .body: ForgeColor.cycleFollicular
        case .breathe: ForgeColor.nutrientSea
        case .explore: ForgeColor.carbs
        case .compare: ForgeColor.rest
        }
    }

    /// The illustration in the asset catalogue. Until it is there the tile shows `symbol` instead.
    var artName: String { "youArt_\(rawValue)" }

    var symbol: String {
        switch self {
        case .journal: "book.closed.fill"
        case .goals: "flag.fill"
        case .whatWorks: "lightbulb.fill"
        case .momentum: "bolt.horizontal.fill"
        case .badges: "medal.fill"
        case .records: "testtube.2"
        case .body: "figure.stand"
        case .breathe: "wind"
        case .explore: "safari.fill"
        case .compare: "scalemass.fill"
        }
    }
}

/// A tile: the item's picture, its name and, on the two large tiles, one line of what it holds. A soft wash
/// of the item's colour from the top gives each tile its own light without a coloured block.
struct ForgeYouFeatureTile: View {
    let item: ForgeYouItem
    var tall = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: tall ? 24 : 20, style: .continuous) }

    var body: some View {
        // Each tile links with its route's own type: a value wrapped in `AnyHashable` reaches the path as
        // `AnyHashable`, which no `navigationDestination(for:)` matches, so the tap would open nothing.
        Group {
            switch item {
            case .journal: link(MoreDestination.insights)
            case .goals: link(TabRoute.goals)
            case .whatWorks: link(MoreDestination.insightsHub)
            case .momentum: link(MoreDestination.momentum)
            case .badges: link(ForgeYouRoute.badges)
            case .records: link(MoreDestination.labBook)
            case .body: link(MoreDestination.body)
            case .breathe: link(MoreDestination.breathe)
            case .explore: link(MoreDestination.explore)
            case .compare: link(MoreDestination.compare)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(item.title))
        .accessibilityHint(Text(item.subtitle))
        .accessibilityAddTraits(.isButton)
    }

    private func link<Route: Hashable>(_ route: Route) -> some View {
        NavigationLink(value: route) {
            Group { if tall { large } else { small } }
                .background {
                    ForgeCardSurface(radius: tall ? 24 : 20, tone: StrandPalette.surfaceRaised)
                        .overlay(shape.fill(LinearGradient(colors: [item.tint.opacity(0.16), item.tint.opacity(0.02)],
                                                           startPoint: .top, endPoint: .bottom)))
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            art(size: 76)
            Spacer(minLength: 0)
            Text(item.title)
                .font(.system(.headline, weight: .semibold))
                .foregroundStyle(ForgeColor.text)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(item.subtitle)
                .font(StrandFont.caption)
                .foregroundStyle(ForgeColor.secondary)
                .lineLimit(2, reservesSpace: true)
        }
        .padding(NoopMetrics.space4)
        .frame(maxWidth: .infinity, minHeight: 190, alignment: .leading)
    }

    private var small: some View {
        VStack(spacing: 4) {
            art(size: 48)
            Text(item.title)
                .font(.system(.caption, weight: .semibold))
                .foregroundStyle(ForgeColor.text)
                .multilineTextAlignment(.center)
                // A one-word title shrinks rather than breaking mid-word ("Achieve-ments").
                .lineLimit(item.title.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.7)
            // What is behind the tile, in a few grey words.
            Text(item.subtitle)
                .font(.system(.caption2))
                .foregroundStyle(ForgeColor.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, NoopMetrics.space4)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func art(size: CGFloat) -> some View {
        if UIImage(named: item.artName) != nil {
            Image(item.artName)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            // Stand-in until the illustration exists: the symbol in the item's colour.
            Image(systemName: item.symbol)
                .font(.system(size: size * 0.62, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(item.tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }
}
#endif
