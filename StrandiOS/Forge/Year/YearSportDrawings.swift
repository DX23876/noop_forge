#if os(iOS)
import SwiftUI

/// A photo whose subject stands on the right, filling whatever room its words take: the right side stays in the picture.
///
/// Analysis migration required: no.
struct YearSportPhoto: View {
    let name: String
    /// The dark side under the words: from the left on a wide picture, from below on a tall one.
    var fromBelow = false

    var body: some View {
        Color.black // theme-ok: the shade under white words on a photo
            .overlay(alignment: .trailing) { Image(name).resizable().scaledToFill() }
            .clipped()
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.82), location: 0), .init(color: .black.opacity(0.55), location: 0.45),
                                       .init(color: .black.opacity(0.08), location: 1)],
                               startPoint: fromBelow ? .bottom : .leading, endPoint: fromBelow ? .top : .trailing)
            }
            .accessibilityHidden(true)
    }
}

/// The drawing of a year's card: bars or a curve over the months, the days as squares, or a list. The shares come from
/// `YearSportDeck`; nothing is worked out here.
struct YearSportDrawing: View {
    let card: YearSportDeck.Card
    /// Rows shown; the rest waits behind "Show all" on the page and is left out on a picture.
    var limit = 5
    var height: CGFloat = 140

    var body: some View {
        if let chart = card.chart { YearSportChart(chart: chart, height: height, spoken: card.spoken) }
        if !card.grid.isEmpty { YearSportGrid(lines: card.grid, spoken: card.spoken ?? card.value ?? "") }
        if !card.rows.isEmpty { YearSportRows(rows: Array(card.rows.prefix(limit))) }
    }
}

struct YearSportChart: View {
    let chart: YearSportDeck.Chart
    var height: CGFloat = 140
    let spoken: String?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 4) {
                ZStack {
                    VStack(spacing: 0) {
                        ForEach(Array(chart.axis.enumerated()), id: \.offset) { index, _ in
                            if index > 0 { Spacer(minLength: 0) }
                            Rectangle().fill(ForgeColor.separator).frame(height: 0.5)
                        }
                    }
                    if chart.kind == "curve" { curve } else { bars }
                }
                .frame(height: height)
                HStack(spacing: 0) {
                    ForEach(Array(chart.bars.enumerated()), id: \.offset) { _, bar in
                        // Wider than a narrow bar's column, so an hour under every sixth bar stays whole.
                        Text(verbatim: bar.label).font(ForgeFont.axis).foregroundStyle(ForgeColor.secondary)
                            .fixedSize().frame(minWidth: 0, maxWidth: .infinity)
                    }
                }
            }
            VStack(alignment: .trailing, spacing: 0) {
                ForEach(Array(chart.axis.enumerated()), id: \.offset) { index, mark in
                    if index > 0 { Spacer(minLength: 0) }
                    Text(verbatim: mark).font(ForgeFont.axis).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken ?? ""))
        .accessibilityHidden(spoken == nil)
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: chart.bars.count > 12 ? 2 : 5) {
            ForEach(Array(chart.bars.enumerated()), id: \.offset) { _, bar in
                RoundedRectangle(cornerRadius: 3, style: .continuous) // theme-ok: the end of a drawn bar
                    .fill(bar.strong ? ForgeColor.trainingAccent : ForgeColor.trainingData.opacity(0.45))
                    .frame(maxWidth: 24)
                    .frame(height: bar.share.map { $0 > 0 ? max(3, height * $0) : 0 } ?? 0)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    /// Month after month where both are known; a month without data breaks the line instead of being guessed.
    private var curve: some View {
        Canvas { context, size in
            let step = size.width / CGFloat(max(chart.bars.count, 1))
            func point(_ i: Int) -> CGPoint? {
                chart.bars[i].share.map { CGPoint(x: step * (CGFloat(i) + 0.5), y: size.height * (1 - $0)) }
            }
            var line = Path()
            for i in chart.bars.indices {
                guard let p = point(i) else { continue }
                if i > 0, point(i - 1) != nil { line.addLine(to: p) } else { line.move(to: p) }
            }
            context.stroke(line, with: .color(ForgeColor.trainingAccent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            for p in chart.bars.indices.compactMap(point) {
                context.fill(Path(ellipseIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7)), with: .color(ForgeColor.trainingAccent))
            }
        }
    }
}

/// Every day, or every week, as a square: filled where there was training, faint where not, only outlined where nothing is known.
struct YearSportGrid: View {
    let lines: [YearSportDeck.Line]
    let spoken: String

    private var columns: Int { lines.map(\.cells.count).max() ?? 1 }
    private var labelled: Bool { lines.contains { !$0.label.isEmpty } }

    var body: some View {
        let lead: CGFloat = labelled ? 2 : 0
        Canvas { context, size in
            let step = size.width / (CGFloat(columns) + lead), side = step * 0.8
            for (row, line) in lines.enumerated() {
                let y = CGFloat(row) * step
                if labelled {
                    context.draw(Text(verbatim: line.label).font(.system(size: step * 0.95, weight: .medium)).foregroundColor(ForgeColor.secondary), // theme-ok: sized by the drawn squares
                                 at: CGPoint(x: 0, y: y + side / 2), anchor: .leading)
                }
                for (column, cell) in line.cells.enumerated() {
                    let square = Path(roundedRect: CGRect(x: (CGFloat(column) + lead) * step, y: y, width: side, height: side), cornerRadius: side * 0.25)
                    switch cell {
                    case "1": context.fill(square, with: .color(ForgeColor.trainingAccent))
                    case "0": context.fill(square, with: .color(ForgeColor.fill))
                    default: context.stroke(square, with: .color(ForgeColor.separator), lineWidth: 0.5)
                    }
                }
            }
        }
        .aspectRatio((CGFloat(columns) + lead) / CGFloat(max(lines.count, 1)), contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }
}

struct YearSportRows: View {
    let rows: [YearSportDeck.Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            words(row)
                            Spacer(minLength: 0)
                            value(row)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            words(row)
                            value(row)
                        }
                    }
                    if let share = row.share {
                        GeometryReader { geo in
                            Capsule().fill(ForgeColor.trainingAccent).frame(width: max(4, geo.size.width * share))
                        }
                        .frame(height: 4)
                        .accessibilityHidden(true)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func words(_ row: YearSportDeck.Row) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: row.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
            if let detail = row.detail { Text(verbatim: detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            if let mark = row.mark { Text(verbatim: mark).font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.trainingAccent.legibleText) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func value(_ row: YearSportDeck.Row) -> some View {
        if let value = row.value {
            Text(verbatim: value).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text).lineLimit(1)
        }
    }
}
#endif
