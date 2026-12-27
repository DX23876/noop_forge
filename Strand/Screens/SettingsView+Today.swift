// Guided training and the Today and Trends cards of Settings, split out of SettingsView.swift.
// Members are internal so the rest of SettingsPageContent reaches them.

import SwiftUI
import StrandCore
#if os(macOS)
import AppKit
#endif
#if os(iOS)
import UIKit
#endif
import UniformTypeIdentifiers
import PhotosUI
import StrandDesign
import StrandAnalytics
import WhoopStore
import StrandTraining
import WhoopProtocol

extension SettingsPageContent {
    // MARK: - Training › Guided training

    /// Live Sessions (beta) — the silent-guardian in-workout coach. Default ON; off removes the Start
    /// control on Today, in Coach and in More (same key all three read, `LiveSessionPrefs.betaKey`).
    /// It sat at the bottom of Advanced as an experiment although it is on for everyone; the 2026-10
    /// reorganisation put it with Training, beside the workout suggestions.
    var guidedTrainingCard: some View {
        SettingsSection(
            icon: "shield.lefthalf.filled",
            title: "Around a workout",
            blurb: "Optional help around a workout.",
            forgeBlurbHidden: true
        ) {
            SettingsRowStack(spacing: NoopMetrics.rowSpacing) {
                SettingsSwitch(icon: SettingsIcon("shield.lefthalf.filled", hue: .green), title: "Guided training",
                               info: Text("Shows a start button on Today, in Coach and in More. During the session the strap only buzzes when you leave your heart-rate range. Beta."),
                               caption: Text("The strap buzzes when you leave your heart-rate range."), isOn: $liveSessionsBeta)

                rowDivider

                SettingsSwitch(icon: SettingsIcon("figure.walk.motion"), title: "Detect activities",
                               info: Text("After a sync, Forge looks for walks and for stretches of raised heart rate and asks what they were. Nothing is saved until you answer. Times that already have a workout are skipped. Beta."),
                               caption: Text("Asks after a sync what you were doing. Nothing is saved until you answer."), isOn: $autoDetectWorkoutsEnabled)
                    .onChangeCompat(of: autoDetectWorkoutsEnabled) { on in
                        guard on else { return }
                        ActivitySuggestionNotifier.requestAuthorization()
                        Task { await model.repo.refreshActivitySuggestions(hrMax: profile.maxHeartRate.wholeBpm) }
                    }
                if autoDetectWorkoutsEnabled {
                    let noSteps = selectedWhoopModelRaw == WhoopModel.whoop4.rawValue
                    SettingsSwitch(icon: SettingsIcon("figure.walk", hue: .teal), title: "Detect walks",
                                   caption: noSteps ? Text("This strap does not count steps.") : Text("Asks about walks as well."),
                                   isOn: noSteps ? .constant(false) : $activityWalks)
                        .disabled(noSteps)
                    FormRow(icon: SettingsIcon("questionmark.circle.fill", hue: .indigo), label: "How often to ask") {
                        Picker("How often to ask", selection: $activityLevelRaw) {
                            Text("Detect more").tag(ActivityCandidates.Level.more.rawValue)
                            Text("Balanced").tag(ActivityCandidates.Level.balanced.rawValue)
                            Text("Only clear ones").tag(ActivityCandidates.Level.onlyClear.rawValue)
                        }
                        .labelsHidden().pickerStyle(.menu).settingsMenuTint(classic: StrandPalette.accent)
                    }
                    SettingsSwitch(icon: SettingsIcon("bell.fill", hue: .red), title: "Notify me",
                                   caption: Text("At most two a day, never at night."), isOn: $activityNotifications)
                }

                rowDivider

                // The donation page. Named for what it does for the wearer, not for the data it moves,
                // and reached from the sport settings because that is where the ticks apply.
                NavigationLink {
                    RawDonationView()
                } label: {
                    SettingsLinkLabel(icon: SettingsIcon("graduationcap.fill"), title: Text("Help teach the app"),
                                      caption: Text("Send short recordings of how you move, so Forge learns to recognise sports. Off until you tick a sport."))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Today & Trends

    /// Optional cards on Today. Hydration gates the water-log card and its detail screen (plus Apple
    /// Health water imports on iOS); the journal switch gates the whole journal card (#627), not only a
    /// reminder, which the old "Journal reminder" name suggested.
    var todayCardsCard: some View {
        SettingsSection(
            icon: "square.grid.2x2",
            title: "Cards on Today",
            blurb: "Optional cards. Everything stays on \(Platform.deviceNounPhrase).",
            forgeBlurbHidden: true
        ) {
            SettingsRowStack(spacing: NoopMetrics.rowSpacing) {
                SettingsSwitch(icon: SettingsIcon("drop.fill", hue: .cyan), title: "Water", info: waterInfo,
                               caption: Text("A water log with a daily goal that grows with your effort."), isOn: $hydrationEnabled)
                    .accessibilityHint("Adds a water-log card to your dashboard")

                rowDivider

                SettingsSwitch(icon: SettingsIcon("book.closed.fill"), title: "Journal card",
                               caption: Text("Shows your last 7 journal days and reminds you when today is still missing."),
                               isOn: $journalReminderEnabled)

                rowDivider

                // The reminders have their one place with every other notice.
                #if os(iOS)
                SettingsNavRow(icon: (symbol: "bell.badge.fill", id: "notifications"), hue: .red, title: "Journal reminders", page: .notifications)
                #else
                JournalReminderRow()
                #endif
            }
        }
    }

    private var waterInfo: Text? {
        #if os(iOS)
        Text("Also reads water from Apple Health when allowed; drinks logged in Forge are not written back.")
        #else
        nil
        #endif
    }

    /// Which dashboard Today shows, and its layout. Moved out of Appearance's "Experimental" corner.
    var todayLayoutCard: some View {
        SettingsSection(
            icon: "rectangle.3.group",
            title: "Dashboard",
            blurb: "Every style reads the same data. Switch back any time."
        ) {
            SettingsRowStack(spacing: NoopMetrics.rowSpacing) {
                // macOS only since 2026-11-20. These four are the Today screens the iPhone left behind
                // when the redesign became the only one; the Mac has no redesign, so there they are still
                // the choice, and the picker stays where it has always been.
                #if os(macOS)
                FormRow(icon: SettingsIcon("square.grid.2x2.fill"), label: "Dashboard style") {
                    Picker("Dashboard style", selection: $todayDashboardStyleRaw) {
                        ForEach(TodayDashboardStyle.allCases) { style in
                            Text(style.label).tag(style.rawValue)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .appleInspiredTint("settings.controls")
                    .accessibilityLabel("Dashboard style")
                }
                #endif

                if TodayDashboardStyle.resolve(todayDashboardStyleRaw) == .trends {
                    trendsSlotPickers
                }

                // Show the selected layout's independent preferences only: turning on an extra for Trends
                // must never silently add it to Overview (or vice versa).
                if let dashboard = dashboardExtraSectionsStyle {
                    rowDivider
                    SettingsNavRow(icon: (symbol: "slider.horizontal.3", id: "dashboardEditor"),
                                   title: "Arrange dashboard",
                                   route: .dashboard(dashboard))
                }
            }
        }
    }
}
