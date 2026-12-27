import SwiftUI
import CoreText
import UniformTypeIdentifiers
import StrandCore
import StrandDesign

/// The font list of the theme editor (theme engine plan, decision 9): the three system faces, every bundled family
/// and the wearer's imported ones, each row drawn in its own face with a sample in the app language. Rows mark a font
/// that lacks letters the app language needs and one with digits of equal width (what figures need). A bundled family
/// is registered only when its row first appears, so the list opens at once. Imports go through a licence notice and
/// a review of what the file holds; imported families are removed by swiping. A removed family that is chosen gives way
/// to the system face, here and through `onRemoveFamily` wherever else the editor names it.
struct ThemeFontPicker: View {
    @Binding var selection: String
    /// Called with each family removed here, so the editor can let go of it in its other font roles.
    var onRemoveFamily: (String) -> Void = { _ in }

    @State private var query = ""
    @State private var imported: [String] = UserFontStore.families
    @State private var showsLicenceNotice = false
    @State private var showsImporter = false
    @State private var isPreparing = false
    @State private var isKeeping = false
    @State private var pending: PendingUserFont?
    @State private var errorMessage: String?
    /// The search field's keyboard, put away before a font is chosen, a dialog opens or the page is left.
    @FocusState private var searchFocused: Bool?

    private let language = ThemeFonts.uiLanguage

    var body: some View {
        List {
            // The search field is a row of the list rather than the system search bar: that bar sat over the last
            // footnote and, while active, took the first tap on the back button to close itself.
            Section { searchField }
            if !filtered(systemEntries).isEmpty {
                section(String(localized: "System fonts"), entries: filtered(systemEntries))
            }
            if !filtered(importedEntries).isEmpty {
                Section {
                    ForEach(filtered(importedEntries)) { row($0) }
                        .onDelete(perform: deleteImported)
                } header: {
                    Text("Your fonts")
                }
            }
            if !filtered(bundledEntries).isEmpty {
                section(String(localized: "Included fonts"), entries: filtered(bundledEntries))
            }
            moreFonts
        }
        .scrollDismissesKeyboard(.interactively)
        .dismissesKeyboardOnTap($searchFocused)
        .onDisappear { searchFocused = nil }
        .navigationTitle(Text("Font"))
        .alert(Text("Before you import a font"), isPresented: $showsLicenceNotice) {
            Button(String(localized: "Choose file")) { showsImporter = true }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text("Only import fonts you are allowed to use. You are responsible for the licence of every font you import. The file stays on this device.")
        }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.font], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            prepare(url)
        }
        .sheet(item: $pending, onDismiss: nil) { font in
            ThemeFontImportReview(font: font, language: language) { keep in
                finish(font, keep: keep)
            }
        }
        .alert(Text("Font not imported"), isPresented: Binding(get: { errorMessage != nil },
                                                              set: { if !$0 { errorMessage = nil } })) {
            Button(String(localized: "OK"), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Rows

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(String(localized: "Search fonts"), text: $query)
                .focused($searchFocused, equals: true)
                .submitLabel(.search)
                .onSubmit { searchFocused = nil }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear"))
            }
        }
    }

    private func section(_ title: String, entries: [ThemeFontEntry]) -> some View {
        Section {
            ForEach(entries) { row($0) }
        } header: {
            Text(title)
        } footer: {
            // Said once under the first list; the rows then only carry the mark.
            if entries.first?.id == systemEntries.first?.id {
                Label(String(localized: "Digits of equal width, so figures stand still while they change"), systemImage: "number")
                    .labelStyle(.titleAndIcon)
            }
        }
    }

    private func row(_ entry: ThemeFontEntry) -> some View {
        ThemeFontRow(entry: entry, language: language,
                     isSelected: UserFontStore.familyKey(entry.id) == UserFontStore.familyKey(selection)) {
            searchFocused = nil
            selection = entry.id
        }
    }

    private var moreFonts: some View {
        Section {
            Button {
                searchFocused = nil
                showsLicenceNotice = true
            } label: {
                HStack {
                    Label(String(localized: "Import font"), systemImage: "square.and.arrow.down")
                    if isPreparing || isKeeping {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(isPreparing || isKeeping)
            if let google = URL(string: "https://fonts.google.com") {
                Link(destination: google) { Label { Text(verbatim: "Google Fonts") } icon: { Image(systemName: "safari") } }
            }
            if let fontshare = URL(string: "https://www.fontshare.com") {
                Link(destination: fontshare) { Label { Text(verbatim: "Fontshare") } icon: { Image(systemName: "safari") } }
            }
        } header: {
            Text("More fonts")
        } footer: {
            Text("These pages open in your browser. Download a .ttf or .otf file there, then import it here.")
        }
    }

    private func filtered(_ entries: [ThemeFontEntry]) -> [ThemeFontEntry] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return entries }
        return entries.filter { $0.title.localizedCaseInsensitiveContains(q) || $0.id.localizedCaseInsensitiveContains(q) }
    }

    // MARK: Entries

    private var systemEntries: [ThemeFontEntry] {
        [(ThemeFonts.systemFamily, Font.Design.default), (ThemeFonts.systemRoundedFamily, .rounded),
         (ThemeFonts.systemSerifFamily, .serif)].map { family, design in
            ThemeFontEntry(id: family, title: ThemeFontEntry.displayName(family), kind: .system(design),
                           missesLanguage: false, tabularFigures: true)
        }
    }

    private var bundledEntries: [ThemeFontEntry] {
        ThemeFonts.catalog.map { family in
            ThemeFontEntry(id: family.family, title: family.family, kind: .custom,
                           missesLanguage: !family.supports(language: language), tabularFigures: family.tabularFigures)
        }
    }

    private var importedEntries: [ThemeFontEntry] {
        let required = ThemeFontScript.required(forLanguage: language)
        return imported.map { family in
            let files = UserFontStore.fonts(ofFamily: family)
            let scripts = files.reduce(into: Set<ThemeFontScript>()) { $0.formUnion($1.scriptSet) }
            return ThemeFontEntry(id: family, title: family, kind: .custom,
                                  missesLanguage: !required.isSubset(of: scripts),
                                  tabularFigures: files.contains(where: \.tabularFigures))
        }
    }

    // MARK: Import

    private func prepare(_ url: URL) {
        isPreparing = true
        Task {
            let outcome: Result<PendingUserFont, UserFontImportError> = await Task.detached(priority: .userInitiated) {
                do { return .success(try UserFontStore.prepare(from: url)) } catch let error as UserFontImportError {
                    return .failure(error)
                } catch {
                    return .failure(.notSaved)
                }
            }.value
            isPreparing = false
            switch outcome {
            case .success(let font): pending = font
            case .failure(let error): errorMessage = error.errorDescription
            }
        }
    }

    private func finish(_ font: PendingUserFont, keep: Bool) {
        pending = nil
        guard keep else {
            UserFontStore.discard(font)
            return
        }
        isKeeping = true
        Task {
            // Moving and registering the file reads it: off the main thread, as `prepare` is.
            let outcome: Result<UserFont, UserFontImportError> = await Task.detached(priority: .userInitiated) {
                do { return .success(try UserFontStore.keep(font)) } catch let error as UserFontImportError {
                    return .failure(error)
                } catch {
                    return .failure(.notSaved)
                }
            }.value
            isKeeping = false
            switch outcome {
            case .success(let kept):
                imported = UserFontStore.families
                selection = kept.family
            case .failure(let error):
                errorMessage = error.errorDescription
            }
        }
    }

    private func deleteImported(at offsets: IndexSet) {
        let shown = filtered(importedEntries)
        for index in offsets where shown.indices.contains(index) {
            let family = shown[index].id
            UserFontStore.delete(family: family)
            if UserFontStore.familyKey(family) == UserFontStore.familyKey(selection) { selection = ThemeFonts.systemFamily }
            onRemoveFamily(family)
        }
        imported = UserFontStore.families
    }
}

/// One font in the picker.
struct ThemeFontEntry: Identifiable, Hashable {
    enum Kind: Hashable {
        case system(Font.Design)
        case custom
    }

    /// The family name a theme writes.
    let id: String
    let title: String
    let kind: Kind
    /// The font lacks letters the app language needs.
    let missesLanguage: Bool
    /// The file offers digits of equal width (`tnum`). A face whose plain digits are already equal (every
    /// monospaced one) is found when its row draws it (`ThemeFontRow`).
    let tabularFigures: Bool

    /// The name a family is shown by, in the list and in the editor: the system faces in words, any other as it is
    /// called.
    static func displayName(_ family: String) -> String {
        switch family {
        case ThemeFonts.systemFamily: return String(localized: "System")
        case ThemeFonts.systemRoundedFamily: return String(localized: "System rounded")
        case ThemeFonts.systemSerifFamily: return String(localized: "System serif")
        default: return family
        }
    }

    /// Whether the plain digits 0 to 9 of `family` (a registered family name) are all one width, read from the face
    /// itself. A monospaced face has them without the `tnum` feature, which is all the manifest records.
    static func digitsOfEqualWidth(_ family: String) -> Bool {
        let descriptor = CTFontDescriptorCreateWithAttributes([kCTFontFamilyNameAttribute as String: family] as CFDictionary)
        let font = CTFontCreateWithFontDescriptor(descriptor, 20, nil)
        guard (CTFontCopyFamilyName(font) as String).caseInsensitiveCompare(family) == .orderedSame else { return false }
        var characters = Array("0123456789".utf16)
        var glyphs = [CGGlyph](repeating: 0, count: characters.count)
        guard CTFontGetGlyphsForCharacters(font, &characters, &glyphs, characters.count) else { return false }
        var advances = [CGSize](repeating: .zero, count: glyphs.count)
        CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advances, glyphs.count)
        guard let first = advances.first?.width, first > 0 else { return false }
        return advances.allSatisfy { abs($0.width - first) < 0.01 }
    }
}

/// A picker row: the name, a sample drawn in the font and its markers. A custom family is resolved (and so
/// registered) off the main thread once the row appears; until then the sample draws in the system face.
private struct ThemeFontRow: View {
    let entry: ThemeFontEntry
    let language: String
    let isSelected: Bool
    let select: () -> Void

    @State private var drawnFamily: String?
    /// The drawn face's plain digits are all one width, read once it is registered.
    @State private var equalDigits = false

    private var showsEqualDigits: Bool { entry.tabularFigures || equalDigits }

    var body: some View {
        Button(action: select) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.title)
                        .font(ForgeFont.footnoteStrong)
                        .foregroundStyle(.secondary)
                    Text("Slept 7 h 42 min, resting pulse 58")
                        .font(sampleFont)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    markers
                }
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(ForgeFont.bodyStrong)
                        .foregroundStyle(.tint)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .task(id: entry.id) {
            guard entry.kind == .custom, drawnFamily == nil else { return }
            let family = entry.id
            let found = await Task.detached(priority: .userInitiated) { () -> (String?, Bool) in
                guard let drawn = ThemeFonts.resolvedFamily(family) else { return (nil, false) }
                return (drawn, ThemeFontEntry.digitsOfEqualWidth(drawn))
            }.value
            drawnFamily = found.0
            equalDigits = found.1
        }
    }

    private var sampleFont: Font {
        switch entry.kind {
        case .system(let design):
            return .system(.title3, design: design) // theme-ok: the sample shows this face, not the theme's
        case .custom:
            guard let drawnFamily else { return .system(.title3) } // theme-ok: placeholder until the face is registered
            return .custom(drawnFamily, size: 20, relativeTo: .title3) // theme-ok: the sample shows this face, not the theme's
        }
    }

    @ViewBuilder
    private var markers: some View {
        if entry.missesLanguage || showsEqualDigits {
            HStack(spacing: 10) {
                if entry.missesLanguage {
                    Label(String(localized: "Missing letters for \(languageName)"), systemImage: "exclamationmark.triangle")
                }
                if showsEqualDigits {
                    Image(systemName: "number").accessibilityLabel(Text("Digits of equal width"))
                }
            }
            .font(ForgeFont.caption)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
        }
    }

    private var languageName: String {
        Locale.current.localizedString(forLanguageCode: language) ?? language
    }
}

/// What an imported file holds, before it is kept: its name, weights, whether it is variable, its digits and the
/// letters the app language needs that it lacks.
private struct ThemeFontImportReview: View {
    let font: PendingUserFont
    let language: String
    let done: (Bool) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent(String(localized: "Name"), value: font.family)
                    if let style = font.info.styleName {
                        LabeledContent(String(localized: "Style"), value: style)
                    }
                    LabeledContent(String(localized: "Font weight"), value: weightText)
                    if font.info.variable {
                        Text("Variable font, every weight in one file")
                    }
                    if font.info.tabularFigures || font.info.fixedPitch {
                        Text("Digits of equal width")
                    }
                }
                Section {
                    let missing = font.missingCharacters(forLanguage: language)
                    if missing.isEmpty {
                        Label(String(localized: "Has every letter for \(languageName)"), systemImage: "checkmark.circle")
                    } else {
                        Label(String(localized: "Missing letters for \(languageName)"), systemImage: "exclamationmark.triangle")
                        ForEach(missing, id: \.script) { gap in
                            Text(gap.characters)
                                .font(ForgeFont.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("These letters will draw in the system font.")
                            .font(ForgeFont.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    Text("You are responsible for the licence of this font. It stays on this device.")
                        .font(ForgeFont.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(Text("Import this font?"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) { done(false) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Keep font")) { done(true) }
                }
            }
        }
        .interactiveDismissDisabled()
    }

    private var weightText: String {
        let low = font.info.weightMin, high = font.info.weightMax
        return low == high ? "\(low)" : String(localized: "\(low) to \(high)")
    }

    private var languageName: String {
        Locale.current.localizedString(forLanguageCode: language) ?? language
    }
}
