#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// "Training load at a glance" (Training Load plan §9.3 Paket 1, Q1 to Q3, Q10): the week as a calendar, each day
/// with two slim bands (strength in turquoise, cardio in heart pink) over the zone of the wearer's usual day, the
/// planned session's mark under days still ahead, and the "enough?" ring against the week's target. One week, read
/// by `TrainingWeekReader`, the same the week strip and Android show (`training.week`).
struct ForgeLoadCalendar: View {
    @EnvironmentObject private var repo: Repository
    @State private var week: TrainingWeek?
    @State private var offset = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(TrainingFlagshipText.loadCalendarTitle).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                Spacer()
                Button { offset -= 1 } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(Text(TrainingFlagshipText.previousWeek))
                Button { offset += 1 } label: { Image(systemName: "chevron.right") }
                    .disabled(offset >= 1)
                    .accessibilityLabel(Text(TrainingFlagshipText.nextWeek))
            }
            .foregroundStyle(ForgeColor.secondary)
            if let week {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(week.days, id: \.day) { day in dayColumn(day, week: week) }
                }
                .frame(height: 132)
                legend(week)
                if let enough = week.enough { enoughRow(enough) }
                ForEach([week.strength, week.cardio], id: \.lane) { usual in
                    if let n = usual.learningDay {
                        Text(TrainingFlagshipText.learning(lane: usual.lane, day: n, of: LaneEngine.learningDays))
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 132)
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .task(id: "\(repo.refreshSeq)|\(offset)") { await load() }
    }

    private func load() async {
        guard let store = await repo.storeHandle() else { return }
        let options = await repo.trainingGuidanceOptions()
        week = await TrainingWeekReader.read(reader: repo.storeReader(store), days: repo.days, options: options,
                                             weekOffset: offset)
    }

    /// The tallest a bar may reach: the larger of the week's biggest day and the top of the usual zone, in each
    /// lane's own unit, so each lane is drawn against its own usual.
    private func scale(_ usual: TrainingWeek.LaneUsual, _ loads: [Double?]) -> Double {
        max(1, (loads.compactMap { $0 } + [usual.usualHighPerDay.map { $0 * 1.4 } ?? 0]).max() ?? 1)
    }

    private func dayColumn(_ day: TrainingWeek.Day, week: TrainingWeek) -> some View {
        let sMax = scale(week.strength, week.days.map(\.strengthLoad))
        let cMax = scale(week.cardio, week.days.map(\.cardioLoad))
        return VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                bar(day.strengthLoad, max: sMax, usual: week.strength, tint: StrandPalette.strengthColor)
                bar(day.cardioLoad, max: cMax, usual: week.cardio, tint: StrandPalette.cardioColor)
            }
            .frame(height: 92)
            if day.isFuture, let p = day.primary {
                Image(systemName: Self.symbol(p.family)).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ForgeColor.secondary).frame(height: 12)
                    .accessibilityLabel(Text(p.title))
            } else {
                Color.clear.frame(height: 12)
            }
            Text(TrainingLadderSetupSheet.weekdayName(day.weekday).prefix(2))
                .font(.system(.caption, weight: day.isToday ? .bold : .regular))
                .foregroundStyle(day.isToday ? ForgeColor.text : ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func bar(_ load: Double?, max: Double, usual: TrainingWeek.LaneUsual, tint: Color) -> some View {
        GeometryReader { geo in
            let h = geo.size.height
            ZStack(alignment: .bottom) {
                // The usual day's zone behind the bar.
                if let lo = usual.usualLowPerDay, let hi = usual.usualHighPerDay {
                    RoundedRectangle(cornerRadius: 3).fill(tint.opacity(ForgeOpacity.wash))
                        .frame(height: max > 0 ? CGFloat((hi - lo) / max) * h : 0)
                        .offset(y: -CGFloat(lo / max) * h)
                }
                RoundedRectangle(cornerRadius: 3)
                    .fill(load == nil ? ForgeColor.fill : tint)
                    .frame(height: load.map { Swift.max(2, CGFloat(Swift.min($0 / max, 1)) * h) } ?? 2)
            }
            .frame(width: geo.size.width, height: h, alignment: .bottom)
        }
        .frame(width: 8)
    }

    private func legend(_ week: TrainingWeek) -> some View {
        HStack(spacing: 14) {
            Label(TrainingFlagshipText.strengthLane, systemImage: "circle.fill").foregroundStyle(StrandPalette.strengthColor)
            Label(TrainingFlagshipText.cardioLane, systemImage: "circle.fill").foregroundStyle(StrandPalette.cardioColor)
            Label(TrainingFlagshipText.usualZone, systemImage: "square.fill").foregroundStyle(ForgeColor.tertiary)
        }
        .font(ForgeFont.caption)
        .labelStyle(.titleAndIcon)
    }

    private func enoughRow(_ e: EnoughWeek) -> some View {
        let fraction = e.target.minutesLow > 0 ? min(1, Double(e.equivalentMinutes) / Double(e.target.minutesLow)) : 0
        return HStack(spacing: 12) {
            ZStack {
                Circle().stroke(ForgeColor.fill, lineWidth: 5)
                Circle().trim(from: 0, to: fraction).stroke(ForgeColor.charge, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(TrainingGuidanceText.minutesLine(e)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                Text(TrainingFlagshipText.enoughSource(ownGoal: e.target.fromOwnGoal))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
        }
    }

    static func symbol(_ family: PlannedDay.Family?) -> String {
        switch family {
        case .running: return "figure.run"
        case .walking, .hiking: return "figure.walk"
        case .cycling: return "figure.outdoor.cycle"
        case .strength: return "dumbbell.fill"
        case .swimming: return "figure.pool.swim"
        case .mobility: return "figure.flexibility"
        default: return "circle"
        }
    }
}
#endif
