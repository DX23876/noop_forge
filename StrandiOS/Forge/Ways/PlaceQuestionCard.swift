#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining
import WhoopStore

/// "Many of your workouts start here. Is this place private?": the core found the place, the wearer decides, and is not asked
/// about it again. The map shows the wearer which place is meant and leaves the phone nowhere.
struct PlaceQuestionCard: View {
    let question: ShareBook.Question
    /// Told once the answer is kept.
    let onAnswered: () -> Void
    @State private var busy = false
    @State private var failed = false
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: question.text.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            ForgeWayMap(ways: [], circle: .init(center: RouteFix(lat: question.spot.lat, lon: question.spot.lon).coordinate, meters: question.radiusM), height: 180,
                        spoken: String(localized: "Map of the place where you often start"))
            Text(verbatim: ShareText.what.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            if failed { Text("That was not saved. Try again.").font(ForgeFont.body).foregroundStyle(ForgeColor.text) }
            ForgeCardButtons(first: ShareText.yes.words, second: ShareText.no.words, busy: busy, onFirst: { answer(isPrivate: true) }, onSecond: { answer(isPrivate: false) })
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func answer(isPrivate: Bool) {
        busy = true
        Task {
            defer { busy = false }
            do {
                guard let store = await repo.storeHandle() else { failed = true; return }
                let at = question.spot
                if isPrivate {
                    _ = try await WayBook.savePlace(name: String(localized: "Where I often start"), lat: at.lat, lon: at.lon, radiusM: question.radiusM, store: store, now: WaysClock.now)
                } else {
                    try await ShareBook.notPrivate(lat: at.lat, lon: at.lon, store: store, now: WaysClock.now)
                }
                failed = false
                onAnswered()
            } catch { failed = true }
        }
    }
}
#endif
