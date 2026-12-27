#if os(iOS)
import SwiftUI
import StrandCore

/// The one question about the weather of past workouts, asked by the heat form and by "Are you getting fitter?" when weather
/// is missing and nobody was asked yet (`PastWeather.gate`). The switch under Weather takes the answer back.
///
/// Analysis migration required: no.
struct PastWeatherConsentPage: View {
    /// Answered and stored; the page reads again.
    let onAnswer: (Bool) -> Void
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ForgeConsentPage(title: PastWeatherText.title.words, text: PastWeatherText.text.words,
                         source: ("Open-Meteo", URL(string: "https://open-meteo.com")!),
                         yes: PastWeatherText.yes.words, no: PastWeatherText.no.words,
                         takenBack: String(localized: "You can change this under Your data, Weather."),
                         onYes: { answer(true) }, onNo: { answer(false) })
    }

    private func answer(_ yes: Bool) {
        Task {
            await PastWeatherConsent.answer(yes, repo: repo)
            onAnswer(yes)
            dismiss()
        }
    }
}

@MainActor
enum PastWeatherConsent {
    static func answer(_ yes: Bool, repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        try? await PastWeather.setConsent(yes, store: store)
        if !yes { PastWeatherHours.deleteAll() }
    }
}
#endif
