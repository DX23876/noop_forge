#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore

/// What one workout brought, right after it: the question whether the stop was forgotten, else the best time. One card speaks, not three
/// (`AfterWorkout`). The medal is a line of its own (`MedalLine`). Package W1.
///
/// Analysis migration required: no.
struct WorkoutAfterCard: View {
    @FollowsSettings private var followed
    let row: WorkoutRow
    let answer: AfterWorkout.Answer
    let changed: (WorkoutRow) -> Void

    var body: some View {
        if let stop = answer.stop { WorkoutStopCard(row: row, stop: stop, answered: changed) } else if let best = answer.bests.first {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your best time").font(ForgeFont.bodyStrong).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                Text(verbatim: RaceUnits.clock(best.seconds)).font(ForgeFont.figure(34)).monospacedDigit().foregroundStyle(ForgeColor.text)
                Text(verbatim: String(localized: "over \(RaceUnits.distance(best.distanceM))")).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                if answer.bests.count > 1 {
                    Text(verbatim: String(localized: "Also your best over \(answer.bests.dropFirst().map { RaceUnits.distance($0.distanceM) }.formatted(.list(type: .and).locale(AppLanguage.activeLocale)))"))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
            .accessibilityElement(children: .combine)
        }
    }

    /// nil when it could not be read: the summary then shows what it always showed.
    @MainActor static func read(_ row: WorkoutRow, repo: Repository) async -> AfterWorkout.Answer? {
        guard let store = await repo.storeHandle(), let key = await SessionMeasures.key(startTs: row.startTs, sport: row.sport, store: store) else { return nil }
        // The medals come with their package (`PageReady.medals`), which syncs them and shows them in `MedalLine`.
        return try? await AfterWorkout.read(key, source: row.source, medals: [], quiet: repo.trainingGuidance?.safety.noCelebrations ?? false, reader: repo.storeReader(store),
                                            dismissed: repo.dismissedDetectedWorkoutSpans, timeZone: .current)
    }
}
#endif
