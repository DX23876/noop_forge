#if os(iOS)
import SwiftUI
import StrandCore

/// The weather's two switches (Settings, Your data): the forecast for races and plans, and the hours of workouts that were.
/// Each is off until the wearer said yes; off again, nothing more is asked.
///
/// Analysis migration required: no.
struct WeatherSettingsView: View {
    @EnvironmentObject private var repo: Repository
    @State private var on = false
    @State private var past = false
    @State private var read = false

    var body: some View {
        Form {
            Section {
                Toggle(String(localized: "Read the weather"), isOn: Binding { on } set: { set($0) }).disabled(!read)
            } footer: { Text(RacePage.consentInfo) }
            .listRowBackground(ForgeColor.card)
            Section {
                Toggle(String(localized: "Weather of past workouts"), isOn: Binding { past } set: { setPast($0) }).disabled(!read)
            } footer: {
                Text(verbatim: PastWeatherText.text.words + (past || !read ? "" : " " + PastWeatherText.off.words))
            }
            .listRowBackground(ForgeColor.card)
            Section { Text(RaceText.source).foregroundStyle(ForgeColor.secondary) }.listRowBackground(ForgeColor.card)
        }
        .scrollContentBackground(.hidden)
        .background(ForgeColor.canvas.ignoresSafeArea())
        .navigationTitle(String(localized: "Weather"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard let store = await repo.storeHandle() else { return }
            on = await RaceWeatherKeeper.consent(store) == true
            past = ((try? await PastWeather.consent(store)) ?? nil) == true
            read = true
        }
    }

    private func setPast(_ value: Bool) {
        past = value
        Task { await PastWeatherConsent.answer(value, repo: repo) }
    }

    private func set(_ value: Bool) {
        on = value
        Task {
            guard let store = await repo.storeHandle() else { return }
            await RaceWeatherKeeper.setConsent(value, store: store)
        }
    }
}
#endif
