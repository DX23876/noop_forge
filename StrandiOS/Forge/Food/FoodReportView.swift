#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// The food log as a printable report: how far back, what it will hold, and the button that makes the PDF.
struct FoodReportView: View {
    let model: ForgeFoodModel
    @EnvironmentObject private var repo: Repository
    @State private var days = 30
    @State private var content: FoodReport.Content?
    @State private var failed = false

    var body: some View {
        Form {
            Section {
                Picker("Period", selection: $days) {
                    ForEach(FoodReport.spans, id: \.self) { Text("\($0) days").tag($0) }
                }
                if let content {
                    LabeledContent("Logged days", value: "\(content.loggedDays) / \(content.days)")
                    if let energy = content.energy { LabeledContent("Average energy", value: FoodText.amount(energy.kcal, .energyKcal)) }
                }
            } footer: {
                Text("Averages, nutrients against their targets, ratios, your most logged foods and your weight, on two pages for your doctor or dietitian. The file is made on your phone; it leaves it only when you share it.")
            }
            Section {
                Button("Create PDF", systemImage: "doc.richtext", action: share)
                    .disabled((content?.loggedDays ?? 0) == 0)
                if failed { Text("The PDF could not be created.").font(ForgeFont.caption).foregroundStyle(ForgeColor.effort) }
            }
        }
        .navigationTitle("Food report")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: days) { content = await model.report(days: days, repo: repo) }
    }

    private func share() {
        guard let content else { return }
        let name = "NOOP-Food-\(content.from)-\(content.to).pdf"
        guard let url = FoodReportPDF.make(content, fileName: name) else { failed = true; return }
        failed = false
        FileExport.exportFile(at: url, suggestedName: name)
    }
}

/// The report's two A4 pages, drawn as vectors on the phone.
enum FoodReportPDF {
    static let size = CGSize(width: 595, height: 842)

    @MainActor static func make(_ content: FoodReport.Content, fileName: String) -> URL? {
        let url = NoopScratch.file(fileName)
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(url: url as CFURL), let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        for page in [AnyView(FoodReportSummaryPage(content: content)), AnyView(FoodReportNutrientPage(content: content))] {
            let renderer = ImageRenderer(content: page.frame(width: size.width, height: size.height, alignment: .topLeading)
                .background(StrandPalette.surfaceRaised)
                .environment(\.colorScheme, .light).environment(\.locale, AppLanguage.activeLocale))
            renderer.render { _, draw in
                pdf.beginPDFPage(nil)
                draw(pdf)
                pdf.endPDFPage()
            }
        }
        pdf.closePDF()
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    static func day(_ day: String) -> String {
        WeightSeries.date(forDay: day)?.formatted(.dateTime.day().month().year().locale(AppLanguage.activeLocale)) ?? day
    }
}

private struct FoodReportHeading: View {
    let title: LocalizedStringKey
    var body: some View { Text(title).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary).padding(.top, 8) }
}

private struct FoodReportLine: View {
    let label: String
    let value: String
    var note = ""
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: label)
            Spacer(minLength: 12)
            if !note.isEmpty { Text(verbatim: note).foregroundStyle(StrandPalette.textSecondary) }
            Text(verbatim: value).monospacedDigit().frame(minWidth: 90, alignment: .trailing)
        }
    }
}

private struct FoodReportSummaryPage: View {
    let content: FoodReport.Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Food report").font(StrandFont.title2)
            Text(verbatim: "\(FoodReportPDF.day(content.from)) – \(FoodReportPDF.day(content.to))").foregroundStyle(StrandPalette.textSecondary)
            Text("Logged on \(content.loggedDays) of \(content.days) days, \(content.completeDays) of them marked as complete. Averages count logged days only.")
                .fixedSize(horizontal: false, vertical: true)
            if content.estimatedShare >= 0.05 {
                Text("\(FoodText.percent(content.estimatedShare)) of the energy comes from estimated entries.")
            }
            if let energy = content.energy {
                FoodReportHeading(title: "Average per day")
                FoodReportLine(label: FoodText.nutrient(.energyKcal), value: FoodText.amount(energy.kcal, .energyKcal),
                               note: "\(FoodText.kcal(energy.lowKcal)) – \(FoodText.kcal(energy.highKcal))")
                macro(.proteinG, energy.proteinG, energy.proteinPercent)
                macro(.carbsG, energy.carbsG, energy.carbsPercent)
                macro(.fatG, energy.fatG, energy.fatPercent)
                if let net = content.nutrients.netCarbs, net.fiberKnown {
                    FoodReportLine(label: String(localized: "Carbohydrate with fibre"), value: FoodText.amount(net.withFiber, .carbsG))
                }
            }
            let ratios = content.nutrients.ratios.filter(\.enough)
            if !ratios.isEmpty {
                FoodReportHeading(title: "Ratios")
                ForEach(ratios) { FoodReportLine(label: FoodText.ratioName($0.kind), value: FoodText.ratio($0)) }
            }
            if let weight = content.weight {
                FoodReportHeading(title: "Weight")
                FoodReportLine(label: FoodReportPDF.day(weight.firstDay), value: DietText.weight(weight.firstKg))
                FoodReportLine(label: FoodReportPDF.day(weight.lastDay), value: DietText.weight(weight.lastKg))
            }
            if !content.foods.isEmpty {
                FoodReportHeading(title: "Most logged foods")
                ForEach(content.foods) { food in
                    FoodReportLine(label: String(food.name.prefix(60)), value: FoodText.percent(food.energyShare), note: String(localized: "\(food.days) days"))
                        .lineLimit(1)
                }
                Text("The percentage is the food's share of all logged energy.").font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            }
            Spacer(minLength: 0)
            FoodReportFooter()
        }
        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textPrimary).padding(36)
    }

    @ViewBuilder private func macro(_ nutrient: FoodNutrient, _ grams: Double?, _ percent: Double?) -> some View {
        if let grams {
            FoodReportLine(label: FoodText.nutrient(nutrient), value: FoodText.amount(grams, nutrient), note: percent.map { FoodText.percent($0 / 100) } ?? "")
        }
    }
}

private struct FoodReportNutrientPage: View {
    let content: FoodReport.Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Nutrients per day").font(StrandFont.title2)
            ForEach(FoodNutrientReport.groups, id: \.name) { group in
                Text(FoodText.group(group.name)).font(StrandFont.headline).padding(.top, 6)
                ForEach(group.nutrients.compactMap { n in content.nutrients.rows.first { $0.nutrient == n } }, id: \.nutrient) { row in
                    HStack(alignment: .firstTextBaseline) {
                        Text(verbatim: FoodText.nutrient(row.nutrient)).frame(width: 190, alignment: .leading)
                        Text(verbatim: FoodText.amount(row.average, row.nutrient)).monospacedDigit().frame(width: 90, alignment: .trailing)
                        Text(verbatim: target(row)).foregroundStyle(StrandPalette.textSecondary).frame(width: 130, alignment: .trailing)
                        Spacer(minLength: 0)
                        Text(verbatim: FoodText.percent(row.coverage)).foregroundStyle(StrandPalette.textSecondary)
                    }
                    .lineLimit(1)
                }
            }
            Text("Columns: average per logged day, target, and how much of the logged energy came from foods that state the nutrient. Below 70 percent the average is too low to judge. An asterisk marks a target set by the user; the others are the reference intakes of EFSA and WHO for adults.")
                .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            let supplemented = content.nutrients.rows.filter { $0.supplementAverage > 0 }
            if !supplemented.isEmpty {
                let list = supplemented.map { "\(FoodText.nutrient($0.nutrient)) \(FoodText.amount($0.supplementAverage, $0.nutrient))" }
                Text("From supplements, included above: \(list.joined(separator: ", ")).")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            FoodReportFooter()
        }
        .font(StrandFont.caption).foregroundStyle(StrandPalette.textPrimary).padding(36)
    }

    private func target(_ row: FoodNutrientReport.Row) -> String {
        guard let reference = row.reference else { return "–" }
        return (reference.kind == .atLeast ? "≥ " : "≤ ") + FoodText.amount(reference.amount, row.nutrient)
            + (reference.source == FoodNutrientTargets.ownSource ? " *" : "")
    }
}

private struct FoodReportFooter: View {
    var body: some View {
        Text("Made with NOOP Forge from the user's own food log. Not a medical device, no diagnosis.")
            .font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
    }
}
#endif
