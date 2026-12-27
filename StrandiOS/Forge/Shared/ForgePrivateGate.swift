#if os(iOS)
import SwiftUI

/// The lock in front of a private page. The page itself is not built before the check passed, so nothing of it is read or
/// drawn. A page pushed from a private page stands behind a gate of the same area too; it is open already and the cover in
/// the app switcher stays up.
///
/// Analysis migration required: no.
struct ForgePrivateGate<Content: View>: View {
    let area: PrivateArea
    @ViewBuilder let content: () -> Content
    @ObservedObject private var lock = PrivateLock.shared
    @State private var noCode = false
    @State private var asked = false

    var body: some View {
        if lock.isOpen(area) {
            content()
                .onAppear { lock.showed() }
                .onDisappear { lock.hid() }
        } else {
            ForgePlainPage(title: AppPages.title(area.page), tab: .health) {
                VStack(alignment: .leading, spacing: 12) {
                    Label("This page is locked", systemImage: "lock.fill").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                    Text(noCode ? "This iPhone has no code, so it cannot check that it is you. Set a code in the iPhone's settings to lock this page."
                                : "Only you should see it. Open it with Face ID, Touch ID or the code of this iPhone.")
                        .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ForgeCardButtons(first: noCode ? String(localized: "Open without a lock") : String(localized: "Open")) {
                        if noCode { lock.openUnchecked(area) } else { Task { await open() } }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
            // Asked once by itself; after a no the button asks again.
            .task {
                guard !asked else { return }
                asked = true
                await open()
            }
        }
    }

    private func open() async { noCode = await lock.open(area) == .noCode }
}

/// A private page behind its switch and its lock. While the switch is off the page is Extras, where it can be turned on:
/// so the search and an old link never lead to a page the wearer has not asked for.
struct ForgeSwitchedPage<Content: View>: View {
    let area: PrivateArea
    @ViewBuilder let content: () -> Content
    private var extras = ExtraSwitches()

    init(area: PrivateArea, @ViewBuilder content: @escaping () -> Content) {
        self.area = area
        self.content = content
    }

    private var isOn: Bool {
        #if DEBUG
        // The photo tools open the page itself.
        if CommandLine.arguments.contains("--demo-route") { return true }
        #endif
        switch area {
        case .sober: return extras.sober
        case .medication: return extras.medication
        case .bodyScan, .cycle, .healthRecords: return true
        }
    }

    var body: some View {
        if isOn { ForgePrivateGate(area: area, content: content) } else { ForgeExtrasPage() }
    }
}
#endif
