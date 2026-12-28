#if os(iOS)
import StrandAnalytics
import StrandDesign
import SwiftUI

/// The week above the day page: each day as its own small line, a tap turns the page to it.
struct ForgeDayWeek: View {
    let days: [ForgeDayTrailModel.WeekDay]
    let selected: String
    let onPick: (String) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(days) { day in
                let isOn = day.id == selected
                Button { onPick(day.id) } label: {
                    VStack(spacing: 4) {
                        Text(day.date, format: .dateTime.weekday(.narrow).locale(AppLanguage.activeLocale))
                            .font(ForgeFont.text(.caption2, .medium)).foregroundStyle(ForgeColor.secondaryOnPicture)
                        ForgeDaySmallTrail(hours: day.hours).frame(width: 18, height: 36)
                        Text(day.date, format: .dateTime.day().locale(AppLanguage.activeLocale))
                            .font(ForgeFont.text(.footnote, isOn ? .bold : .medium)).monospacedDigit()
                            .foregroundStyle(ForgeColor.text.opacity(day.ahead ? 0.4 : 1))
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: NoopButtonMetrics.minHitTarget)
                    .background { if isOn { RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(day.ahead)
                .accessibilityLabel(Text(day.date, format: .dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.activeLocale)))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(6)
        .forgeCard(radius: ForgeRadius.card, padding: 0)
    }
}

/// A day in 24 hours, in the theme's colours: the same width and colour rule as the large line.
private struct ForgeDaySmallTrail: View {
    let hours: [Double?]

    var body: some View {
        Canvas { context, size in
            guard !hours.isEmpty else { return }
            let step = size.height / CGFloat(hours.count), trail = ThemeTrail.active
            for (index, level) in hours.enumerated() {
                let y = CGFloat(index) * step
                let width = level.map { ForgeDayTrailLine.width($0, trail) / CGFloat(trail.width) * size.width } ?? 1
                let color = level.map { StrandPalette.pulseColor(level: $0) } ?? ForgeColor.tertiary.opacity(0.4)
                let box = CGRect(x: (size.width - width) / 2, y: y, width: width, height: trail.style == .strokes ? max(1, step * 0.55) : step + 0.5)
                context.fill(Path(roundedRect: box, cornerRadius: trail.style == .strokes ? 0.6 : min(1.2, width / 2)), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}
#endif
