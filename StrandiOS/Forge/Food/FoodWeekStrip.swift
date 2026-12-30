#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// Seven small rings for the week, each day's calories against its goal, the weekday under each. The shown day stands in
/// full colour, the others in a quieter step of it. A tap shows that day. A day without a log is a faint, empty ring.
struct FoodWeekStrip: View {
    let week: [ForgeFoodModel.WeekDay]
    let shownDay: String
    /// Each day's own goals: a fasting day or an active day has its own, so no ring is measured against another day's.
    let calorieGoal: (String) -> Double?
    let select: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(week) { day in
                Button { select(day.day) } label: { column(day) }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(Text(label(day)))
                    .accessibilityAddTraits(day.day == shownDay ? .isSelected : [])
            }
        }
    }

    private func column(_ day: ForgeFoodModel.WeekDay) -> some View {
        let shown = day.day == shownDay
        return VStack(spacing: 6) {
            FoodDayRing(share: share(day.totals[.energyKcal], calorieGoal(day.day)), lit: shown)
                .opacity(day.logged ? 1 : 0.45)
            Text(weekday(day.day)).font(.caption.weight(shown ? .bold : .regular))
                .foregroundStyle(shown ? ForgeColor.text : ForgeColor.secondary)
        }
        .frame(minHeight: 44)
        .contentShape(.rect)
    }

    private func share(_ value: Double?, _ goal: Double?) -> Double {
        guard let value, let goal, goal > 0 else { return 0 }
        return value / goal
    }

    private func weekday(_ day: String) -> String {
        guard let date = WeightSeries.date(forDay: day) else { return "" }
        return date.formatted(.dateTime.weekday(.abbreviated).locale(AppLanguage.activeLocale))
    }

    private func label(_ day: ForgeFoodModel.WeekDay) -> String {
        let name = WeightSeries.date(forDay: day.day)?.formatted(.dateTime.weekday(.wide).locale(AppLanguage.activeLocale)) ?? day.day
        guard day.logged else { return String(localized: "\(name), nothing logged") }
        return String(localized: "\(name), \(FoodText.kcal(day.totals[.energyKcal])) kcal")
    }
}

/// One day's calories against its goal: a plain stroke without glow, so seven side by side stay calm.
struct FoodDayRing: View {
    let share: Double
    let lit: Bool

    var body: some View {
        ZStack {
            Circle().strokeBorder(ForgeColor.foodFill.opacity(ForgeOpacity.wash), lineWidth: 4)
            if share > 0 {
                Circle().inset(by: 2)
                    .trim(from: 0, to: min(1, share))
                    .stroke(ForgeColor.foodFill.opacity(lit ? 1 : ChartLook.past), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .frame(width: 36, height: 36)
        .accessibilityHidden(true)
    }
}
#endif
