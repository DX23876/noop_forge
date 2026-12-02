#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// "Training load at a glance" (Training Load plan §9.3 Paket 1, Q1 to Q3, Q10): the week as a calendar, each day
/// with a strength bar (turquoise) and a cardio bar (heart pink), each measured against that lane's own usual day so
/// one dashed line marks "your usual day" for both, and the planned session's mark under days still ahead. A week with
/// nothing logged says so in a sentence instead of drawing empty bars (design critique 2026-11-30). "Enough?" is the
/// card under this one, not repeated here. The drawing is `LoadCalendarLayout`, the same Android draws.
struct ForgeLoadCalendar: View {
    @EnvironmentObject private var repo: Repository
    @State private var week: TrainingWeek?
    @State private var offset = 0

    private static let chartHeight: CGFloat = 104

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(week.map { TrainingFlagshipText.calendarTitle(start: $0.start, current: $0.days.contains(where: \.isToday)) } ?? TrainingFlagshipText.loadCalendarTitle).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                Spacer()
                Button { offset -= 1 } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text(TrainingFlagshipText.previousWeek))
                Button { offset += 1 } label: {
                    Image(systemName: "chevron.right").frame(width: 44, height: 44)
                }
                .disabled(offset >= 1)
                .accessibilityLabel(Text(TrainingFlagshipText.nextWeek))
            }
            .font(.system(.subheadline, weight: .semibold))
            // Quiet arrows, as in Health (critique 2026-12-02): the green of the tab's action read as a second action.
            .foregroundStyle(ForgeColor.secondary)
            .padding(.vertical, -10)
            if let week {
                let layout = LoadCalendarLayout(week)
                if let empty = layout.empty {
                    emptyWeek(week, sentence: empty)
                } else {
                    chart(week, layout)
                    legend(layout)
                }
                ForEach([week.strength, week.cardio], id: \.lane) { usual in
                    if let n = usual.learningDay {
                        Text(TrainingFlagshipText.learning(lane: usual.lane, day: n, of: LaneEngine.learningDays))
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: Self.chartHeight)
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

    private func chart(_ week: TrainingWeek, _ layout: LoadCalendarLayout) -> some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(zip(week.days, layout.days)), id: \.0.day) { day, drawn in
                dayColumn(day, drawn)
            }
        }
        .overlay(alignment: .top) {
            // "Your usual day": one dashed line across both lanes, each drawn against its own usual.
            if let line = layout.usualLine {
                GeometryReader { geo in
                    Path { p in
                        let y = Self.chartHeight * (1 - line)
                        p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: geo.size.width, y: y))
                    }
                    .stroke(ForgeColor.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                .frame(height: Self.chartHeight)
                .accessibilityHidden(true)
            }
        }
    }

    /// An empty week as its seven open columns with the sentence across them (design round 2026-12-02, third pass):
    /// the card keeps the shape it will have once filled. The earlier empty chart drew floating marks that read as
    /// broken (critique 2026-11-30), so the columns are plain wells with nothing in them.
    private func emptyWeek(_ week: TrainingWeek, sentence: String) -> some View {
        HStack(spacing: 6) {
            ForEach(week.days, id: \.day) { day in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(ForgeColor.fill.opacity(0.5))
                        .frame(height: Self.chartHeight)
                    Text(TrainingFlagshipText.weekdayName(day.weekday).prefix(2))
                        .font(.system(.caption, weight: day.isToday ? .bold : .regular))
                        .foregroundStyle(day.isToday ? ForgeColor.text : ForgeColor.secondary)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
        .overlay(alignment: .top) {
            Text(sentence)
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .frame(height: Self.chartHeight)
                .accessibilityLabel(Text(sentence))
        }
    }

    private func dayColumn(_ day: TrainingWeek.Day, _ drawn: LoadCalendarLayout.Day) -> some View {
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                bar(drawn.strength, tint: StrandPalette.strengthColor)
                bar(drawn.cardio, tint: StrandPalette.cardioColor)
            }
            .frame(height: Self.chartHeight, alignment: .bottom)
            if day.isFuture, let p = day.primary {
                Image(systemName: Self.symbol(p.family)).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ForgeColor.secondary).frame(height: 12)
            } else {
                Color.clear.frame(height: 12)
            }
            Text(TrainingFlagshipText.weekdayName(day.weekday).prefix(2))
                .font(.system(.caption, weight: day.isToday ? .bold : .regular))
                .foregroundStyle(day.isToday ? ForgeColor.text : ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(drawn.spoken + (day.isFuture ? day.primary.map { ". \($0.title)" } ?? "" : "")))
    }

    private func bar(_ share: Double?, tint: Color) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
            .fill(share == nil ? ForgeColor.fill : tint)
            .frame(width: 12, height: share.map { max(3, CGFloat(min($0, 1)) * Self.chartHeight) } ?? 3)
    }

    private func legend(_ layout: LoadCalendarLayout) -> some View {
        HStack(spacing: 16) {
            legendItem(TrainingFlagshipText.strengthLane) {
                RoundedRectangle(cornerRadius: 2).fill(StrandPalette.strengthColor).frame(width: 10, height: 10)
            }
            legendItem(TrainingFlagshipText.cardioLane) {
                RoundedRectangle(cornerRadius: 2).fill(StrandPalette.cardioColor).frame(width: 10, height: 10)
            }
            if layout.usualLine != nil {
                legendItem(TrainingFlagshipText.usualZone) {
                    Path { p in p.move(to: CGPoint(x: 0, y: 5)); p.addLine(to: CGPoint(x: 14, y: 5)) }
                        .stroke(ForgeColor.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .frame(width: 14, height: 10)
                }
            }
        }
        .font(ForgeFont.caption)
        .foregroundStyle(ForgeColor.secondary)
        .accessibilityElement(children: .combine)
    }

    private func legendItem<Mark: View>(_ label: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 6) { mark(); Text(label) }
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
