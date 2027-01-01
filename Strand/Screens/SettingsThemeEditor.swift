#if os(iOS)
import SwiftUI
import UIKit
import StrandCore
import StrandDesign

/// The editor for one of the wearer's own themes, or for a bundled one changed in place: name, light or dark, the colours (and one reset back to the theme's
/// own), the score rings' kind, colours and thickness, how charts and sleep stages are drawn, three fonts, corners, page margin, the
/// card style, section labels and the page glow, under a live preview of
/// the theme being edited (`ThemeDraftPreview`, Today, Sleep or Training). The preview draws the draft by itself, so
/// the app keeps its theme while the editor is open; Cancel throws the draft away and
/// leaves everything as it was. A theme that follows the phone is edited in both appearances, each with its own colours
/// (`other` holds the one not shown), and goes on following it. Save checks the theme (`UserThemeStore.check`), stores it and chooses it.
struct SettingsThemeEditor: View {
    let session: ThemeEditorSession
    /// Called once the theme was stored and chosen, just before the editor closes, so the page under it can
    /// confirm the save.
    let onSaved: () -> Void

    @ObservedObject private var store = UserThemeStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ThemeDraft
    @State private var original: ThemeDraft
    /// The appearance not shown, as it is now and as it was, for a theme that follows the phone; nil for one that is
    /// always light or dark.
    @State private var other: ThemeDraft?
    private let otherOriginal: ThemeDraft?
    /// Whether a theme that followed the phone still does. Off, it stays in the appearance shown.
    @State private var followsPhone: Bool
    /// The accent of each appearance (true: dark) as it was when the switch took it away, so the switch brings it back.
    @State private var keptAccent: [Bool: String] = [:]
    @State private var confirmsReset = false
    @State private var pendingCheck: ThemeCheck?
    @State private var confirmsDiscard = false
    /// What went wrong on a save without the issues sheet, shown in the editor.
    @State private var saveError: String?
    /// The theme the preview draws: the edited file, clamped as the store would register it. Built when the draft
    /// changes, not on every redraw.
    @State private var previewTheme: Theme
    /// Which page the preview shows.
    @State private var previewKind = ThemePreviewKind.today
    /// The name field's keyboard. Put away before anything else is opened (a colour, a font, a dialog), so the
    /// first tap after typing reaches what it was aimed at and a closing alert does not hand the keyboard back.
    @FocusState private var focused: Field?
    /// The wearer's own ring setting, which holds for a theme that names no ring.
    @AppStorage(ScoreRingStyle.storageKey) private var ringSetting = ScoreRingStyle.followsTheme

    private enum Field: Hashable { case name }

    init(session: ThemeEditorSession, onSaved: @escaping () -> Void = {}) {
        self.session = session
        self.onSaved = onSaved
        let prefersDark = UITraitCollection.current.userInterfaceStyle == .dark
        let start = ThemeDraft(theme: session.theme, prefersDark: prefersDark)
        let twin = session.theme.scheme == .system ? ThemeDraft(theme: session.theme, prefersDark: !prefersDark) : nil
        _draft = State(initialValue: start)
        _original = State(initialValue: start)
        _other = State(initialValue: twin)
        otherOriginal = twin
        _followsPhone = State(initialValue: twin != nil)
        _previewTheme = State(initialValue: session.theme.clamped())
    }

    /// The file as it would be saved now.
    private var editedObject: [String: Any] {
        var object = session.source
        if followsPhone, let other, let twin = other.dark == original.dark ? original : otherOriginal,
           let own = draft.dark == original.dark ? original : otherOriginal {
            ThemeDraft.apply([(draft, own), (other, twin)], to: &object)
        } else {
            let own = draft.dark == original.dark ? original : otherOriginal ?? original
            draft.apply(to: &object, from: own, fixesAppearance: otherOriginal != nil)
        }
        return object
    }

    /// The shown appearance as the editor opened with it.
    private var shownOriginal: ThemeDraft { opened(draft) }

    /// `side`'s appearance as the editor opened with it.
    private func opened(_ side: ThemeDraft) -> ThemeDraft { side.dark == original.dark ? original : otherOriginal ?? original }

    /// Whether the theme has its own accent belongs to both appearances; each keeps its own colour.
    private func withOwnAccent(_ on: Bool, _ side: ThemeDraft) -> ThemeDraft {
        guard on != (side.accent != nil) else { return side }
        var out = side
        if !on { keptAccent[side.dark] = side.accent }
        out.accent = on ? (keptAccent[side.dark] ?? opened(side).accent ?? "#17A2E6") : nil
        return out
    }

    /// Every colour of the shown appearance as the editor opened with it. The switches both appearances share go along.
    private func resetColours() {
        draft.resetColours(to: shownOriginal)
        other?.setOwnRings(draft.ringsAreOwn)
        other = other.map { withOwnAccent(draft.accent != nil, $0) }
    }

    private var isEdited: Bool {
        if let otherOriginal {
            if !followsPhone { return true }
            guard let other else { return false }
            return draft != shownOriginal || other.coloursDiffer(from: other.dark == original.dark ? original : otherOriginal)
        }
        return draft != original
    }

    private var hasChanges: Bool { session.isNew || isEdited }

    /// Whether a theme that ships is changed in place: it keeps its name and can be put back.
    private var isBuiltIn: Bool { ThemeStore.isBundled(session.theme.id) }

    /// Shows the other appearance of a theme that follows the phone; what belongs to neither goes along.
    private func show(dark: Bool) {
        guard dark != draft.dark else { return }
        guard var next = other else {
            draft.dark = dark
            return
        }
        next.takeShared(from: draft)
        other = draft
        draft = next
    }

    var body: some View {
        NavigationStack {
            // The preview takes its height from the editor's, so the page stays whole above the form on any phone.
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    previewArea(height: Self.previewHeight(proxy.size.height))
                        .padding(.horizontal, NoopMetrics.space4)
                        .padding(.top, NoopMetrics.space2)
                    ScrollView {
                        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
                            nameGroup
                            colourGroup
                            dataGroup
                            chartGroup
                            stageGroup
                            fontGroup
                            shapeGroup
                        }
                        .padding(.horizontal, NoopMetrics.space4)
                        .padding(.vertical, NoopMetrics.space4)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    // The rows fade out under the preview: a hard edge cut them through the middle of their words.
                    // At rest the first one stands below the fade, whole.
                    .mask {
                        VStack(spacing: 0) {
                            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)  // theme-ok: alpha mask, not a drawn colour
                                .frame(height: NoopMetrics.space4)
                            Rectangle().ignoresSafeArea(edges: .bottom)
                        }
                    }
                }
            }
            // The rows stay where they are while the keyboard comes and goes: the name field sits at the top, and a
            // page that moved under a finger as the keyboard closed swallowed that tap.
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .dismissesKeyboardOnTap($focused)
            .background(NoopVisualStyle.canvas.ignoresSafeArea())
            .onChange(of: draft) { _, _ in redrawPreview() }
            .onChange(of: followsPhone) { _, _ in redrawPreview() }
            .navigationTitle(Text(session.isNew ? LocalizedStringKey("New theme")
                                      : isBuiltIn ? LocalizedStringKey("Adjust theme") : LocalizedStringKey("Edit theme")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        focused = nil
                        if isEdited { confirmsDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        focused = nil
                        save()
                    }
                        .disabled(!hasChanges || draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Discard your changes?", isPresented: $confirmsDiscard) {
                Button("Discard changes", role: .destructive) { dismiss() }
                Button("Keep editing", role: .cancel) {}
            }
            .alert("Reset to the original?", isPresented: $confirmsReset) {
                Button("Reset", role: .destructive) {
                    dismiss()
                    store.resetAdjustment(session.theme.id)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your changes to this theme are removed.")
            }
            .sheet(isPresented: Binding(get: { pendingCheck != nil }, set: { if !$0 { pendingCheck = nil } })) {
                if let check = pendingCheck {
                    ThemeIssuesSheet(title: "Save theme", check: check, confirm: "Save anyway") { commit(check) }
                }
            }
            .alert("The theme was not saved", isPresented: Binding(get: { saveError != nil },
                                                                 set: { if !$0 { saveError = nil } })) {
                Button("OK", role: .cancel) { saveError = nil }
            } message: {
                Text(verbatim: saveError ?? "")
            }
        }
        .interactiveDismissDisabled(isEdited)
    }

    private func redrawPreview() {
        previewTheme = (UserThemeFiles.decode(editedObject) ?? session.theme).clamped()
    }

    // MARK: Preview

    /// The preview's height for an editor `available` points tall: about a third of it, so the whole page stays in
    /// sight above the form, never so small that its words cannot be told apart.
    static func previewHeight(_ available: CGFloat) -> CGFloat {
        min(max(available * 0.34, 190), 320)
    }

    /// The page drawn in the draft, and the choice of page under it.
    private func previewArea(height: CGFloat) -> some View {
        VStack(spacing: NoopMetrics.space2) {
            ThemeDraftPreview(theme: previewTheme, dark: draft.dark, kind: previewKind, height: height)
            SettingsSegments(options: ThemePreviewKind.allCases.map { (value: $0, label: Text($0.title)) },
                             selection: $previewKind)
                .frame(maxWidth: 320)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Page"))
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Groups

    private var nameGroup: some View {
        SettingsListGroup(title: "Theme", note: appearanceNote) {
            if isBuiltIn {
                LabeledContent {
                    Text(verbatim: ForgeDesignPrefs.shippedName(session.theme)).foregroundStyle(StrandPalette.textSecondary)
                } label: {
                    SettingsRowLabel(title: Text("Name"))
                }
                .frame(minHeight: SettingsRowFont.rowHeight)
            } else {
                nameField
            }
            if otherOriginal != nil {
                SettingsToggleRow(title: "Changes with your phone",
                                  info: Text("Off, the theme always stays in the version you are editing."),
                                  isOn: $followsPhone)
            }
            SettingsChoiceRow(icon: SettingsIcon("circle.lefthalf.filled"), title: appearanceTitle,
                              options: [(false, Text("appearance.light")), (true, Text("Dark"))],
                              selection: appearance) {
                FormRow(label: appearanceTitle) {
                    Picker(appearanceTitle, selection: appearance) {
                        Text("appearance.light").tag(false)
                        Text("Dark").tag(true)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }
            if isBuiltIn, ThemeStore.isAdjusted(session.theme.id) {
                Button { confirmsReset = true } label: {
                    Label("Reset to original", systemImage: "arrow.counterclockwise")
                        .font(StrandFont.text(.body))
                        .frame(maxWidth: .infinity, minHeight: SettingsRowFont.rowHeight, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .themeControlTint()
            }
        }
    }

    private var appearanceTitle: LocalizedStringKey { followsPhone ? "Version to edit" : "Light or dark" }
    private var appearance: Binding<Bool> { Binding(get: { draft.dark }, set: { show(dark: $0) }) }

    private var nameField: some View {
        HStack(spacing: NoopMetrics.space4) {
            SettingsRowLabel(title: Text("Name"))
                .fixedSize()
            TextField("Name", text: $draft.name)
                .font(StrandFont.text(.body))
                .foregroundStyle(StrandPalette.textPrimary)
                .multilineTextAlignment(.trailing)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .focused($focused, equals: .name)
                .onSubmit { focused = nil }
                .frame(maxWidth: .infinity)
                .onChange(of: draft.name) { _, name in
                    if name.count > 40 { draft.name = String(name.prefix(40)) }
                }
        }
        .frame(minHeight: SettingsRowFont.rowHeight)
    }

    /// Which version of a theme that follows the phone is being edited; nil for one that is always light or dark.
    private var appearanceNote: Text? {
        guard otherOriginal != nil, followsPhone else { return nil }
        return draft.dark ? Text("You are editing the colours of the dark version. The light one keeps its own.")
            : Text("You are editing the colours of the light version. The dark one keeps its own.")
    }

    private var colourGroup: some View {
        SettingsListGroup(title: "Colours", info: Text("Text should stand out clearly from the background and the cards. A warning appears when it does not.")) {
            SettingsToggleRow(title: "Own accent colour",
                              info: Text("Off, the theme uses the accent you chose under Appearance."),
                              isOn: Binding(get: { draft.accent != nil },
                                            set: { on in
                                                draft = withOwnAccent(on, draft)
                                                other = other.map { withOwnAccent(on, $0) }
                                            }))
            if draft.accent != nil {
                colourRow("Accent", hex: Binding(get: { draft.accent ?? "#17A2E6" }, set: { draft.accent = $0 }))
            }
            colourRow("Background", hex: $draft.canvas)
            colourRow("Card", hex: $draft.surface)
            textColourRow("Main text", hex: $draft.primaryText)
            textColourRow("Second text", hex: $draft.secondaryText)
            textColourRow("Quiet text", hex: $draft.tertiaryText)
            // Every colour back to the theme's the editor opened with (the scores and the glow's too); nothing else.
            Button {
                resetColours()
            } label: {
                Label("Reset colours", systemImage: "arrow.uturn.backward")
                    .font(StrandFont.text(.body))
                    .frame(maxWidth: .infinity, minHeight: SettingsRowFont.rowHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .themeControlTint()
            .disabled(!draft.coloursDiffer(from: shownOriginal))
        }
    }

    /// The kinds the editor offers: every one but the coloured rings, whose colours are fixed and would ignore the
    /// three below.
    /// The first choice names none and leaves the rings to the wearer's own setting.
    private static let ringKinds: [ScoreRingStyle?] = [nil] + ScoreRingStyle.allCases.filter { $0 != .colored }

    /// The kind the draft's rings draw in: its own, else the wearer's setting, else the living rings, as the preview.
    private var drawnRingKind: ScoreRingStyle {
        draft.ringStyle ?? ScoreRingStyle(rawValue: ringSetting) ?? .defaultStyle
    }

    /// The score rings: their kind, their colours and their thickness.
    private var dataGroup: some View {
        SettingsListGroup(title: "Score rings",
                          note: Text("A low Recovery keeps its warning colour, so you still notice it.")) {
            // The pictures are the real rings in the draft's colour, ends and thickness.
            SettingsPreviewTiles(title: "Ring style", options: Self.ringKinds.map { ($0, $0?.label ?? Text("Your choice")) },
                                 selection: $draft.ringStyle, columns: 3, height: 64) { kind in
                RingStylePreview(style: kind ?? ScoreRingStyle(rawValue: ringSetting) ?? .defaultStyle,
                                 tint: Color(hex: draft.ringCharge ?? draft.charge), diameter: 62)
                    .environment(\.picturedRings, previewTheme.ring)
            }
            colourRow("Charge", hex: $draft.charge)
            colourRow("Effort", hex: $draft.effort)
            colourRow("Rest", hex: $draft.rest)
            SettingsToggleRow(title: "Own ring colours",
                              info: Text("Off, each ring has the colour of its value. On, only the rings change."),
                              isOn: Binding(get: { draft.ringsAreOwn }, set: {
                                  draft.setOwnRings($0)
                                  other?.setOwnRings($0)
                              }))
            if draft.ringsAreOwn {
                colourRow("Recovery ring", hex: ringColour(\.ringCharge))
                colourRow("Strain ring", hex: ringColour(\.ringEffort))
                colourRow("Sleep ring", hex: ringColour(\.ringRest))
            }
            if drawnRingKind.hasThickness {
                sliderRow("Ring thickness", value: $draft.ringThickness, range: ThemeLimits.ringThickness, step: 0.1,
                          low: "Thin", high: "Thick")
            }
        }
    }

    private func ringColour(_ key: WritableKeyPath<ThemeDraft, String?>) -> Binding<String> {
        Binding(get: { draft[keyPath: key] ?? "#000000" }, set: { draft[keyPath: key] = $0 })
    }

    /// How every chart draws its line; each picture shows the whole choice, so the thickness, the dot and the grid are
    /// seen as they change.
    private var chartGroup: some View {
        SettingsListGroup(title: "Charts") {
            SettingsPreviewTiles(title: "Line colour", options: [(.data, Text("Of what it shows")), (.neutral, Text("Like the text"))],
                                 selection: $draft.chartLine, columns: 2, height: 64) { ink in
                ThemeChartPicture(charts: ThemeCharts(line: ink, lineWidth: draft.chartLineWidth, endPoint: draft.chartDot,
                                                      gridWidth: draft.chartGrid ? 1 : 0),
                                  tint: Color(hex: draft.rest))
            }
            sliderRow("Line thickness", value: $draft.chartLineWidth, range: ThemeLimits.chartLineWidth, step: 0.5,
                      low: "Thin", high: "Thick")
            SettingsToggleRow(title: "Dot on the newest value", isOn: $draft.chartDot)
            SettingsToggleRow(title: "Grid lines", isOn: $draft.chartGrid)
        }
    }

    private var stageGroup: some View {
        SettingsListGroup(title: "Sleep stages") {
            SettingsPreviewTiles(title: "Told apart by",
                                 info: Text("Height and pattern show the stages without their colours too."),
                                 options: [(.plain, Text("Colour")), (.height, Text("With height")), (.pattern, Text("With pattern"))],
                                 selection: $draft.stageMark, columns: 3, height: 40) { mark in
                ThemeStagesPicture(mark: mark)
            }
        }
    }

    private var fontGroup: some View {
        SettingsListGroup(title: "Fonts") {
            fontRow("Titles", family: $draft.titleFamily)
            fontRow("Numbers", family: $draft.figureFamily)
            fontRow("Text", family: $draft.textFamily)
        }
    }

    private var shapeGroup: some View {
        SettingsListGroup(title: "Shape") {
            sliderRow("Corner rounding", value: $draft.cornerRadius, range: ThemeLimits.radius,
                      low: "Square", high: "Rounded")
            sliderRow("Page margin", value: $draft.pageMargin, range: ThemeLimits.spacing,
                      low: "Narrow", high: "Wide")
            // Three ready looks for every card; a theme with its own card shows none chosen and keeps it.
            SettingsChoiceRow(icon: SettingsIcon("rectangle.on.rectangle"), title: "Card style",
                              options: Self.cardStyles, selection: $draft.cardStyle) {
                FormRow(label: "Card style") {
                    Picker("Card style", selection: $draft.cardStyle) {
                        ForEach(Self.cardStyles, id: \.value) { option in option.label.tag(option.value) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
            }
            // A theme that ships never writes its titles in capitals (`ThemeSectionLabel.active`).
            if !isBuiltIn { SettingsToggleRow(title: "Section labels in capitals", isOn: $draft.uppercaseLabels) }
            SettingsToggleRow(title: "Page glow", info: Text("A soft colour at the top of each page."),
                              isOn: $draft.glowOn)
            if draft.glowOn {
                colourRow("Glow colour", hex: $draft.glowColor)
            }
        }
    }

    /// The card presets in the order the core lists them, with their names.
    private static var cardStyles: [(value: ThemeCardPreset?, label: Text)] {
        ThemeCardPreset.allCases.map { preset -> (value: ThemeCardPreset?, label: Text) in
            switch preset {
            case .flat: return (value: preset, label: Text("cardStyle.flat"))
            case .outlined: return (value: preset, label: Text("cardStyle.outlined"))
            case .glass: return (value: preset, label: Text("cardStyle.glass"))
            }
        }
    }

    // MARK: Rows

    private func colourRow(_ title: LocalizedStringKey, hex: Binding<String>, opacity: Bool = false) -> some View {
        FormRow(label: title) {
            ColorPicker(selection: Binding(get: { Color(hex: hex.wrappedValue) },
                                           set: { hex.wrappedValue = Self.hex($0, opacity: opacity) ?? hex.wrappedValue }),
                        supportsOpacity: opacity) { Text(title) }
                .labelsHidden()
        }
    }

    /// A text colour with its readability: a warning under it when it falls short on the background or the card.
    private func textColourRow(_ title: LocalizedStringKey, hex: Binding<String>) -> some View {
        let onCanvas = ThemeContrast.ratio(hex.wrappedValue, on: draft.canvas)
        let onCard = ThemeContrast.ratio(hex.wrappedValue, on: draft.surface)
        return VStack(alignment: .leading, spacing: NoopMetrics.space1) {
            colourRow(title, hex: hex, opacity: true)
            if min(onCanvas, onCard) < ThemeContrast.minimum {
                Label {
                    Text(onCard < onCanvas ? LocalizedStringKey("Hard to read on the cards.") : LocalizedStringKey("Hard to read on the background."))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(StrandPalette.statusWarningForeground)
                }
                .font(.footnote)
                .foregroundStyle(StrandPalette.textSecondary)
            }
        }
    }

    private func fontRow(_ title: LocalizedStringKey, family: Binding<String>) -> some View {
        NavigationLink {
            ThemeFontPicker(selection: family, onRemoveFamily: releaseFamily)
                .onAppear { focused = nil }
                .navigationTitle(Text(title))
                .navigationBarTitleDisplayMode(.inline)
        } label: {
            SettingsLinkLabel(title: Text(title), value: Self.familyName(family.wrappedValue))
        }
        .buttonStyle(.plain)
    }

    private func sliderRow(_ title: LocalizedStringKey, value: Binding<Double>, range: ClosedRange<Double>,
                           step: Double = 1, low: LocalizedStringKey, high: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            SettingsRowLabel(title: Text(title))
            HStack(spacing: NoopMetrics.space2) {
                Text(low).font(.footnote).foregroundStyle(StrandPalette.textSecondary)
                Slider(value: value, in: range, step: step) { Text(title) }
                    .themeControlTint()
                Text(high).font(.footnote).foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .padding(.vertical, NoopMetrics.space1)
    }

    // MARK: Saving

    private func save() {
        let check = store.check(editedObject)
        if check.canStore && check.warnings.isEmpty {
            saveError = commit(check)
        } else {
            pendingCheck = check
        }
    }

    /// Stores and chooses the theme and closes the editor; nil then, else what went wrong, for the place the wearer
    /// saved from (the editor or the issues sheet).
    private func commit(_ check: ThemeCheck) -> String? {
        if let problem = store.store(check) { return problem }
        guard let id = check.theme?.id else { return String(localized: "The theme could not be saved.") }
        // Saving the theme in use chooses nothing new: the wearer's own ring setting stands unless its rings changed.
        let keepsRings = store.selectedId == id && draft.ringStyle == original.ringStyle
        pendingCheck = nil
        dismiss()
        store.select(id, adoptsRings: !keepsRings, isSaved: true)
        onSaved()
        return nil
    }

    /// A font family removed in the picker: every role that named it draws the system face.
    private func releaseFamily(_ family: String) {
        let key = UserFontStore.familyKey(family)
        if UserFontStore.familyKey(draft.titleFamily) == key { draft.titleFamily = ThemeFonts.systemFamily }
        if UserFontStore.familyKey(draft.figureFamily) == key { draft.figureFamily = ThemeFonts.systemFamily }
        if UserFontStore.familyKey(draft.textFamily) == key { draft.textFamily = ThemeFonts.systemFamily }
    }

    // MARK: Helpers

    /// The name a family is shown by, the same as in the font list (`ThemeFontEntry.displayName`).
    static func familyName(_ family: String) -> String { ThemeFontEntry.displayName(family) }


    /// A picked colour as a theme file writes it, with its opacity when `opacity` and the colour is translucent.
    static func hex(_ color: Color, opacity: Bool) -> String? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a) else { return nil }
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        let rgb = String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
        return opacity && byte(a) < 255 ? rgb + String(format: "%02X", byte(a)) : rgb
    }
}

/// A week's line as `charts` draws it, for the editor's tiles.
private struct ThemeChartPicture: View {
    let charts: ThemeCharts
    let tint: Color
    private static let values: [CGFloat] = [0.35, 0.55, 0.4, 0.7, 0.5, 0.62, 0.85]

    var body: some View {
        Canvas { context, size in
            let inset: CGFloat = 6
            let area = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
            if charts.gridWidth > 0 {
                for i in 0..<3 {
                    let y = area.minY + area.height * CGFloat(i) / 2
                    context.stroke(Path { $0.move(to: CGPoint(x: area.minX, y: y)); $0.addLine(to: CGPoint(x: area.maxX, y: y)) },
                                   with: .color(StrandPalette.textTertiary.opacity(0.4)), lineWidth: CGFloat(charts.gridWidth))
                }
            }
            let points = Self.values.enumerated().map { i, v in
                CGPoint(x: area.minX + area.width * CGFloat(i) / CGFloat(Self.values.count - 1), y: area.maxY - area.height * v)
            }
            context.stroke(ChartLook.monotone(points), with: .color(charts.line == .neutral ? StrandPalette.textPrimary : tint),
                           style: StrokeStyle(lineWidth: CGFloat(charts.lineWidth), lineCap: .round, lineJoin: .round))
            if charts.endPoint, let last = points.last {
                context.fill(Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8)), with: .color(tint))
            }
        }
    }
}

/// A piece of a night as `mark` draws its stages, for the editor's tiles.
private struct ThemeStagesPicture: View {
    let mark: ThemeStageMark
    private static let night: [SleepStage] = [.light, .deep, .light, .rem, .awake]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Self.night.indices, id: \.self) { ThemeStageBlock(Self.night[$0], mark: mark) }
        }
        .frame(height: 28)
    }
}
#endif
