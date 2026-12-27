import SwiftUI
import StrandDesign
import StrandCore

// Analysis migration required: no. A page that writes stored rows into files; no stored or derived value changes.

/// "Export everything" (decision 4 of 2026-12-17), reached from Your data and from Backup: everything NOOP holds as
/// files a person can open (`FullExport` over the core's `ReadableExport`), with the raw strap data as an option
/// that says what it adds before anyone waits for it. The Android twin is `ExportEverythingPage`.
struct ExportEverythingView: View {
    @EnvironmentObject private var repo: Repository

    @State private var includeRaw = false
    /// Asked for every export and never kept: this file is often made to be passed on.
    @State private var includeSober = false
    @State private var includeMedications = false
    @State private var estimate: ReadableExport.RawEstimate?
    @State private var estimating = true
    @State private var running = false
    @State private var done = 0
    @State private var total = 0
    @State private var resultTitle = ""
    @State private var resultMessage = ""
    @State private var showResult = false

    var body: some View {
        ScreenScaffold(title: "Export everything",
                       subtitle: "Everything Forge holds, as files you can open in a spreadsheet or a text editor.") {
            VStack(alignment: .leading, spacing: NoopMetrics.sectionGap) {
                SettingsSubGroup(
                    title: "What goes in",
                    note: Text("A README in the file says what each table holds and in which units.")
                ) {
                    Text("Your days and scores, sleep with its stages, workouts, heart rate by the hour, weight, food, journal, goals, lab values, what came from Apple Health and your coach conversations. One file per kind, packed in one ZIP.")
                        .foregroundStyle(StrandPalette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                SettingsSubGroup(title: "Raw strap data") {
                    SettingsSubToggle(title: "Include raw strap data", hint: Text(rawHint), isOn: $includeRaw)
                        .disabled(running)
                }
                SettingsSubGroup(title: "Only if you want", note: Text("Both start off each time you open this page.")) {
                    SettingsSubToggle(title: "Include the sober counter",
                                      hint: Text("What you count, your stretches, urges and relapses."), isOn: $includeSober)
                        .disabled(running)
                    SettingsSubToggle(title: "Include medications",
                                      hint: Text("Your medication list and what you ticked."), isOn: $includeMedications)
                        .disabled(running)
                }
                VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                    NoopButton(running ? "Working…" : "Export everything", systemImage: "square.and.arrow.up",
                               kind: .primary, fullWidth: true) { export() }
                        .disabled(running)
                    if running, total > 0 {
                        ProgressView(value: Double(done), total: Double(total))
                            .tint(StrandPalette.accent)
                        Text("Writing file \(min(done + 1, total)) of \(total)")
                            .settingsCaption()
                            .monospacedDigit()
                    }
                    Text("This export is for reading and for keeping. To move Forge to another \(Platform.deviceNoun), use a backup instead.")
                        .settingsCaption()
                }
            }
        }
        .task { await loadEstimate() }
        .alert(resultTitle, isPresented: $showResult) {
            Button("OK", role: .cancel) {}
        } message: { Text(resultMessage) }
    }

    private var rawHint: String {
        if estimating { return String(localized: "Every single reading the strap sent. Working out the size…") }
        guard let estimate, estimate.rows > 0 else {
            return String(localized: "Every single reading the strap sent. There is none on this device yet.")
        }
        let size = ByteCountFormatter.string(fromByteCount: max(estimate.zippedBytes, 1), countStyle: .file)
        return String(localized: "Every single reading the strap sent. Adds about \(size) to the file, more to write.")
    }

    private func loadEstimate() async {
        estimating = true
        estimate = await FullExport.rawEstimate(repo: repo)
        estimating = false
    }

    private func export() {
        running = true
        done = 0
        total = 0
        let raw = includeRaw, sober = includeSober, medications = includeMedications
        Task {
            let result = await FullExport.run(repo: repo, includeRaw: raw, includeSober: sober, includeMedications: medications) { finished, all in
                Task { @MainActor in
                    done = finished
                    total = all
                }
            }
            running = false
            switch result {
            case .exported(let url):
                resultTitle = String(localized: "Exported")
                resultMessage = String(localized: "Saved \(url.lastPathComponent). Open the README in it to see what each file holds.")
                showResult = true
            case .cancelled:
                break
            case .failure(let message):
                resultTitle = String(localized: "Export problem")
                resultMessage = message
                showResult = true
            }
        }
    }
}
