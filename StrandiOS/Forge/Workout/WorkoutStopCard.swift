#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign
import WhoopStore

/// "Did you forget to stop?": where the workout probably ended, and the three answers. It stands on the summary and on the workout's own page
/// until it is answered, and nothing is celebrated before that. Nothing is cut without a tap. Package W1.
///
/// Analysis migration required: no.
struct WorkoutStopCard: View {
    @FollowsSettings private var followed
    let row: WorkoutRow
    let stop: ForgottenStop.Suggestion
    /// The row in force after the answer: the shorter workout, or the same one.
    let answered: (WorkoutRow) -> Void
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var intelligence: IntelligenceEngine
    @State private var busy = false
    @State private var failure: String?
    @State private var choosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: StopText.title.words).font(ForgeFont.bodyStrong).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            Text(verbatim: StopText.line(stop).words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: StopText.end.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                Spacer(minLength: 12)
                Text(verbatim: AppClock.hourMinute(unix: stop.endTs)).font(ForgeFont.bodyStrong).monospacedDigit().foregroundStyle(ForgeColor.text)
            }
            .accessibilityElement(children: .combine)
            if !stop.motionKnown {
                Text(verbatim: StopText.unsure.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            if let failure { Text(verbatim: failure).font(ForgeFont.caption).foregroundStyle(ForgeColor.text) }
            ForgeCardButtons(first: StopText.shorten.words, second: StopText.keep.words, tint: ForgeColor.trainingAccent, busy: busy, onFirst: shorten, onSecond: keep)
            Button { choosing = true } label: {
                Text(verbatim: StopText.choose.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(busy)
        }
        .fixedSize(horizontal: false, vertical: true)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .sheet(isPresented: $choosing) { WorkoutSpanSheet(row: row, suggestedEnd: stop.endTs, changed: answered) }
    }

    private func shorten() {
        act { try await repo.shortenWorkout(row, from: row.startTs, to: stop.endTs, intelligence: intelligence) }
    }

    private func keep() {
        act { try await repo.keepWorkoutEnd(row); return row }
    }

    private func act(_ work: @escaping () async throws -> WorkoutRow) {
        busy = true; failure = nil
        Task {
            do { let now = try await work(); busy = false; answered(now) } catch {
                busy = false
                failure = WorkoutSpanSheet.sentence(error)
            }
        }
    }
}

/// The card where it is due, for a page that shows one workout: reads by itself and takes no room without a question.
struct WorkoutStopSlot: View {
    let row: WorkoutRow
    var lastActionTs: Int?
    let changed: (WorkoutRow) -> Void
    @EnvironmentObject private var repo: Repository
    @State private var stop: ForgottenStop.Suggestion?
    @State private var shortened = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let stop {
                WorkoutStopCard(row: row, stop: stop) { now in
                    self.stop = nil
                    if now != row { changed(now) }
                }
            }
            if shortened {
                Text(verbatim: SpanText.shortened.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // A reading that fails leaves the page as it is: the question is an offer, never a gap in the workout.
        .task(id: "\(row.startTs)|\(row.endTs)|\(row.sport)") {
            stop = PageReady.restoreWorkout ? (try? await repo.forgottenStop(row, lastActionTs: lastActionTs)) ?? nil : nil
            shortened = (try? await repo.spanState(row))?.isShortened ?? false
        }
    }
}
#endif
