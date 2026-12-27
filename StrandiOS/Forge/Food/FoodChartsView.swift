#if os(iOS)
import SwiftUI
import Charts
import StrandAnalytics
import StrandCore

/// The wearer's own charts: a nutrient per day and, on its own axis under it, another nutrient or a measure. Two plots
/// that share their days instead of one with two scales, so no crossing of lines is mistaken for a meeting.
struct FoodChartsView: View {
    @State private var charts = FoodChartPrefs.saved
    @State private var adding = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if charts.isEmpty {
                    ContentUnavailableView {
                        Label("No charts yet", systemImage: "chart.xyaxis.line")
                    } description: {
                        Text("Put a nutrient next to your weight, your sleep or another nutrient.")
                    }
                }
                ForEach(charts) { chart in
                    FoodChartCard(chart: chart)
                        .contextMenu { Button("Delete chart", systemImage: "trash", role: .destructive) { remove(chart) } }
                }
                if !charts.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Two lines moving together do not show that one causes the other.")
                        Text("Hold a chart to delete it.")
                    }
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 16)
        }
        .background(ForgeBackground(tab: .today))
        .navigationTitle("My food charts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("New chart", systemImage: "plus") { adding = true } }
        }
        .sheet(isPresented: $adding) { FoodChartEditor(save: add) }
    }

    private func add(_ chart: FoodChart) {
        charts.removeAll { $0 == chart }
        charts.insert(chart, at: 0)
        charts = Array(charts.prefix(FoodChart.maxSaved))
        FoodChartPrefs.save(charts)
    }
    private func remove(_ chart: FoodChart) {
        charts.removeAll { $0 == chart }
        FoodChartPrefs.save(charts)
    }
}

/// One chart: its two titles with their means, and the two plots.
struct FoodChartCard: View {
    let chart: FoodChart
    @EnvironmentObject private var repo: Repository
    @State private var content: FoodChart.Content?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                Text("\(chart.days) days").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            if let content {
                plot(FoodText.nutrient(chart.nutrient), content.first, content.firstMean.map { FoodText.amount($0, chart.nutrient) }, tint: ForgeColor.food)
                if let beside = chart.beside.flatMap(FoodChart.Beside.init(key:)) {
                    plot(FoodChartText.name(beside), content.second, content.secondMean.map { FoodChartText.value($0, beside) }, tint: ForgeColor.accent)
                }
                if content.weekly { Text("Each point is the mean of a week.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                if content.incompleteDays > 0 {
                    Text("Days left out because too few of their foods state it: \(content.incompleteDays)").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .forgeCard()
        .task(id: chart) { await load() }
    }

    private var title: String {
        [FoodText.nutrient(chart.nutrient), chart.beside.flatMap(FoodChart.Beside.init(key:)).map(FoodChartText.name)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder private func plot(_ name: String, _ points: [FoodChart.Point], _ mean: String?, tint: Color) -> some View {
        let dated = points.compactMap { point in WeightSeries.date(forDay: point.day).map { (date: $0, value: point.value) } }
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name).font(ForgeFont.caption.weight(.semibold)).foregroundStyle(tint)
                Spacer(minLength: 8)
                if let mean { Text("Average \(mean)").font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary) }
            }
            if dated.count < 2 {
                Text("Not enough data").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Chart(points) { point in
                    LineMark(x: .value("Day", WeightSeries.date(forDay: point.day) ?? .now), y: .value(name, point.value))
                        .foregroundStyle(tint)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                .chartXScale(domain: domain)
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
                .frame(height: 110)
                .spokenChart(name, .dated(dated), as: .number(decimals: 1))
            }
        }
    }

    /// Both plots over the whole span, so a day stands under itself.
    private var domain: ClosedRange<Date> {
        let from = content.flatMap { WeightSeries.date(forDay: $0.from) } ?? .now, to = content.flatMap { WeightSeries.date(forDay: $0.to) } ?? .now
        return from...max(from, to)
    }

    private func load() async {
        guard let store = await repo.storeHandle() else { return }
        content = await FoodChart.content(chart, reader: repo.storeReader(store), dailyRows: repo.days, today: Repository.logicalDayKey(.now))
    }
}

/// Puts a chart together: the nutrient, what stands beside it, and how far back.
struct FoodChartEditor: View {
    let save: (FoodChart) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var nutrient = FoodNutrient.energyKcal
    @State private var beside: FoodChart.Beside? = .measure(.weight)
    @State private var days = 90

    var body: some View {
        NavigationStack {
            Form {
                Picker("Nutrient", selection: $nutrient) {
                    ForEach(FoodChart.nutrients, id: \.self) { Text(FoodText.nutrient($0)).tag($0) }
                }
                .pickerStyle(.navigationLink)
                Picker("Next to it", selection: $beside) {
                    Text("Nothing").tag(FoodChart.Beside?.none)
                    Section("Measures") {
                        ForEach(FoodChart.Measure.allCases, id: \.self) { Text(FoodChartText.name(.measure($0))).tag(FoodChart.Beside?.some(.measure($0))) }
                    }
                    Section("Nutrients") {
                        ForEach(FoodChart.nutrients.filter { $0 != nutrient }, id: \.self) { Text(FoodText.nutrient($0)).tag(FoodChart.Beside?.some(.nutrient($0))) }
                    }
                }
                .pickerStyle(.navigationLink)
                Picker("Period", selection: $days) {
                    ForEach(FoodChart.spans, id: \.self) { Text("\($0) days").tag($0) }
                }
            }
            .navigationTitle("New chart")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let same = beside == .nutrient(nutrient)
                        save(FoodChart(nutrient: nutrient, beside: same ? nil : beside, days: days))
                        dismiss()
                    }
                }
            }
        }
    }
}

enum FoodChartText {
    static func name(_ beside: FoodChart.Beside) -> String {
        switch beside {
        case .nutrient(let n): FoodText.nutrient(n)
        case .measure(let m):
            switch m {
            case .weight: String(localized: "Weight")
            case .recovery: String(localized: "Charge")
            case .hrv: String(localized: "Heart rate variability")
            case .rhr: String(localized: "Resting heart rate")
            case .sleep: String(localized: "Sleep")
            case .strain: String(localized: "Effort")
            case .steps: String(localized: "Steps")
            }
        }
    }

    static func value(_ value: Double, _ beside: FoodChart.Beside) -> String {
        func number(_ digits: Int) -> String { value.formatted(.number.precision(.fractionLength(0...digits)).locale(AppLanguage.activeLocale)) }
        switch beside {
        case .nutrient(let n): return FoodText.amount(value, n)
        case .measure(let m):
            switch m {
            case .weight: return DietText.weight(value)
            case .recovery: return "\(number(0)) %"
            case .hrv: return "\(number(0)) ms"
            case .rhr: return "\(number(0)) bpm"
            case .sleep: return "\(Int(value) / 60) h \(Int(value) % 60) min"
            case .strain: return number(1)
            case .steps: return number(0)
            }
        }
    }
}
#endif
