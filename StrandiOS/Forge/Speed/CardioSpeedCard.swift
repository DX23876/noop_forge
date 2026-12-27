#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// On Endurance, where "Your running times" stood: the answer in one sentence and the way to the page "Speed and best times", and under
/// it the heat form, only while there is one.
///
/// Analysis migration required: no.
struct CardioSpeedCard: View {
    @State private var answer: String?
    @State private var heat: HeatForm.State?
    @EnvironmentObject private var repo: Repository

    var body: some View {
        ForgeGroup {
            NavigationLink(destination: ForgeSpeedPage()) {
                ForgeRow(systemImage: "stopwatch", tint: ForgeColor.trainingAccent, title: AppPages.title(.speed), subtitle: answer, plainMark: true)
            }
            .buttonStyle(.plain)
            if let heat, heat.phase != .none {
                ForgeRowDivider(inset: 56)
                NavigationLink(destination: ForgeHeatPage()) {
                    ForgeRow(systemImage: "thermometer.sun", tint: ForgeColor.trainingAccent, title: HeatText.title(heat.phase).words, subtitle: HeatText.days(heat.heatDays14).words,
                             plainMark: true)
                }
                .buttonStyle(.plain)
            }
        }
        .task(id: repo.refreshSeq) { await load() }
    }

    private func load() async {
        guard let store = await repo.storeHandle() else { return }
        let profile = await AthleteModelPass.latest(store: store) ?? AthleteProfile(computedFor: WaysClock.today)
        if let fitness = try? await SpeedBook.fitness(store: store, profile: profile, onMedication: TrainingSafetyPrefs.load().pulseMedication == true,
                                                      now: WaysClock.now, timeZone: .current) {
            let bests = try? await RouteBook.bests(.running, store: store, timeZone: .current)
            answer = SpeedBook.answer(fitness, bests: bests) { RouteText.distance($0).words }.words
        }
        for _ in 0..<2 {
            guard let gate = try? await PastWeather.gate(store: store),
                  let page = try? await HeatBook.page(store: store, weather: gate.weather, now: WaysClock.now, timeZone: .current), !Task.isCancelled else { return }
            heat = page.state
            guard await PastWeatherHours.fetch(gate.needs(page.needs), store: store) else { return }
        }
    }
}
#endif
