#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

// "Finish setting up" and the notes about what moved (usability round, 2026-12-26). The rules are the core's
// (`FinishSetup`, `MovedNotes`), the words `FinishSetupList`'s; Android draws the same in `ForgeFinishSetup.kt`.

/// What this phone knows about the points: which are set up now, and which it can offer.
@MainActor
enum FinishSetupFacts {
    static func rows() -> [FinishSetup.Row] {
        guard FinishSetup.isStarted() else { return [] }
        let defaults = UserDefaults.standard
        var done: Set<FinishSetup.Item> = []
        if FolderBackup.hasFolder { done.insert(.backup) }
        if defaults.bool(forKey: "behavior.smartAlarmEnabled") || NextStrapAlarm.phoneRings { done.insert(.alarm) }
        if CoachMemoryModelDownload.modelFileExists { done.insert(.coachMemory) }
        return FinishSetup.rows(offered: FinishSetup.offered(coachOn: CoachFeaturePrefs.isEnabled), done: done)
    }
}

/// How far the setup is, for the line on Today and the one on You. Read again by the pages themselves, because a line that
/// is not drawn cannot notice that it should be.
@MainActor
final class FinishSetupProgress: ObservableObject {
    static let shared = FinishSetupProgress()
    @Published private(set) var rows = FinishSetupFacts.rows()

    func refresh() {
        let now = FinishSetupFacts.rows()
        if now != rows { rows = now }
    }
}

/// One line with how far the setup is, on Today and on the You page. Nothing for anybody who set the app up before, and
/// gone once every point is done or put aside.
struct ForgeFinishSetupLine: View {
    @ObservedObject private var setup = FinishSetupProgress.shared

    var body: some View {
        if let progress = FinishSetup.progress(setup.rows) {
            NavigationLink(value: ForgeRoute.finishSetup) {
                ForgeGroup {
                    ForgeRow(systemImage: "checklist", tint: ForgeColor.accent, title: FinishSetupList.title,
                             subtitle: FinishSetupList.progress(done: progress.done, of: progress.of),
                             compact: true, menuRole: MenuTopic.goals.role)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// The points left over from the setup, each with what it is good for. A row opens the page the point lives on; one that is
/// not wanted is put aside and can be taken back.
struct ForgeFinishSetupPage: View {
    @EnvironmentObject private var router: NavRouter
    @ObservedObject private var setup = FinishSetupProgress.shared
    @State private var asking: FinishSetup.Item?
    @State private var scrolledPast = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeSpacing.cardGapTab) {
                ForgeDetailHeader(overline: nil, title: FinishSetupList.title, scrolledPast: $scrolledPast)
                Text("Each point is quick and nothing here is a must.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                ForEach(setup.rows, id: \.item) { card($0) }
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .today))
        .forgeDetailBar(title: FinishSetupList.title, showsTitle: scrolledPast)
        .onAppear { setup.refresh() }
        .alert(Text("Do without a backup?"), isPresented: Binding(get: { asking != nil }, set: { if !$0 { asking = nil } })) {
            Button("Set up a backup") { asking.map(open) }
            Button("No backup", role: .destructive) { asking.map(decline) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(verbatim: FinishSetupList.withoutBackup)
        }
    }

    private func card(_ row: FinishSetup.Row) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: FinishSetupList.title(row.item)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                if row.status != .open {
                    Label(row.status == .done ? "Done" : "Not interested", systemImage: row.status == .done ? "checkmark" : "minus")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            Text(verbatim: row.status == .declined && row.item == .backup ? FinishSetupList.withoutBackup : FinishSetupList.reason(row.item))
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 20) {
                switch row.status {
                case .open:
                    action("Set up") { open(row.item) }
                    action("Not interested", quiet: true) {
                        if FinishSetup.asksBeforeDeclining(row.item) { asking = row.item } else { decline(row.item) }
                    }
                case .done:
                    action("Open", quiet: true) { open(row.item) }
                case .declined:
                    action("Undo", quiet: true) { change { FinishSetup.undoDecline(row.item) } }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .accessibilityElement(children: .contain)
    }

    private func action(_ title: LocalizedStringKey, quiet: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(title).font(ForgeFont.captionStrong).foregroundStyle(quiet ? ForgeColor.secondary : ForgeColor.accent)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func open(_ item: FinishSetup.Item) { router.open(help: FinishSetupList.target(item)) }
    private func decline(_ item: FinishSetup.Item) { change { FinishSetup.decline(item) } }

    private func change(_ run: () -> Void) {
        run()
        withAnimation(.snappy) { setup.refresh() }
    }
}

/// Where a thing that moved is now, one line at the head of the page it left. The page asks for its note once per visit
/// (`forgeMovedNote`); it is said once to people who used the app before and never again, closed or not.
struct ForgeMovedNote: View {
    @Binding var note: MovedNotes.Note?

    var body: some View {
        if let note {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "arrow.turn.up.right").foregroundStyle(ForgeColor.accent).accessibilityHidden(true)
                Text(verbatim: FinishSetupList.text(note)).font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { withAnimation(.snappy) { self.note = nil } } label: {
                    Image(systemName: "xmark").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.tertiary)
                        .frame(minWidth: NoopButtonMetrics.minHitTarget, minHeight: NoopButtonMetrics.minHitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.vertical, -14)
                .accessibilityLabel(Text("Hide tip"))
            }
            .forgeCard(radius: ForgeRadius.card, padding: 12)
        }
    }
}

extension View {
    /// Takes the page's note as it opens and lets go of it as the page is left.
    func forgeMovedNote(_ place: MovedNotes.Place, _ note: Binding<MovedNotes.Note?>) -> some View {
        onAppear { note.wrappedValue = MovedNotes.take(place) }
            .onDisappear { note.wrappedValue = nil }
    }
}

/// The four ready looks of the setup (onboarding round 7), now a page of their own under Settings › Appearance: one tap
/// writes the colours, the background and the cards together, and every one of them stays adjustable.
struct ForgeReadyLooksView: View {
    /// The colour profile, observed so a look's new colours redraw this page at once.
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var profileRaw = ""
    @AppStorage(AppearanceMode.storageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @State private var look = ForgeLook.current()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("One tap sets the colours, the background and the cards. The whole app follows at once.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                ForEach(ForgeLook.allCases, id: \.self, content: row)
                SegmentedPillControl(AppearanceMode.allCases, selection: Binding(
                    get: { AppearanceMode(rawValue: appearanceRaw) ?? .system },
                    set: { appearanceRaw = $0.rawValue })) { $0.label }
                    .padding(.top, 12)
                Text("System follows your \(Platform.deviceNoun)'s light or dark setting.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                NavigationLink(value: MoreDestination.settingsPage(.appearance)) {
                    ForgeGroup {
                        ForgeRow(systemImage: "paintpalette", tint: ForgeColor.accent, title: String(localized: "Appearance"),
                                 subtitle: String(localized: "Every colour, background and card setting"), compact: true,
                                 menuRole: MenuTopic.neutral.role)
                    }
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .settingsHeader("Ready looks")
        // Looking at them is what the setup's list asks for: whoever stays with the look they have is done too.
        .onAppear { FinishSetup.markDone(.appearance); FinishSetupProgress.shared.refresh() }
    }

    private func row(_ option: ForgeLook) -> some View {
        Button {
            option.apply()
            ForgeDesignPrefs.applyStoredProfile()
            profileRaw = UserDefaults.standard.string(forKey: NoopVisualStyle.ForgeColorProfile.storageKey) ?? ""
            withAnimation(StrandMotion.gentle) { look = option }
        } label: {
            HStack(spacing: 12) {
                OnboardingIcon(symbol: option.symbol, role: option.colorRole, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text(option.blurb).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                OnboardingCheck(on: look == option, color: OnboardingIcon.color(option.colorRole),
                                tick: OnboardingIcon.glyph(option.colorRole))
            }
            .forgeCard(radius: ForgeRadius.card, padding: 12)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(look == option ? .isSelected : [])
    }
}
#endif
