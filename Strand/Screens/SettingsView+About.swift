// The About card of Settings and the iPhone diagnostics rows, split out of SettingsView.swift.
// Members are internal so the page in SettingsView.swift reaches them.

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
    // MARK: - About

    /// The real marketing version straight from the bundle (CFBundleShortVersionString, set from
    /// project.yml MARKETING_VERSION), so the About pill can never go stale the way a hand-edited
    /// Swift constant can. Mirrors how Android's pill reads BuildConfig.VERSION_NAME. Falls back to
    /// the hand-maintained changelog version only if the Info.plist key is somehow missing.
    var bundleVersionString: String { UpdateWatch.installedVersion }

    var aboutCard: some View {
        SettingsSection(
            icon: "info.circle.fill",
            title: "About",
            blurb: "NOOP: all your data, none of the cloud."
        ) {
            VStack(alignment: .leading, spacing: 16) {
                // The app's own name, as the onboarding and the home screen give it (design review 2026-11-28).
                // Name and version on one line, What's new beside them when it fits, under them when not: the
                // longer name cut the button to "Was i…" on a phone.
                let name = HStack(spacing: 10) {
                    Text("NOOP Forge")
                        .font(StrandFont.title2)
                        .foregroundStyle(StrandPalette.textPrimary)
                        .lineLimit(1)
                        .fixedSize()
                    StatePill("v\(bundleVersionString)", tone: .neutral, showsDot: false)
                }
                let whatsNew = NoopButton("What's new", systemImage: "sparkles", kind: .secondary) {
                    presentedSheet = .whatsNew
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        name
                        Spacer(minLength: 8)
                        whatsNew.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        name
                        whatsNew
                    }
                }

                // Which BUILD this is (#47). The pill above is the release train, which every testing
                // build of a version shares; this is the commit and the date the testing build was made
                // from, so a screenshot of this row and a strap log from the same install agree. Only
                // shown when the build was stamped — see LiveState.buildStamp.
                // The stamp alone, with no label: it is an identifier to read back to us, it sits
                // directly under the version it belongs to, and a word in front of it would be one more
                // string in every catalogue. Only stamped builds show the row at all, which every CI
                // build is; one built from a working copy has nothing honest to put here.
                if let stamp = LiveState.buildStamp {
                    Text(verbatim: stamp)
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textTertiary)
                        .textSelection(.enabled)
                }

                // Third-party licence acknowledgements, moved here from an inline link on the
                // Muscle Map screen so every credited source lives in one place.
                Button {
                    presentedSheet = .acknowledgements
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .appleInspiredMenuIcon("intelligence")
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Acknowledgements")
                                .font(SettingsRowFont.title)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text("Third-party content NOOP uses under its own licence.")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(StrandPalette.textTertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(LiquidPressStyle())
                .accessibilityLabel("Acknowledgements")

                // What was checked against a sleep lab and what was not (wave 2, "How accurate is Forge?").
                Button {
                    presentedSheet = .accuracy
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.seal")
                            .appleInspiredMenuIcon("intelligence")
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("How accurate is Forge?")
                                .font(SettingsRowFont.title)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text("What was checked in a sleep lab and what was not.")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(StrandPalette.textTertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(LiquidPressStyle())

                // Check for updates — a single, user-initiated read of GitHub's public releases API.
                // No background polling, no auto-update; sends nothing about you, just reads the version.
                VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                    HStack(spacing: NoopMetrics.space2 + 2) {
                        Button {
                            // Compare the ACTUAL installed bundle version against GitHub's latest, not the
                            // hand-maintained AppChangelog.currentVersion (which drifts stale and told v7
                            // users they were behind, #697-adjacent). Mirrors Android's BuildConfig check.
                            updateChecker.check(currentVersion: bundleVersionString)
                        } label: {
                            if updateChecker.state == .checking {
                                HStack(spacing: NoopMetrics.space1 + 2) {
                                    ProgressView().controlSize(.small)
                                    Text("Checking…")
                                }
                            } else {
                                Label("Check for updates", systemImage: "arrow.triangle.2.circlepath")
                            }
                        }
                        .buttonStyle(NoopButtonStyle(.secondary))
                        .disabled(updateChecker.state == .checking)

                        if case .upToDate(let v) = updateChecker.state {
                            Text("You're on the latest (\(v)).")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textSecondary)
                        } else if case .failed = updateChecker.state {
                            Text("Couldn't check. Try again.")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.statusWarningForeground)
                        }
                        Spacer()
                    }

                    // #1659: the automatic half. iOS cannot auto-update a sideloaded build at all — no API
                    // lets an app install or re-sign an .ipa — so noticing and saying so is the whole of
                    // what is possible. ON by default, because a sideloaded app has no store to tell the
                    // user anything and a setting nobody finds is the feature not existing; switching it
                    // off here stops the request entirely. See UpdateAvailability.defaultEnabled.
                    Toggle(isOn: $autoCheckUpdates) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Check automatically")
                                .font(SettingsRowFont.value)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text("Once a day, NOOP asks GitHub for the latest version number and puts a note in your Inbox if there's a newer one. Nothing about you is sent, and it never installs anything.")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textSecondary)
                        }
                    }
                    .tint(StrandPalette.accent)

                    // Update available: show what's new, with a download straight to the release.
                    if case .available(let v, let url, let notes) = updateChecker.state {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Version \(v) is available")
                                    .font(SettingsRowFont.value)
                                    .foregroundStyle(StrandPalette.textPrimary)
                                Spacer()
                                UpdateDownloadButton(url: url)
                            }
                            if !notes.isEmpty {
                                ScrollView {
                                    Text(notes)
                                        .font(StrandFont.footnote)
                                        .foregroundStyle(StrandPalette.textSecondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                #if os(iOS)
                                // #697/#horizontal-swipe parity, see ScreenScaffold.
                                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                                #endif
                                .frame(maxHeight: 150)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(StrandPalette.surfaceInset,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(StrandPalette.accent.opacity(0.3), lineWidth: 1)
                        )
                    }

                    Text("Checks the project's home (GitHub) for the latest version when you tap. Nothing else is sent.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                }

                // Project home — NOOP's code, releases, issues and wiki live on GitHub.
                Link(destination: ProjectLinks.repository) {
                    HStack(spacing: 10) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right")
                            .appleInspiredMenuIcon("settings.about")
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Project home & source")
                                .font(SettingsRowFont.title)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text("GitHub: code, releases, issues and the wiki.")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(StrandPalette.textTertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Project home and source code on GitHub")

                // Optional donation link (Ko-fi). A plain browser link: no card, no prompt, no request.
                Link(destination: ProjectLinks.support) {
                    HStack(spacing: 10) {
                        Image(systemName: "cup.and.saucer.fill")
                            .appleInspiredMenuIcon("settings.about")
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Support the project")
                                .font(SettingsRowFont.title)
                                .foregroundStyle(StrandPalette.textPrimary)
                            Text("Optional: buy a coffee on Ko-fi. NOOP stays free either way.")
                                .font(StrandFont.footnote)
                                .foregroundStyle(StrandPalette.textTertiary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(StrandPalette.textTertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("Support the project on Ko-fi")

                Text("A standalone companion for your WHOOP. Everything stays on this device: your history, your live stream, your numbers. Nothing is uploaded. NOOP is an independent, experimental project, not the WHOOP app.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                // Medical disclaimer
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(StrandPalette.statusWarningForeground)
                        .font(.system(size: 13))
                        .accessibilityHidden(true)
                    Text("NOOP is not a medical device. It is for informational and personal-insight purposes only and is not intended to diagnose, treat, cure or prevent any condition. Talk to a clinician for medical advice.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(StrandPalette.surfaceInset,
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(StrandPalette.statusWarning.opacity(0.25), lineWidth: 1)
                )

                rowDivider

                VStack(alignment: .leading, spacing: 6) {
                    Text("Built on").strandOverline()
                    attribution(repo: "johnmiddleton12/my-whoop", note: String(localized: "WHOOP 4.0 protocol"))
                    attribution(repo: "b-nnett/goose", note: String(localized: "WHOOP 5.0 protocol"))
                }

                Text("Open-source BLE reverse-engineering work. Thank you.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }

    func attribution(repo: String, note: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(StrandPalette.textTertiary)
                .accessibilityHidden(true)
            Text(repo)
                .font(StrandFont.mono(12))
                .foregroundStyle(StrandPalette.textPrimary)
            Text("· \(note)")
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textTertiary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - iOS reality & diagnostics (iOS-only)

    #if os(iOS)
    /// A tappable row (mirroring "How your scores work") that opens the environment-diagnostics sheet.
    var iosDiagnosticsRow: some View {
        Button {
            presentedSheet = .diagnostics
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "stethoscope")
                    .appleInspiredMenuIcon("testCentre")
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Diagnostics")
                        .font(SettingsRowFont.title)
                        .foregroundStyle(StrandPalette.textPrimary)
                    Text("Device, iOS build, Data Protection and sideload status, for bug reports.")
                        .font(StrandFont.footnote)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(StrandPalette.textTertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(LiquidPressStyle())
        .accessibilityLabel("Diagnostics")
    }

    /// Calm, honest "what to expect running NOOP on iPhone" callout — sideloading reality, re-sign
    /// cadence, the unlock-after-reboot (#222) note, background-BLE limits, and beta-iOS caveat. Surfaces
    /// the live sideload-cert expiry when we can read it, with a gentle warning under ~3 days.
    var iphoneExpectations: some View {
        let diag = IOSDiagnostics.capture()
        let expiry = diag.expiryDaysRemaining()
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "iphone.gen3")
                    .appleInspiredMenuIcon("deviceSetup")
                    .accessibilityHidden(true)
                Text("Using NOOP on iPhone")
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(StrandPalette.textPrimary)
            }

            ForEach(iphoneExpectationTexts, id: \.self) { iphoneExpectationLine($0) }

            if let days = expiry {
                let warning = days <= 3
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: warning ? "exclamationmark.triangle.fill" : "clock.badge.checkmark")
                        .font(.system(size: 13))
                        .foregroundStyle(warning ? StrandPalette.statusWarningForeground : StrandPalette.textTertiary)
                        .accessibilityHidden(true)
                    Text(expiryMessage(days))
                        .font(StrandFont.footnote)
                        .foregroundStyle(warning ? StrandPalette.statusWarningForeground : StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(StrandPalette.surfaceInset,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(StrandPalette.hairline, lineWidth: 1)
        )
    }

    var iphoneExpectationTexts: [String] {
        [
            String(localized: "This is a sideloaded build, installed outside the App Store. It needs re-signing periodically: roughly every 7 days on a free Apple ID, about a year on a paid developer account."),
            String(localized: "After your iPhone reboots, unlock it once. Until you do, iOS keeps NOOP's files locked (Data Protection), so new history can't be written or synced."),
            String(localized: "Background Bluetooth has OS limits: iOS may pause NOOP when it's not in the foreground, so keep it open while syncing a fresh strap."),
            String(localized: "On a beta version of iOS, things can break that work on the release build."),
        ]
    }

    var iphoneExpectationParagraphs: String { iphoneExpectationTexts.joined(separator: "\n\n") }

    /// The new design's rows: the report, the expectations behind their info symbol and, when it can be
    /// read, when the signature runs out. That date stays in sight.
    @ViewBuilder
    var iphoneForgeRows: some View {
        Button { presentedSheet = .diagnostics } label: {
            SettingsLinkLabel(icon: SettingsIcon("stethoscope"), title: Text("Diagnostics"),
                              info: Text("Device, iOS build, Data Protection and sideload status, for bug reports."))
        }
        .buttonStyle(.plain)
        SettingsRowLabel(icon: SettingsIcon("iphone"), title: Text("Using NOOP on iPhone"),
                         info: Text(verbatim: iphoneExpectationParagraphs))
        if let days = IOSDiagnostics.capture().expiryDaysRemaining() {
            Text(expiryMessage(days))
                .font(StrandFont.footnote)
                .foregroundStyle(days <= 3 ? StrandPalette.statusWarningForeground : StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    func expiryMessage(_ days: Int) -> String {
        if days < 0 {
            let expired = -days
            return expired == 1
                ? String(localized: "This sideloaded build expired 1 day ago. Re-sign it to keep it running.")
                : String(localized: "This sideloaded build expired \(expired) days ago. Re-sign it to keep it running.")
        }
        return days == 1
            ? String(localized: "This sideloaded build expires in 1 day. Re-sign to keep it running.")
            : String(localized: "This sideloaded build expires in \(days) days. Re-sign to keep it running.")
    }

    func iphoneExpectationLine(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "circle.fill")
                .font(.system(size: 4))
                .foregroundStyle(StrandPalette.textTertiary)
                .padding(.top, 6)
                .accessibilityHidden(true)
            Text(text)
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    #endif
}
