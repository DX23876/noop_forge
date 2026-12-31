#if os(iOS)
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import StrandCore
import StrandDesign

/// Settings › Appearance › Themes: every bundled theme and the wearer's own, each with its preview. A theme is chosen
/// by a tap; any theme can be exported or copied into the editor; a bundled one can be adjusted in place and put back; own themes are edited, renamed and deleted here, and
/// a theme file from Files is checked and imported.
struct SettingsThemeLibrary: View {
    @ObservedObject private var store = UserThemeStore.shared
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var selectedRaw = ThemeCatalog.fallbackId
    @State private var editing: ThemeEditorSession?
    @State private var showsImporter = false
    @State private var importCheck: ThemeCheck?
    @State private var exportFile: ThemeFileDocument?
    @State private var renaming: Theme?
    @State private var renameText = ""
    @State private var deleting: Theme?
    @State private var resetting: Theme?
    @State private var problem: String?
    @State private var isReading = false
    /// Shows "Saved" while what is left of the store's save notice runs (`UserThemeStore.saveNotice`).
    @State private var showsSaved = false

    var body: some View {
        ScreenScaffold(title: "Themes", subtitle: "Choose a theme, or make your own from any of them.") {
            VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
                SettingsListGroup(title: "Built in") {
                    ForEach(ThemeCatalog.all) { theme in row(ThemeStore.theme(id: theme.id) ?? theme, own: false) }
                }
                SettingsListGroup(title: "Your themes",
                                  note: store.themes.isEmpty
                                      ? Text("Your own themes appear here. Copy a theme to start one, or import a theme file.")
                                      : nil) {
                    ForEach(store.themes) { own in row(own.theme, own: true) }
                    Button { showsImporter = true } label: {
                        SettingsLinkLabel(icon: SettingsIcon("square.and.arrow.down"), title: Text("Import a theme"))
                    }
                    .buttonStyle(.plain)
                    .disabled(isReading)
                }
            }
        }
        // JSON files only, by type or by their `.json` name; the check still reads the bytes and refuses a JSON file
        // that is not a theme in words.
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: ThemeFileDocument.importTypes) { result in
            guard case .success(let url) = result else { return }
            isReading = true
            Task {
                let picked = await Task.detached(priority: .userInitiated) { Self.readPicked(url) }.value
                isReading = false
                switch picked {
                case .data(let data): importCheck = store.checkImport(data)
                case .tooLarge: importCheck = .failed(String(localized: "This file is too large to be a theme."))
                case .unreadable: importCheck = .failed(String(localized: "The file could not be opened."))
                }
            }
        }
        .fileExporter(isPresented: Binding(get: { exportFile != nil }, set: { if !$0 { exportFile = nil } }),
                      document: exportFile, contentType: .json,
                      defaultFilename: exportFile?.filename ?? ThemeFileDocument.filename(for: "")) { _ in exportFile = nil }
        .sheet(item: $editing) { session in
            SettingsThemeEditor(session: session) { store.noteSaved() }
        }
        .overlay(alignment: .bottom) {
            if showsSaved { savedBadge }
        }
        // The notice lives in the store, so it survives the shell being built again for the saved theme: this page
        // may be a new one by the time it runs, and then shows the rest of it.
        .task(id: store.saveNotice) {
            guard let notice = store.saveNotice else { return }
            let left = UserThemeStore.saveNoticeSeconds - Date().timeIntervalSince(notice.at)
            guard left > 0 else {
                showsSaved = false
                return
            }
            withAnimation(.easeOut(duration: 0.2)) { showsSaved = true }
            try? await Task.sleep(for: .seconds(left))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.3)) { showsSaved = false }
        }
        .sheet(isPresented: Binding(get: { importCheck != nil }, set: { if !$0 { importCheck = nil } })) {
            if let check = importCheck {
                ThemeIssuesSheet(title: "Import a theme", check: check, confirm: "Import", showsPreview: true) {
                    if let failure = store.store(check) { return failure }
                    importCheck = nil
                    return nil
                }
            }
        }
        .alert("Rename theme", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Save") {
                if let theme = renaming { problem = store.rename(theme.id, to: renameText) }
                renaming = nil
            }
        }
        .alert("Delete this theme?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { theme in
            Button("Delete", role: .destructive) {
                store.delete(theme.id)
                deleting = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("The theme is removed from this phone. Export it first if you want to keep a copy.")
        }
        .alert("Reset to the original?", isPresented: Binding(get: { resetting != nil }, set: { if !$0 { resetting = nil } }),
               presenting: resetting) { theme in
            Button("Reset", role: .destructive) {
                store.resetAdjustment(theme.id)
                resetting = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Your changes to this theme are removed.")
        }
        .alert("Something went wrong", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) { problem = nil }
        } message: {
            Text(verbatim: problem ?? "")
        }
    }

    /// The short confirmation after a save: a capsule near the bottom that never takes a tap.
    private var savedBadge: some View {
        Label("Saved", systemImage: "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(StrandPalette.textPrimary)
            .padding(.horizontal, NoopMetrics.space4)
            .padding(.vertical, NoopMetrics.space2)
            .background(.regularMaterial, in: Capsule())
            .padding(.bottom, NoopMetrics.space6)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .allowsHitTesting(false)
    }

    // MARK: Rows

    private func row(_ theme: Theme, own: Bool) -> some View {
        let selected = selectedRaw == theme.id
        return HStack(spacing: SettingsListMetrics.gap) {
            Button { store.select(theme.id) } label: {
                HStack(spacing: SettingsListMetrics.gap) {
                    TodayPreviewTile(theme: theme, height: 116, facts: .current())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: ForgeDesignPrefs.themeName(theme))
                            .font(.body)
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text(schemeLabel(theme.scheme))
                            .font(.footnote)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                    Spacer(minLength: 8)
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(StrandPalette.accent)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            menu(theme, own: own)
        }
    }

    private func menu(_ theme: Theme, own: Bool) -> some View {
        Menu {
            if own {
                Button { edit(theme) } label: { Label("Edit", systemImage: "slider.horizontal.3") }
            } else {
                Button { edit(theme) } label: { Label("Adjust", systemImage: "slider.horizontal.3") }
                if store.adjusted[theme.id] != nil {
                    Button(role: .destructive) { resetting = theme } label: {
                        Label("Reset to original", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            Button { duplicate(theme) } label: { Label("Duplicate and edit", systemImage: "plus.square.on.square") }
            if own {
                Button {
                    renameText = theme.name
                    renaming = theme
                } label: { Label("Rename", systemImage: "pencil") }
            }
            Button {
                do {
                    exportFile = ThemeFileDocument(data: try store.exportData(for: theme),
                                                   filename: ThemeFileDocument.filename(for: ForgeDesignPrefs.themeName(theme)))
                } catch {
                    problem = String(localized: "This theme could not be exported.")
                }
            } label: { Label("Export", systemImage: "square.and.arrow.up") }
            if own {
                Button(role: .destructive) { deleting = theme } label: { Label("Delete", systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.title3)
                .foregroundStyle(StrandPalette.textSecondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("More for \(ForgeDesignPrefs.themeName(theme))"))
    }

    private func schemeLabel(_ scheme: ThemeScheme) -> LocalizedStringKey {
        switch scheme {
        case .light: return "Always light"
        case .dark: return "Always dark"
        case .system: return "Light or dark, as your phone"
        }
    }

    // MARK: Actions

    private func edit(_ theme: Theme) {
        editing = ThemeEditorSession(source: store.fileObject(for: theme), theme: theme, isNew: false)
    }

    private func duplicate(_ theme: Theme) {
        let object = store.duplicate(theme)
        guard let copy = UserThemeFiles.decode(object) else {
            problem = String(localized: "This theme could not be copied.")
            return
        }
        editing = ThemeEditorSession(source: object, theme: copy, isNew: true)
    }

    /// A file picked in Files, as read.
    enum PickedFile: Sendable {
        case data(Data)
        case tooLarge
        case unreadable
    }

    /// The bytes of a file picked in Files, read inside its access window and off the main thread: its size is checked
    /// first, and at most one byte more than a theme may have is read, so a huge file is never loaded.
    nonisolated static func readPicked(_ url: URL) -> PickedFile {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        if let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > ThemeDocument.maxBytes {
            return .tooLarge
        }
        guard let handle = try? FileHandle(forReadingFrom: url) else { return .unreadable }
        defer { try? handle.close() }
        let data: Data
        do { data = try handle.read(upToCount: ThemeDocument.maxBytes + 1) ?? Data() } catch { return .unreadable }
        return data.count > ThemeDocument.maxBytes ? .tooLarge : .data(data)
    }
}

/// One theme in the editor: the file it starts from, the theme that file draws, and whether it is a new copy.
struct ThemeEditorSession: Identifiable {
    let id = UUID()
    let source: [String: Any]
    let theme: Theme
    let isNew: Bool
}

/// A theme file for the share sheet's "Save to Files" and the exporter.
struct ThemeFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    /// What the theme importer offers: JSON files, by their type or, for a file iOS types only by its name, by the
    /// `.json` ending.
    static var importTypes: [UTType] {
        var types: [UTType] = [.json]
        if let byName = UTType(filenameExtension: "json"), byName != .json { types.append(byName) }
        return types
    }

    /// The file name a theme is exported as: its name with the characters Files does not take removed, and `.json`
    /// at the end, so the importer knows the file again. The exporter does not add the ending by itself.
    static func filename(for name: String) -> String {
        let banned = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters).union(.newlines)
        var base = String(String.UnicodeScalarView(name.unicodeScalars.filter { !banned.contains($0) }))
            .trimmingCharacters(in: .whitespaces)
        while base.hasPrefix(".") { base.removeFirst() }
        base = String(base.prefix(60)).trimmingCharacters(in: .whitespaces)
        if base.lowercased().hasSuffix(".json") { base = String(base.dropLast(5)) }
        if base.isEmpty { base = String(localized: "My theme") }
        return base + ".json"
    }

    let data: Data
    let filename: String

    init(data: Data, filename: String) {
        self.data = data
        self.filename = filename
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        filename = configuration.file.filename ?? "theme"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let wrapper = FileWrapper(regularFileWithContents: data)
        wrapper.preferredFilename = filename
        return wrapper
    }
}

/// What the theme check found, in plain words: errors stop the step, warnings are listed and the wearer decides. An
/// import also shows the theme's name and its preview (`ThemeDraftPreview`) before it is added.
struct ThemeIssuesSheet: View {
    let title: LocalizedStringKey
    let check: ThemeCheck
    let confirm: LocalizedStringKey
    /// Whether the theme's name and preview lead the sheet (an import; the editor already shows its preview).
    var showsPreview = false
    /// Stores the theme; nil when it worked, else what went wrong, shown in this sheet.
    let onConfirm: () -> String?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            List {
                if showsPreview, let theme = check.theme {
                    Section {
                        LabeledContent {
                            Text(verbatim: ForgeDesignPrefs.themeName(theme))
                        } label: {
                            Text("Name")
                        }
                        .themedSheetRow()
                        ThemeDraftPreview(theme: theme.clamped(), dark: previewIsDark(theme))
                            .frame(maxWidth: .infinity)
                            .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                            .themedSheetRow()
                    }
                }
                if let failure {
                    Section {
                        issue(Text(verbatim: failure), symbol: "xmark.octagon.fill", tint: StrandPalette.statusCritical)
                            .themedSheetRow()
                    }
                }
                if !check.errors.isEmpty {
                    Section {
                        ForEach(check.errors, id: \.self) { issue(Text(verbatim: $0), symbol: "xmark.octagon.fill", tint: StrandPalette.statusCritical).themedSheetRow() }
                    } header: {
                        Text("This theme cannot be used")
                    }
                }
                if !check.warnings.isEmpty {
                    Section {
                        ForEach(check.warnings, id: \.self) { issue(Text(verbatim: $0), symbol: "exclamationmark.triangle.fill", tint: StrandPalette.statusWarningForeground).themedSheetRow() }
                    } header: {
                        Text("Worth a look")
                    }
                }
                if check.errors.isEmpty && check.warnings.isEmpty {
                    Text("Everything in this theme looks fine.")
                        .themedSheetRow()
                }
            }
            .themedSheetList()
            .navigationTitle(Text(title))
            // A large title under the buttons: inline between "Cancel" and "Import" it was cut off.
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(check.canStore ? LocalizedStringKey("Cancel") : LocalizedStringKey("Close")) { dismiss() }
                }
                if check.canStore {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(confirm) { failure = onConfirm() }
                    }
                }
            }
        }
        .presentationDetents(showsPreview && check.theme != nil ? [.large] : [.medium, .large])
    }

    /// The appearance the preview draws in: the one the theme forces, else the phone's.
    private func previewIsDark(_ theme: Theme) -> Bool {
        switch theme.scheme {
        case .dark: return true
        case .light: return false
        case .system: return colorScheme == .dark
        }
    }

    private func issue(_ text: Text, symbol: String, tint: Color) -> some View {
        Label { text } icon: { Image(systemName: symbol).foregroundStyle(tint) }
    }
}

private extension View {
    /// A sheet's list on the theme's sheet backdrop (`ForgeSheetBackdrop`) where the theme dresses the system
    /// controls (`ThemeControlChrome.dressesSystemControls`, Lumen and the wearer's own themes); the system's grouped
    /// grey everywhere else, exactly as before.
    @ViewBuilder
    func themedSheetList() -> some View {
        if ThemeControlChrome.dressesSystemControls() {
            scrollContentBackground(.hidden).background(ForgeSheetBackdrop())
        } else {
            self
        }
    }

    /// A row of such a list on the theme's card colour; the system's row colour where the list stays grey.
    @ViewBuilder
    func themedSheetRow() -> some View {
        if ThemeControlChrome.dressesSystemControls() {
            listRowBackground(ForgeColor.card)
        } else {
            self
        }
    }
}
#endif
