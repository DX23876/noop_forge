#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// How used to heat the wearer is, counted from their sessions and the weather (`HeatBook`). The advice for now stands first, and
/// nothing here asks anybody to go out into the heat.
///
/// Analysis migration required: no.
struct ForgeHeatPage: View {
    @State private var page: HeatBook.Page?
    @State private var advice: HeatForm.Advice?
    /// Hours without weather, and whether to ask for it.
    @State private var missing = 0
    @State private var asks = false
    @State private var failed = false
    @State private var asksWeather = false
    @EnvironmentObject private var repo: Repository

    var body: some View {
        ForgePlainPage(title: AppPages.title(.heat), tab: .training, refresh: load) {
            if let page {
                if let advice, let words = HeatText.advice(advice) { adviceCard(words, strong: advice == .against) }
                ForgePagePhoto(name: WearerPicture.name("msg_heat_fountain"))
                stateCard(page)
                if missing > 0, let words = HeatText.missing(missing) {
                    VStack(alignment: .leading, spacing: 4) {
                        quiet(words)
                        if asks { WeatherAllowButton { asksWeather = true } }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                }
                if !page.questions.isEmpty { questions(page.questions) }
                ForEach(page.pulse, id: \.family) { change in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: HeatText.pulse(change).words).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                        if let reason = HeatText.pulseReason(change.direction) { quiet(reason) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                }
            }
            if failed { ForgeStateLine(.failed(retry: again)).forgeCard(radius: ForgeRadius.card, padding: 16) }
            else if page == nil { ForgeStateLine(.loading(lines: 5)).forgeCard(radius: ForgeRadius.card, padding: 16) }
        }
        .task { await load() }
        .sheet(isPresented: $asksWeather) {
            NavigationStack { PastWeatherConsentPage { yes in if yes { again() } else { asks = false } } }
        }
    }

    private func adviceCard(_ words: CatalogPhrase, strong: Bool) -> some View {
        Label { Text(verbatim: words.words).fixedSize(horizontal: false, vertical: true) } icon: {
            Image(systemName: strong ? "exclamationmark.triangle.fill" : "exclamationmark.triangle").foregroundStyle(strong ? ForgeColor.destructive : ForgeColor.text)
        }
        .font(strong ? ForgeFont.rowLabel : ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .accessibilityElement(children: .combine)
    }

    private func stateCard(_ page: HeatBook.Page) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: HeatText.title(page.state.phase).words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            if let line = HeatText.line(page.state, advice: advice ?? .none) {
                Text(verbatim: line.words).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            }
            if page.state.phase != .none {
                quiet(HeatText.days(page.state.heatDays14))
                chart(page.state)
            }
            quiet(HeatText.safety)
            Text(verbatim: HeatText.method.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            if page.sessions.contains(where: { $0.heat.sunEstimated }) {
                Text(verbatim: HeatText.sunEstimated.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func chart(_ state: HeatForm.State) -> some View {
        let points = state.course.compactMap { d in StudioDateText.localDate(d.day).map { TrendPoint(date: $0, value: d.form * 100) } }
        return TrendChart(points: points, gradient: Gradient(colors: [ForgeColor.trainingAccent.opacity(0.35), ForgeColor.trainingAccent]), valueRange: 0...100, height: 140,
                          valueFormat: Self.percent, accessibilityLabel: AppPages.title(.heat), yDomain: 0...100, yAxisLabel: Self.percent)
    }

    private static func percent(_ v: Double) -> String { (v / 100).formatted(.percent.precision(.fractionLength(0))) }

    private func questions(_ list: [HeatBook.Question]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: HeatText.ask.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            ForEach(list, id: \.startTs) { q in
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: "\(WorkoutSource.localizedDisplaySport(q.sport)), \(StudioDateText.dayOfMonth(q.day))").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    ForgeCardButtons(first: String(localized: "Yes"), second: String(localized: "No"), onFirst: { answer(true, q) }, onSecond: { answer(false, q) })
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func quiet(_ phrase: CatalogPhrase) -> some View {
        Text(verbatim: phrase.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func answer(_ hot: Bool, _ q: HeatBook.Question) {
        Task {
            guard let store = await repo.storeHandle() else { return }
            try? await HeatBook.answer(hot, for: WorkoutKey(deviceId: q.deviceId, startTs: q.startTs, sport: q.sport), store: store, now: WaysClock.now)
            await load()
        }
    }

    private func load() async {
        guard let store = await repo.storeHandle() else { failed = true; return }
        do {
            for _ in 0..<PastWeatherHours.passes {
                let gate = try await PastWeather.gate(store: store)
                let read = try await HeatBook.page(store: store, weather: gate.weather, now: WaysClock.now, timeZone: .current)
                advice = await HeatBook.now(read.state, store: store, now: WaysClock.now, timeZone: .current)
                guard !Task.isCancelled else { return }
                page = read
                missing = read.needs.count
                asks = gate.asks(read.needs)
                failed = false
                guard await PastWeatherHours.fetch(gate.needs(read.needs), store: store) else { return }
            }
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private func again() { Task { await load() } }
}
#endif
