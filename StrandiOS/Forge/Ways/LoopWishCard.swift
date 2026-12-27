#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// What kind of loop is wanted, and the button that looks for it. For a planned session the plan has said it already.
struct LoopWishCard: View {
    @FollowsSettings private var followed
    @Bindable var search: LoopSearch
    let session: StudioSession?
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: LoopText.title.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            if let session {
                Text("For: \(session.title)").font(ForgeFont.body).foregroundStyle(ForgeColor.text)
            } else {
                Picker("Sport", selection: $search.sport) {
                    Text(verbatim: StudioKind.name(.running)).tag(LoopWish.Sport.running)
                    Text(verbatim: StudioKind.name(.cycling)).tag(LoopWish.Sport.cycling)
                }
                .pickerStyle(.segmented)
                .onChange(of: search.sport) { search.keepLengthPossible() }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: length).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).monospacedDigit()
                    Slider(value: $search.length, in: search.lengths, step: 1) { Text("Distance") }
                        .tint(ForgeColor.trainingAccent).accessibilityValue(Text(verbatim: length))
                }
                WaysChipRow(label: String(localized: "Surface"), items: LoopWish.Ground.allCases.map { .init(id: $0.rawValue, title: LoopText.choice($0).words) },
                            chosen: search.ground.rawValue) { search.ground = LoopWish.Ground(rawValue: $0) ?? .any }
                WaysChipRow(label: String(localized: "Up and down"), items: LoopWish.Hills.allCases.map { .init(id: $0.rawValue, title: LoopText.choice($0).words) },
                            chosen: search.hills.rawValue) { search.hills = LoopWish.Hills(rawValue: $0) ?? .any }
            }
            ForgeCardButtons(first: String(localized: "Find loops from here"), tint: ForgeColor.trainingAccent, busy: search.phase == .searching, onFirst: find)
            Text(verbatim: LoopText.method.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .onAppear { search.keepLengthPossible() }
    }

    private var length: String { RaceUnits.distance(search.length * RaceUnits.unitM) }
    private func find() { Task { await search.find(for: session, repo: repo) } }
}
#endif
