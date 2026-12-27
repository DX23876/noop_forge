#if os(iOS)
import SwiftUI
import StrandDesign

/// Extras: the one place for what a person has to want first. Only what is built is offered (`PageReady`), so nobody is
/// shown a switch without a page behind it. Off hides a matter everywhere and deletes nothing.
///
/// Analysis migration required: no. Presentation only.
struct ForgeExtrasPage: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var profile: ProfileStore
    @ObservedObject private var lock = PrivateLock.shared
    @AppStorage(ExtraFeatures.soberKey) private var sober = false
    @AppStorage(ExtraFeatures.medicationKey) private var medication = false
    @AppStorage(ExtraFeatures.figureKey) private var figure = false
    @AppStorage(AppModel.cycleAwarenessKey) private var cycle = false
    @AppStorage(AppModel.cycleAwarenessHiddenKey) private var cycleHidden = false
    @State private var noCode = false

    private var cycleOffered: Bool { cycle || profile.cycleAwarenessApplies }

    var body: some View {
        ForgePlainPage(title: AppPages.title(.extras), tab: .today) {
            Text("Things not everyone needs. Turn on what you want to use. Turning one off hides it and deletes nothing.")
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForgeGroup { rows }
                // Off, nothing is reminded of and the journal asks for its medicines again.
                .onChange(of: medication) { _, _ in Task { await MedicationReminder.refresh() } }
            if !lockable.isEmpty {
                ForgeSectionTitle(title: "Lock")
                ForgeGroup { locks }
                Text(noCode ? "This iPhone has no code, so nothing can be locked. Set a code in the iPhone's settings."
                            : "A locked page opens with Face ID, Touch ID or the code of this iPhone. The app switcher shows a plain cover in its place.")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var rows: some View {
        if PageReady.sober {
            ForgeExtraRow(symbol: "leaf", hue: .teal, title: AppPages.title(.sober),
                          text: String(localized: "Counts the days since you stopped something. Nobody else sees it."), isOn: $sober, opens: .sober)
        }
        if PageReady.medication {
            if PageReady.sober { ForgeRowDivider(inset: 54) }
            ForgeExtraRow(symbol: "pills", hue: .cyan, title: AppPages.title(.medication),
                          text: String(localized: "Your medicines with their times, a reminder and a tick when taken."), isOn: $medication, opens: .medication)
        }
        if cycleOffered {
            if PageReady.sober || PageReady.medication { ForgeRowDivider(inset: 54) }
            ForgeExtraRow(symbol: "drop.circle", hue: .pink, title: AppPages.title(.cycle),
                          text: String(localized: "Reads a rough cycle phase from your skin temperature at night. Not for contraception."),
                          isOn: Binding(get: { cycle && !cycleHidden }, set: setCycle), opens: .cycle)
        }
        if PageReady.figure {
            if PageReady.sober || PageReady.medication || cycleOffered { ForgeRowDivider(inset: 54) }
            ForgeExtraRow(symbol: "figure.stand", hue: .orange, title: String(localized: "The figure"),
                          text: String(localized: "A small person on Today who stands the way you are doing."), isOn: $figure)
        }
    }

    /// The same switches as under Reminders and actions. On also brings back a cycle card hidden there.
    private func setCycle(_ on: Bool) {
        if on { cycleHidden = false }
        cycle = on
        model.cycleAwarenessEnabled = on
        Task { await model.refreshV5Signals() }
    }

    /// Only what the wearer uses can be locked here; the health records belong to everybody.
    private var lockable: [PrivateArea] {
        PrivateArea.allCases.filter { area in
            switch area {
            case .sober: return PageReady.sober && sober
            case .medication: return PageReady.medication && medication
            case .bodyScan: return PageReady.bodyScan
            case .cycle: return cycleOffered && cycle && !cycleHidden
            case .healthRecords: return true
            }
        }
    }

    @ViewBuilder private var locks: some View {
        ForEach(Array(lockable.enumerated()), id: \.element) { index, area in
            if index > 0 { ForgeRowDivider(inset: 16) }
            Toggle(isOn: Binding(get: { lock.locked.contains(area) }, set: { set(area, $0) })) {
                Text(verbatim: AppPages.title(area.page)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
            }
            .tint(ForgeColor.accent)
            .padding(.horizontal, 16).padding(.vertical, 6).frame(minHeight: 48)
        }
    }

    private func set(_ area: PrivateArea, _ on: Bool) {
        Task { noCode = await lock.setLocked(on, area) == .noCode }
    }
}
#endif
