#if os(iOS)
import SwiftUI
import AppIntents
import StrandDesign

/// Surfaces NOOP's already-registered App Intents (see StrandiOS/System/NOOPAppIntents.swift) in the
/// UI so users discover them. `NOOPShortcuts` registers ten of them with
/// Siri/Spotlight/Shortcuts, but nothing in-app advertised them — this is the iOS analogue of the
/// Mac's strap-double-tap-runs-a-Shortcut feature. Apple's `SiriTipView`/`ShortcutsLink` (iOS 16+)
/// do exactly that: tip the user on the spoken phrase and deep-link into the Shortcuts app, scoped to
/// this app automatically.
struct SiriShortcutsSettingsView: View {
    var body: some View {
        ScreenScaffold(title: "Siri & Shortcuts",
                       subtitle: classicOnlySubtitle("Run Forge actions hands-free.")) {
            if NoopVisualStyle.skin == .forge {
                forgeActions
                forgeControls
                forgeExport
            } else {
                tips
                shortcutsCard
            }
        }
        .pagePicture("mic.fill", accent: "sparkles", tint: .purple)
    }

    /// What Siri does, one row per action with a sentence that starts it (`NOOPShortcuts`).
    private var forgeActions: some View {
        ForgeListGroup("Say it to Siri",
                       note: "Starting a workout, logging food and asking the coach open Forge. Everything else works without opening it.") {
            ForEach(SpokenAction.all) { action in
                if action.id != SpokenAction.all.first?.id { rowDivider }
                forgeAction(action.symbol, action.title, action.sentence)
            }
        }
        .environment(\.forgeQuietSymbols, true)
    }

    /// The controls themselves are added in Control Center; an app cannot do it for the wearer.
    @ViewBuilder
    private var forgeControls: some View {
        if #available(iOS 18.0, *) {
            ForgeListGroup("Control Center",
                           note: "Open Control Center, tap the plus at the top and search for NOOP Forge. The same buttons fit on the lock screen and the Action button.") {
                forgeAction("switch.2", String(localized: "Buttons to add"), Self.controlNames.joined(separator: " · "))
            }
            .environment(\.forgeQuietSymbols, true)
        }
    }

    private static var controlNames: [String] {
        [String(localized: "Start workout"), String(localized: "Fasting"), String(localized: "Log Water"),
         String(localized: "Log food"), String(localized: "Quick counter"), String(localized: "Mark a moment"),
         String(localized: "Sync strap"), String(localized: "Live heart rate")]
    }

    private var rowDivider: some View {
        Divider().overlay(StrandPalette.hairline).padding(.leading, NoopMetrics.space6 + NoopMetrics.space4)
    }

    private func forgeAction(_ symbol: String, _ title: String, _ note: String) -> some View {
        ForgeTileRow(symbol: symbol, tint: StrandPalette.textSecondary, title: title, subtitle: note) { EmptyView() }
            .padding(.vertical, NoopMetrics.space1)
            .accessibilityElement(children: .combine)
    }

    private var forgeExport: some View {
        ForgeListGroup("Shortcuts",
                       note: "Coffee, mood, sleep marks, a buzz on the strap and the backup are actions in the Shortcuts app too.") {
            ForgeLinkRow(title: "Shortcut export", subtitle: "Today's scores as a shortcut input") {
                ShortcutExportSettingsView()
            }
            Divider().overlay(StrandPalette.hairline)
            ShortcutsLink()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, NoopMetrics.space2)
        }
    }

    private var tips: some View {
        StrandCard(padding: 20) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "mic.fill")
                        .appleInspiredMenuIcon("siriShortcuts")
                        .accessibilityHidden(true)
                    Text("Ready-made actions")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                }
                Text("Sync your strap, buzz it or mark a moment from Siri, Spotlight, the Shortcuts app, or a Back-Tap / automation. No setup needed.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                SiriTipView(intent: SyncStrapIntent(), isVisible: .constant(true))
                    .siriTipViewStyle(.dark)
                SiriTipView(intent: LogCupOfWaterIntent(), isVisible: .constant(true))
                    .siriTipViewStyle(.dark)
                SiriTipView(intent: MarkMomentIntent(), isVisible: .constant(true))
                    .siriTipViewStyle(.dark)
            }
        }
    }

    private var shortcutsCard: some View {
        StrandCard(padding: 20) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "square.stack.3d.up.fill")
                        .appleInspiredMenuIcon("siriShortcuts")
                        .accessibilityHidden(true)
                    Text("Build your own")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                }
                Text("Wire Forge's actions into a Back-Tap, a focus automation, or a longer Shortcut. For example, double-tap the back of your iPhone to buzz the strap.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ShortcutsLink()
            }
        }
    }
}

/// One action Siri knows, with the sentence as `AppShortcuts.xcstrings` has it in the app's language, so the page can
/// never show words Siri does not take.
private struct SpokenAction: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let sentence: String

    /// `phrase` is the English key; `filled` puts a name in the place of its parameter.
    private init(_ phrase: String, _ symbol: String, _ title: String, filled: [String: String] = [:]) {
        id = phrase
        self.symbol = symbol
        self.title = title
        var words = Bundle.main.localizedString(forKey: phrase, value: phrase, table: "AppShortcuts")
        for (name, value) in filled { words = words.replacingOccurrences(of: "${\(name)}", with: value) }
        sentence = words.replacingOccurrences(of: "${applicationName}", with: "NOOP Forge")
    }

    static let all: [SpokenAction] = [
        SpokenAction("Start a workout in ${applicationName}", "figure.run", String(localized: "Start a workout")),
        SpokenAction("Log water in ${applicationName}", "drop.fill", String(localized: "Log Water")),
        SpokenAction("Log food in ${applicationName}", "fork.knife", String(localized: "Log food")),
        SpokenAction("${change} in ${applicationName}", "timer", String(localized: "Fasting"),
                     filled: ["change": String(localized: "Start fasting")]),
        SpokenAction("Count ${exercise} in ${applicationName}", "plus.circle", String(localized: "Quick counter"),
                     filled: ["exercise": String(localized: "Push-ups")]),
        SpokenAction("Mark a moment in ${applicationName}", "mappin.and.ellipse", String(localized: "Mark a moment")),
        SpokenAction("What's my recovery in ${applicationName}", "bolt.heart.fill", String(localized: "What's my Charge?")),
        SpokenAction("Sync my ${applicationName} strap", "arrow.triangle.2.circlepath", String(localized: "Sync my strap")),
        SpokenAction("How are my goals in ${applicationName}", "target", String(localized: "How are my goals?")),
        SpokenAction("Ask ${applicationName} Coach", "sparkles", String(localized: "Ask the coach")),
    ]
}
#endif
