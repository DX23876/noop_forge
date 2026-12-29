import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign

/// The list to tick off when the strap does not connect: what is wrong, the steps from easy to laborious with the next one
/// open, and the report when none helped. The iPhone shows it as a page of its own (`ForgeRoute.strapHelp`), reached from
/// the strap warning, Strap Health and Help. The judgement is the core's (`StrapHelp`), the page is the one Android draws
/// (`StrapHelpPage`); this only draws it and presses the buttons the app has already.
///
/// Analysis migration required: no.
struct StrapHelpList: View {
    @EnvironmentObject private var model: AppModel
    /// Set by the list's own "Connect", so the battery status can say it is searching.
    @State private var searchingSince: Date?

    var body: some View {
        // Every ten seconds: whoever stands here holds the strap in hand and waits for the tick.
        StrapBatteryStatusReader(searchingSince: searchingSince, tick: 10) { status, now in
            StrapHelpReader(battery: status, now: now) {
                searchingSince = Date()
                // An explicit Connect: one fresh handshake even while it is switched off (`BLEManager.connect`).
                model.ble.connect()
            }
        }
    }
}

/// The list as a page, for the places that push a page of their own: Strap Health and Live, on the iPhone and the Mac.
struct StrapHelpScreen: View {
    var body: some View {
        ScreenScaffold(title: "Connection help", subtitle: "Step by step when your strap does not connect.") { StrapHelpList() }
    }
}

/// Reads the page each time the clock ticks, the link changes or the battery is read, all on the one clock it is handed.
private struct StrapHelpReader: View {
    let battery: StrapBatteryStatus
    let now: Date
    let connect: () -> Void

    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var live: LiveState
    @State private var input: StrapHelp.Input?
    @State private var page: StrapHelpPage?

    private struct Key: Equatable {
        let battery: StrapBatteryStatus
        let now: Date
        let radio: StrapRadioState
    }

    var body: some View {
        Group {
            if let page {
                StrapHelpContent(page: page, connect: connect, tick: tick)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 48)
            }
        }
        .task(id: Key(battery: battery, now: now, radio: live.strapRadio)) { await read() }
    }

    private func read() async {
        guard let store = await repo.storeHandle() else { return }
        let host: StrapHelp.Host = StrapRadioText.Host.current == .mac ? .mac : .iPhone
        let args = CommandLine.arguments, found: StrapHelp.Input
        if args.contains("--demo-seed") || args.contains("--demo-data") {
            let kind = args.firstIndex(of: "--demo-strap").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
            found = StrapHealthDemo.help(kind: StrapHealthDemo.kind(kind, connected: model.live.connected), now: now, host: host)
        } else {
            let facts = model.ble.strapLinkFacts, seen = model.ble.strapPairingSeen
            let pairing = StrapHelp.pairing(seen)
            let strap = await TodayStateLine.strapReading(store: store, deviceId: repo.storeReader(store).activeDeviceId, facts: facts, now: now)
            found = .init(reading: .init(facts: facts, strap: strap, battery: battery, night: nil),
                          pairing: pairing?.state, pairingSince: pairing?.since, pairs: seen.pairs, host: host)
        }
        guard !Task.isCancelled else { return }
        input = found
        let read = StrapHelpPage.read(found, now: now)
        if page != read { withAnimation(StrandMotion.interactive) { page = read } }
    }

    private func tick(_ step: StrapHelpPage.Step) {
        guard let input else { return }
        StrandHaptic.selection.play()
        let now = Date()
        StrapHelpPage.tick(step.step, !step.done, input, now: now)
        withAnimation(StrandMotion.interactive) { page = StrapHelpPage.read(input, now: now) }
    }
}

struct StrapHelpContent: View {
    let page: StrapHelpPage
    let connect: () -> Void
    let tick: (StrapHelpPage.Step) -> Void
    @EnvironmentObject private var router: NavRouter
    /// The steps opened by hand; the next one always stands open.
    @State private var open: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
            verdict
            if !page.steps.isEmpty {
                NoopCard {
                    VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                        ForEach(page.steps) { step in
                            if step.id != page.steps.first?.id { Divider() }
                            row(step)
                        }
                    }
                }
            }
            if let label = page.report, page.nothingHelped == nil {
                Button { router.open(help: .settingsHelp) } label: { Label(label, systemImage: "ladybug") }
                    .buttonStyle(.noopBordered).noopTint(StrandPalette.accent)
            }
        }
    }

    private var verdict: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space3) {
                    Image(systemName: page.reason == nil ? "checkmark.circle.fill" : "antenna.radiowaves.left.and.right")
                        .foregroundStyle(page.reason == nil ? StrandPalette.statusPositive : StrandPalette.textSecondary)
                        .accessibilityHidden(true)
                    Text(verbatim: page.text).foregroundStyle(StrandPalette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                .font(StrandFont.title2)
                if let line = page.nothingHelped ?? page.detail {
                    Text(verbatim: line).font(StrandFont.body).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let progress = page.progress {
                    Text(verbatim: progress).font(StrandFont.subhead.monospacedDigit()).foregroundStyle(StrandPalette.textSecondary)
                }
                if page.nothingHelped != nil, let label = page.report {
                    NoopButton(LocalizedStringKey(label), systemImage: "ladybug", kind: .primary) { router.open(help: .settingsHelp) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ step: StrapHelpPage.Step) -> some View {
        let next = step.step == page.next, isOpen = next || open.contains(step.id)
        return HStack(alignment: .top, spacing: NoopMetrics.space3) {
            mark(step)
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                Button {
                    guard !next else { return }
                    withAnimation(StrandMotion.interactive) { if open.remove(step.id) == nil { open.insert(step.id) } }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        if next { Text("Next step").font(StrandFont.footnote).foregroundStyle(StrandPalette.accent.legibleText) }
                        Text(verbatim: step.title).font(StrandFont.body.weight(next ? .semibold : .regular))
                            .foregroundStyle(step.done ? StrandPalette.textSecondary : StrandPalette.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(isOpen ? Text("Expanded") : Text("Closed"))
                if isOpen {
                    Text(verbatim: step.detail).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let note = step.note {
                        Text(verbatim: note).font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !step.done { action(step, main: next) }
                }
            }
        }
    }

    @ViewBuilder
    private func mark(_ step: StrapHelpPage.Step) -> some View {
        let symbol = Image(systemName: step.done ? "checkmark.circle.fill" : step.seen ? "circle.dotted" : "circle")
            .font(StrandFont.title2)
            .foregroundStyle(step.done ? StrandPalette.statusPositive : StrandPalette.textTertiary)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        if step.seen {
            symbol.accessibilityLabel(step.done ? Text("Done") : Text("Not done yet"))
        } else {
            Button { tick(step) } label: { symbol }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: step.title))
                .accessibilityValue(step.done ? Text("Done") : Text("Not done yet"))
                .accessibilityAddTraits(step.done ? .isSelected : [])
        }
    }

    /// One solid button on the page, the next step's; a step opened by hand has the quiet one.
    @ViewBuilder
    private func action(_ step: StrapHelpPage.Step, main: Bool) -> some View {
        if let label = step.button, let action = step.action.flatMap(StrapHelp.Action.init(rawValue:)) {
            switch action {
            case .connect:
                NoopButton(LocalizedStringKey(label), systemImage: "arrow.triangle.2.circlepath", kind: main ? .primary : .secondary, action: connect)
            case .devices:
                NoopButton(LocalizedStringKey(label), systemImage: "sensor.tag.radiowaves.forward", kind: main ? .primary : .secondary) { router.openDevices() }
            case .bluetooth:
                if let radio = page.radio.flatMap(StrapRadioState.init(rawValue:)) { StrapRadioButton(radio: radio).noopTint(StrandPalette.accent) }
            case .firmwareHelp:
                Link(destination: StrapHistoryAccess.helpURL) { Label(label, systemImage: "arrow.up.right.square") }
                    .buttonStyle(.noopBordered).noopTint(StrandPalette.accent)
            // Android only: this phone has no battery setting for one app.
            case .batterySettings: EmptyView()
            }
        }
    }
}
