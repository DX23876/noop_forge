#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// What kind of route is wanted, and the button that looks for it: loops out of the map data on the phone, without any the wearer's own ways. For a planned session the plan has said it already.
struct LoopWishCard: View {
    @FollowsSettings private var followed
    @Bindable var search: LoopSearch
    let session: StudioSession?
    let hasMap: Bool
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: (hasMap ? LoopText.title : LoopText.wishTitle).words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            if let session {
                Text("For: \(session.title)").font(ForgeFont.body).foregroundStyle(ForgeColor.text)
            } else {
                Picker("Sport", selection: $search.sport) {
                    Text(verbatim: StudioKind.name(.running)).tag(LoopWish.Sport.running)
                    Text(verbatim: StudioKind.name(.cycling)).tag(LoopWish.Sport.cycling)
                }
                .pickerStyle(.segmented)
                .onChange(of: search.sport) { search.keepLengthPossible() }
                WaysChipRow(label: LoopText.wishTitle.words, items: [.init(id: LoopSearch.Measure.distance.rawValue, title: String(localized: "Distance")),
                                                                     .init(id: LoopSearch.Measure.time.rawValue, title: String(localized: "Time"))],
                            chosen: search.measure.rawValue) { search.measure = LoopSearch.Measure(rawValue: $0) ?? .distance }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: amount).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).monospacedDigit()
                    if search.measure == .distance {
                        Slider(value: $search.length, in: search.lengths, step: 1) { Text("Distance") }
                            .tint(ForgeColor.trainingAccent).accessibilityValue(Text(verbatim: amount))
                    } else {
                        Slider(value: $search.minutes, in: LoopSearch.times, step: 5) { Text("Time") }
                            .tint(ForgeColor.trainingAccent).accessibilityValue(Text(verbatim: amount))
                    }
                }
                if hasMap {
                    WaysChipRow(label: String(localized: "Surface"), items: LoopWish.Ground.allCases.map { .init(id: $0.rawValue, title: LoopText.choice($0).words) },
                                chosen: search.ground.rawValue) { search.ground = LoopWish.Ground(rawValue: $0) ?? .any }
                    WaysChipRow(label: String(localized: "Up and down"), items: LoopWish.Hills.allCases.map { .init(id: $0.rawValue, title: LoopText.choice($0).words) },
                                chosen: search.hills.rawValue) { search.hills = LoopWish.Hills(rawValue: $0) ?? .any }
                }
            }
            ForgeCardButtons(first: hasMap ? String(localized: "Find loops from here") : LoopText.wishFind.words, tint: ForgeColor.trainingAccent, busy: search.phase == .searching, onFirst: find)
            Text(verbatim: (hasMap ? LoopText.method : LoopText.wishMethod).words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .onAppear { search.keepLengthPossible() }
    }

    private var amount: String { search.measure == .distance ? RaceUnits.distance(search.length * RaceUnits.unitM) : DurationText.words(search.minutes) }
    private func find() { Task { await search.find(for: session, repo: repo) } }
}
#endif
