import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore
#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

/// On the Storage page: the old file a rebuild set aside, which can be as large as the data itself, with a way to
/// save it elsewhere and to delete it. The page draws it only when there is such a file. The core says what counts as one and what may
/// be deleted (`StoreRescue.keptFiles`); Android draws the same card (`KeptFilesSection`).
struct SettingsKeptFiles: View {
    @Binding var files: [KeptStoreFile]
    @State private var copying: String?
    @State private var deleting = false
    /// Kept while the alert fades out, so its words stay.
    @State private var toDelete: KeptStoreFile?
    @State private var problem = ""
    @State private var failed = false

    var body: some View {
        card
        .alert("Delete the old data file?", isPresented: $deleting, presenting: toDelete) { file in
            Button("Delete", role: .destructive) { delete(file) }
            Button("Cancel", role: .cancel) {}
        } message: { file in
            Text("This frees \(StorageView.format(file.bytes)). Entries that did not come over are then gone for good. This cannot be undone.")
        }
        .alert("That did not work", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: problem)
        }
    }

    @ViewBuilder private var card: some View {
        if NoopVisualStyle.skin == .forge {
            SettingsSubGroup(title: "Old data file") { rows }
        } else {
            StrandCard {
                VStack(alignment: .leading, spacing: NoopMetrics.cardInnerSpacing) {
                    Text("Old data file")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    rows
                }
            }
        }
    }

    @ViewBuilder private var rows: some View {
        Text("Forge set this file aside when it rebuilt your data. It may hold entries that did not come over. Forge no longer uses it.")
            .font(StrandFont.subhead)
            .foregroundStyle(StrandPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        ForEach(files) { file in
            Divider().overlay(StrandPalette.hairline)
            HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space3) {
                Text("Set aside on \(Self.day(file.keptAt))")
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textPrimary)
                Spacer(minLength: NoopMetrics.space2)
                Text(verbatim: StorageView.format(file.bytes))
                    .font(StrandFont.bodyNumber)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
            .accessibilityElement(children: .combine)
            Button { saveCopy(file) } label: {
                HStack(spacing: NoopMetrics.space2) {
                    if copying == file.name { ProgressView().controlSize(.small) }
                    Text("Save a copy")
                }
            }
            .buttonStyle(NoopButtonStyle(.secondary, fullWidth: true))
            .disabled(copying != nil)
            Button("Delete") {
                toDelete = file
                deleting = true
            }
            .buttonStyle(NoopButtonStyle(.destructive, fullWidth: true))
            .disabled(copying != nil)
        }
    }

    private static func day(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(AppLanguage.activeLocale))
    }

    static func read() async -> [KeptStoreFile] {
        guard let path = try? StorePaths.defaultDatabasePath() else { return [] }
        return await Task.detached { StoreRescue.keptFiles(path: path) }.value
    }

    private func saveCopy(_ file: KeptStoreFile) {
        guard copying == nil, let path = try? StorePaths.defaultDatabasePath(),
              let kept = StoreRescue.keptFile(named: file.name, path: path) else { return }
        copying = file.name
        Task { @MainActor in
            if let message = await StoreCopySaver.save(storeAt: kept) { say(message) }
            copying = nil
        }
    }

    private func delete(_ file: KeptStoreFile) {
        Task { @MainActor in
            do {
                let path = try StorePaths.defaultDatabasePath()
                try await Task.detached { try StoreRescue.deleteKept(named: file.name, path: path) }.value
            } catch {
                say(String(localized: "The file could not be deleted. Try again later."))
            }
            files = await Self.read()
        }
    }

    private func say(_ message: String) {
        problem = message
        failed = true
    }
}

/// Writes a store's files as one ZIP to a place the wearer picks.
@MainActor
enum StoreCopySaver {
    /// The sentence to show when it failed; nil when it is saved or the wearer cancelled.
    static func save(storeAt path: String) async -> String? {
        let folder = FileManager.default.temporaryDirectory
        let file = folder.appendingPathComponent(StoreFileCopy.fileName())
        defer { try? FileManager.default.removeItem(at: file) }
        do {
            try await Task.detached { try StoreFileCopy.write(storeAt: path, to: file) }.value
            #if os(macOS)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.zip]
            panel.nameFieldStringValue = file.lastPathComponent
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let dest = panel.url else { return nil }
            if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
            try FileManager.default.copyItem(at: file, to: dest)
            #else
            _ = await DocumentPicker.export(file)
            #endif
            return nil
        } catch {
            return BackupProblemText.say(BackupProblemText.code(writing: error), restoring: false)
        }
    }
}
