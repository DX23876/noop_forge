#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// "How was it?" on the summary of a recorded workout, when it stands for a run of the programme with walking breaks. Draws
/// nothing for any other workout. A missed answer holds nothing up: the plan's page asks once more.
///
/// Analysis migration required: no.
struct RunWalkCheck: View {
    let row: WorkoutRow
    /// The recording is in the store; before that nothing can be read or written for it.
    let saved: Bool
    @EnvironmentObject private var repo: Repository
    @StateObject private var studio = StudioController()
    @State private var ask: StudioController.RunWalkAsk?
    @State private var busy = false
    @State private var failed = false

    private var day: String { Repository.localDayKey(Date(timeIntervalSince1970: TimeInterval(row.startTs))) }

    var body: some View {
        Group {
            if let ask { RunWalkAskCard(ask: ask, busy: busy, failed: failed) { answer in Task { await give(answer, to: ask) } } }
        }
        .taskEvenWhileEmpty(id: saved) {
            guard PageReady.runWalk, saved else { return }
            await studio.load(repo: repo)
            ask = await studio.runWalkAsk(day: day, sport: row.sport, repo: repo)
        }
    }

    private func give(_ answer: LadderProgress.Outcome, to ask: StudioController.RunWalkAsk) async {
        busy = true
        defer { busy = false }
        do {
            try await studio.answerRunWalk(week: ask.week, sessionId: ask.session.id, seconds: Int(row.durationS ?? Double(row.endTs - row.startTs)),
                                           distanceM: row.distanceM, answer: answer, repo: repo)
            failed = false
            self.ask = await studio.runWalkAsk(day: day, sport: row.sport, repo: repo)
        } catch { failed = true }
    }
}
#endif
