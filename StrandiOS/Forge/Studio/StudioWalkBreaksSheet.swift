#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining
import StrandCore

/// Walking breaks in the easy and long runs of a plan that is not the programme itself (`WalkBreaks`). One tap sets them for
/// the coming weeks, one takes them out again.
///
/// Analysis migration required: no.
struct StudioWalkBreaksSheet: View {
    @ObservedObject var studio: StudioController
    @WatchedRepository() private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @AppStorage(UnitPrefs.distanceSystemKey) private var distanceRaw = ""
    @State private var busy = false
    @State private var failed = false

    private var chosen: WalkBreaks.Choice? {
        studio.active?.setup.walkBreaks.flatMap { set in WalkBreaks.Choice.allCases.first { $0.breaks == set } }
    }
    private var miles: Bool { UnitPrefs.resolveDistance(system: UnitPrefs.currentSystem(), override: distanceRaw) == .imperial }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(verbatim: RunWalkText.breaksWhy.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForgeGroup {
                        row(String(localized: "Without walking breaks"), note: nil, on: chosen == nil) { await set(nil) }
                        ForEach(WalkBreaks.Choice.allCases, id: \.self) { choice in
                            ForgeRowDivider(inset: 16)
                            row(RunWalkText.breaks(choice, miles: miles).words,
                                note: choice == studio.suggestedWalkBreaks ? String(localized: "Fits your longest run of the last weeks") : nil,
                                on: chosen == choice) { await set(choice) }
                        }
                    }
                    .disabled(busy)
                    if failed {
                        Text(verbatim: PlanPauseModel.notSaved).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(16)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(Text(verbatim: RunWalkText.breaksTitle.words))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(ForgeColor.trainingAccent)
        .presentationDetents([.medium, .large])
    }

    private func row(_ title: String, note: String?, on: Bool, _ tap: @escaping () async -> Void) -> some View {
        Button { Task { await tap() } } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    if let note { Text(verbatim: note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(ForgeFont.text(.title3))
                    .foregroundStyle(on ? ForgeColor.trainingAccent : ForgeColor.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func set(_ choice: WalkBreaks.Choice?) async {
        busy = true
        defer { busy = false }
        do { try await studio.setWalkBreaks(choice, repo: repo); failed = false } catch { failed = true }
    }
}
#endif
