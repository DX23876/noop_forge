#if os(iOS)
import SwiftUI
import StrandDesign
import WhoopStore

/// A best time or a medal the finished workout brought, as one line on its summary (`AfterWorkout`). Nothing at all without
/// news, while the app asks whether the stop was forgotten, while celebrations are off, and with the badges switched off.
///
/// Analysis migration required: no.
struct MedalLine: View {
    let row: WorkoutRow
    /// The recording is in the store; before that nothing can be read or written for it.
    let saved: Bool
    @WatchedRepository() private var repo: Repository
    @State private var news: AfterWorkoutNews?

    var body: some View {
        // Always there, however small: an empty view would never start the reading.
        VStack(spacing: 0) {
            if let news {
                NavigationLink { GoalBadgesView() } label: {
                    HStack(spacing: 12) {
                        if let medal = news.medal, let step = medal.steps.first {
                            MedalFace(series: medal, step: step).frame(width: 72, height: 72)
                        } else {
                            Image(systemName: "stopwatch.fill").font(ForgeFont.section).foregroundStyle(ForgeColor.trainingAccent)
                                .frame(width: 40).accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: news.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            Text(verbatim: news.detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
                    }
                    .forgeCard(padding: 12)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .transition(.opacity)
            }
        }
        .task(id: saved) {
            guard saved, PageReady.medals, GoalPrefs.motivationEnabled else { return }
            // The way of a run is worked through right after it is saved, and its best times stand on that: once more a little later.
            for wait in [0, 4] {
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                if let read = try? await YearSportReader.news(repo, row: row) {
                    withAnimation(.easeOut(duration: 0.2)) { news = read }
                    return
                }
            }
        }
    }
}
#endif
