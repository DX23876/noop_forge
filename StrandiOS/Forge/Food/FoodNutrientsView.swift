#if os(iOS)
import SwiftUI
import StrandCore

/// Every nutrient of the last seven logged days against its reference, grouped, with what it came from.
struct FoodNutrientsView: View {
    let week: FoodNutrientReport.Report
    let day: FoodNutrientReport.Report
    let model: ForgeFoodModel
    @EnvironmentObject private var repo: Repository
    @State private var targetFor: FoodNutrient?
    @State private var richestIn: FoodNutrient?
    @State private var scrolledPast = false
    @State private var span: Span = .week
    @State private var showRecommendations = false

    enum Span: String, CaseIterable { case day, week }

    private var report: FoodNutrientReport.Report { span == .week ? week : day }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForgeDetailHeader(overline: nil, title: String(localized: "Nutrients"), scrolledPast: $scrolledPast)
                Picker("Span", selection: $span) {
                    Text("This day").tag(Span.day)
                    Text("Last 7 days").tag(Span.week)
                }
                .pickerStyle(.segmented)
                ForEach(FoodNutrientReport.groups, id: \.name) { group in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(FoodText.group(group.name)).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                            .padding(.bottom, 4)
                        ForEach(rows(group.nutrients), id: \.nutrient) { row in
                            Divider()
                            FoodNutrientRow(row: row, pinned: model.pinned.contains(row.nutrient))
                                .contextMenu {
                                    Button(model.pinned.contains(row.nutrient) ? "Unpin from the Food page" : "Pin to the Food page",
                                           systemImage: model.pinned.contains(row.nutrient) ? "pin.slash" : "pin") {
                                        model.togglePin(row.nutrient)
                                    }
                                    Button("Foods with the most of it", systemImage: "list.number") { richestIn = row.nutrient }
                                    if FoodNutrientTargets.settable.contains(row.nutrient) {
                                        Button("Set your own target", systemImage: "target") { targetFor = row.nutrient }
                                    }
                                }
                        }
                    }
                    .forgeCard()
                }
                FoodRatiosCard(report: report)
                VStack(alignment: .leading, spacing: 0) {
                    link("Foods by nutrient", "list.number") { FoodRichestView(nutrient: .fiberG) }
                    Divider()
                    link("My food charts", "chart.xyaxis.line") { FoodChartsView().environmentObject(repo) }
                    Divider()
                    link("Food report as PDF", "doc.richtext") { FoodReportView(model: model).environmentObject(repo) }
                }
                .forgeCard()
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail).padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .today))
        .forgeDetailBar(title: String(localized: "Nutrients"), showsTitle: scrolledPast)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("What the recommendations are based on", systemImage: "info.circle", action: openRecommendations)
                    .labelStyle(.iconOnly)
            }
        }
        .sheet(item: $targetFor) { FoodTargetSheet(nutrient: $0, model: model).environmentObject(repo) }
        .navigationDestination(item: $richestIn) { FoodRichestView(nutrient: $0) }
        .sheet(isPresented: $showRecommendations) { FoodRecommendationsSheet(report: week) }
    }

    private func link<Page: View>(_ title: LocalizedStringKey, _ symbol: String, @ViewBuilder page: @escaping () -> Page) -> some View {
        NavigationLink(destination: page) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(ForgeColor.food).frame(width: 24).accessibilityHidden(true)
                Text(title).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func openRecommendations() { showRecommendations = true }

    private func rows(_ nutrients: [FoodNutrient]) -> [FoodNutrientReport.Row] {
        nutrients.compactMap { n in report.rows.first { $0.nutrient == n } }
    }
}

extension FoodNutrient: @retroactive Identifiable {
    public var id: String { rawValue }
}
#endif
