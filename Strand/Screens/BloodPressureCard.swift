import Charts
import StrandDesign
import SwiftUI
import WhoopStore

/// Blood pressure on the Health records page: both numbers of every reading over time on one mmHg axis, and on the
/// iPhone the switch that reads them from Apple Health. The numbers are shown, never judged here.
struct BloodPressureCard: View {
    @EnvironmentObject private var repo: Repository
    @State private var course = BloodPressureCourse(readings: [])
    @State private var span: Span = .quarter
    @State private var spanChosen = false
    @StateObject private var reader = ChartReader()
    #if os(iOS)
    @State private var on = BloodPressureImport.isOn
    @State private var busy = false
    @State private var outcome: BloodPressureImport.Outcome?
    #endif

    enum Span: Int, CaseIterable, Hashable {
        case month = 30, quarter = 90, year = 365, all = 0
        var label: String {
            switch self {
            case .month: return String(localized: "30 days")
            case .quarter: return String(localized: "90 days")
            case .year: return String(localized: "1 year")
            case .all: return String(localized: "All")
            }
        }
    }

    var body: some View {
        Group {
            if showsCard {
                NoopCard {
                    VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                        Text("Blood pressure").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                        if !course.readings.isEmpty { chartBlock }
                        #if os(iOS)
                        if BloodPressureImport.isAvailable { importRow }
                        #endif
                    }
                }
            }
        }
        .taskEvenWhileEmpty(id: repo.refreshSeq) { await load() }
        #if os(iOS)
        .taskEvenWhileEmpty { if on { outcome = await BloodPressureImport.refresh(repo: repo) } }
        #endif
    }

    private var showsCard: Bool {
        #if os(iOS)
        return !course.readings.isEmpty || BloodPressureImport.isAvailable
        #else
        return !course.readings.isEmpty
        #endif
    }

    private func load() async {
        guard let store = await repo.storeHandle(),
              let next = try? await store.bloodPressureCourse(deviceId: repo.deviceId) else { return }
        course = next
        // Until the wearer picks a span, the page opens on one that shows a course.
        if !spanChosen { span = [Span.quarter, .year].first { course(in: $0).readings.count > 1 } ?? .all }
    }

    private func course(in span: Span) -> BloodPressureCourse {
        guard span != .all, let start = Calendar.current.date(byAdding: .day, value: -span.rawValue, to: Date()) else { return course }
        let from = Repository.localDayKey(start)
        return BloodPressureCourse(readings: course.readings.filter { $0.day >= from })
    }

    // MARK: - Chart

    @ViewBuilder private var chartBlock: some View {
        let shown = course(in: span)
        let spots = self.spots(shown)
        ChartReadout(reader, rest: spots.lastIndex { $0.point != nil }) { reading(shown, spots, at: $0) }
        SegmentedPillControl(Span.allCases, selection: Binding(get: { span }, set: { span = $0; spanChosen = true; reader.end() }),
                             adaptsToAvailableWidth: true) { $0.label }
        if shown.readings.isEmpty {
            Text("No reading in this period.").font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
        } else {
            chart(shown, spots)
            HStack(spacing: NoopMetrics.space3) {
                key("Systolic", Self.systolic)
                key("Diastolic", Self.diastolic)
            }
            .accessibilityHidden(true)
        }
    }

    private static let unit = "mmHg"
    private static var systolic: Color { StrandPalette.metricRose }
    private static var diastolic: Color { StrandPalette.metricCyan }

    private func key(_ name: LocalizedStringKey, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
        }
    }

    private func date(_ reading: BloodPressureReading) -> Date { Date(timeIntervalSince1970: TimeInterval(reading.takenAt)) }

    private func spots(_ shown: BloodPressureCourse) -> [ChartSpot] {
        ChartReadingMath.spots(shown.readings.map { (Double($0.takenAt), $0.systolic) })
    }

    private func reading(_ shown: BloodPressureCourse, _ spots: [ChartSpot], at index: Int) -> ChartReading? {
        guard spots.indices.contains(index), let point = spots[index].point else { return nil }
        let reading = shown.readings[point]
        return ChartReading(value: [reading.systolic, reading.diastolic].map { "\(Int($0.rounded()))" }.joined(separator: " / ") + " " + Self.unit,
                            when: LabBookView.localDay(key: reading.day))
    }

    private func chart(_ shown: BloodPressureCourse, _ spots: [ChartSpot]) -> some View {
        let ticks = shown.ticks
        let systolicName = String(localized: "Systolic"), diastolicName = String(localized: "Diastolic")
        return Chart {
            ForEach(Array(shown.readings.enumerated()), id: \.offset) { _, reading in
                LineMark(x: .value("Date", date(reading)), y: .value("mmHg", reading.systolic), series: .value("Kind", "systolic"))
                    .foregroundStyle(Self.systolic)
                    .lineStyle(ChartLook.line(or: 2)).interpolationMethod(ChartLook.isOn ? .monotone : .linear)
                    .accessibilityHidden(true)
                PointMark(x: .value("Date", date(reading)), y: .value("mmHg", reading.systolic))
                    .foregroundStyle(Self.systolic).symbolSize(28)
                    .accessibilityLabel(Text(verbatim: [systolicName, LabBookView.localDay(key: reading.day)].joined(separator: ", ")))
                LineMark(x: .value("Date", date(reading)), y: .value("mmHg", reading.diastolic), series: .value("Kind", "diastolic"))
                    .foregroundStyle(Self.diastolic)
                    .lineStyle(ChartLook.line(or: 2)).interpolationMethod(ChartLook.isOn ? .monotone : .linear)
                    .accessibilityHidden(true)
                PointMark(x: .value("Date", date(reading)), y: .value("mmHg", reading.diastolic))
                    .foregroundStyle(Self.diastolic).symbolSize(28)
                    .accessibilityLabel(Text(verbatim: [diastolicName, LabBookView.localDay(key: reading.day)].joined(separator: ", ")))
            }
        }
        .chartYScale(domain: Double(ticks.first ?? 40)...Double(ticks.last ?? 180))
        .chartYAxis {
            AxisMarks(position: .trailing, values: ticks) { value in
                AxisGridLine(stroke: ChartLook.grid).foregroundStyle(StrandPalette.hairline)
                AxisValueLabel { if let v = value.as(Int.self) { Text(verbatim: "\(v)") } }
            }
        }
        .chartYAxisLabel(position: .top, alignment: .trailing) { Text(verbatim: Self.unit).font(StrandFont.caption) }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                if !ChartLook.isOn { AxisGridLine().foregroundStyle(StrandPalette.hairline) }
                AxisValueLabel {
                    if let day = value.as(Date.self) {
                        Text(verbatim: day.formatted(.dateTime.day().month(.abbreviated).locale(AppLanguage.activeLocale)))
                    }
                }
            }
        }
        .chartOverlay { ChartReadingLayer($0, reader: reader, spots: spots) { _ in Self.systolic } }
        .frame(height: 180)
        .spokenChart(String(localized: "Blood pressure"),
                     [.dated(shown.readings.map { (date: date($0), value: $0.systolic) }, name: systolicName),
                      .dated(shown.readings.map { (date: date($0), value: $0.diastolic) }, name: diastolicName)],
                     as: .number(unit: Self.unit),
                     steps: ChartStepSource(reader: reader, count: spots.count) { reading(shown, spots, at: $0) })
    }

    // MARK: - Apple Health

    #if os(iOS)
    private var importRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(isOn: Binding(get: { on }, set: { flip($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Read from Apple Health").font(StrandFont.subhead.weight(.semibold)).foregroundStyle(StrandPalette.textPrimary)
                    Text("Forge only reads the readings. Your own entries stay as they are.")
                        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(StrandPalette.accent)
            .disabled(busy)
            if on, let line = outcomeLine {
                Text(line).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var outcomeLine: String? {
        switch outcome {
        case .read(0): return String(localized: "No reading arrived from Apple Health. Access is in the Health app under Sharing, Apps, NOOP Forge.")
        case .failed: return String(localized: "Apple Health could not be read just now.")
        case .read, nil: return nil
        }
    }

    private func flip(_ wanted: Bool) {
        busy = true
        Task {
            if wanted {
                outcome = await BloodPressureImport.turnOn(repo: repo)
                on = BloodPressureImport.isOn
            } else {
                on = false
                outcome = nil
                await BloodPressureImport.turnOff(repo: repo)
            }
            busy = false
        }
    }
    #endif
}
