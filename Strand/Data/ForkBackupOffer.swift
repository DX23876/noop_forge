import StrandCore
import StrandDesign
import StrandImport
import SwiftUI
import WhoopStore

/// The one place a backup file is chosen recognises a backup made in Aura (`BackupResult.addable`) and asks here
/// whether to add what is missing (owner 2026-12-31). Nothing is replaced, so no safety copy and no restart belong to it.
/// Android: `ForkBackupOffer.kt`.
private struct ForkBackupOffer: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @Binding var file: URL?
    @State private var asked: URL?
    @State private var asking = false
    /// Held by the caller, so that a page around this one can wait with it.
    @Binding var adding: Bool
    @State private var outcome = ""
    @State private var told = false

    func body(content: Content) -> some View {
        content
            .disabled(adding)
            .overlay {
                if adding {
                    ProgressView { Text("Importing…").font(StrandFont.subhead) }
                        .padding(NoopMetrics.space4)
                        .background(RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous).fill(StrandPalette.surfaceRaised))
                }
            }
            .onChangeCompat(of: file) { picked in
                guard let picked else { return }
                asked = picked
                asking = true
                file = nil
            }
            .alert("Add your Aura backup?", isPresented: $asking) {
                Button("Add") { if let asked { add(asked) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Forge adds what it doesn't have yet: strap readings, nights, workouts, food, weight, journal and more. Your data stays. Only nights you corrected in Aura replace nights here that you never corrected.")
            }
            .alert("Aura backup", isPresented: $told) {
                Button("OK", role: .cancel) {}
            } message: { Text(verbatim: outcome) }
    }

    private func add(_ url: URL) {
        adding = true
        Task {
            outcome = await ForkBackupAdding.run(url, repo: model.repo) { line in
                model.live.append(log: "[\(AppModel.logTimeFormatter.string(from: Date()))] Import \(line)")
            }
            adding = false
            told = true
        }
    }
}

extension View {
    /// Asks what to do with a backup of Aura as soon as `file` holds one.
    /// `adding` is true while the backup is read, for a page that must not be left meanwhile.
    func offersForkBackup(_ file: Binding<URL?>, adding: Binding<Bool>) -> some View {
        modifier(ForkBackupOffer(file: file, adding: adding))
    }
}

@MainActor
enum ForkBackupAdding {
    /// Adds the backup to the store and answers with what to tell the wearer, also when it failed. Its days with new
    /// readings are scored by the pass that also scores filled-in older strap days (`OlderStrapRecordsModel`).
    static func run(_ url: URL, repo: Repository, log: (String) -> Void) async -> String {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            guard let store = await repo.storeHandle() else {
                throw ImportFailure(problem: .storeUnavailable, technical: "store not open")
            }
            let defaults = UserDefaults.standard
            let report = try await ForkBackupFile.add(
                url, to: store,
                deletedNights: defaults.stringArray(forKey: Repository.dismissedSleepDefaultsKey) ?? [],
                deletedWorkouts: defaults.stringArray(forKey: WorkoutSource.dismissedDefaultsKey) ?? [])
            await repo.refresh()
            FinishSetup.markDone(.importData)
            log(ImportReportText.log(report))
            return ImportReportText.forkBackup(report)
        } catch {
            let failure = ImportFailure(error, file: url)
            log("\(ImportProblemText.Source.forkBackup.rawValue) failed: \(failure.problem.rawValue) (\(failure.technical))")
            return ImportProblemText.message(failure.problem, .forkBackup)
        }
    }
}
