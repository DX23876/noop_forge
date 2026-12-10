#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The season band (ui-brief.md, focal moment 1): weeks left to right, each a column of its planned minutes stacked
// by kind colour, the phases as soft bands under the columns, the event as a flag on its week and today as a marker.
// It scrolls by week and a tap selects the week the board below shows.
//
// Analysis migration required: no.

/// One week of the band, computed once from the plan's one week reader.
struct StudioSeasonWeek: Identifiable, Equatable {
    let id: Int
    /// Planned minutes of one kind.
    struct Part: Hashable { let family: PlannedDay.Family; let minutes: Int }
    /// Planned minutes per kind, in a fixed kind order so stacks read the same every week.
    let minutes: [Part]
    let phase: StudioPhase.Kind?
    let lighter: Bool
    let start: String

    var total: Int { minutes.reduce(0) { $0 + $1.minutes } }

    /// Kind order bottom to top: strength first, then endurance from slow to fast, then the rest.
    static let order: [PlannedDay.Family] = [.strength, .walking, .hiking, .running, .cycling, .swimming, .rowing,
                                             .hiit, .mobility, .other]

    static func weeks(of plan: StudioPlan) -> [StudioSeasonWeek] {
        (0..<plan.totalWeeks).map { index in
            var byFamily: [PlannedDay.Family: Int] = [:]
            for session in plan.week(index) { byFamily[session.family, default: 0] += session.minutes }
            return StudioSeasonWeek(id: index,
                                    minutes: order.compactMap { f in byFamily[f].map { Part(family: f, minutes: $0) } },
                                    phase: plan.phase(ofWeek: index)?.phase.kind,
                                    lighter: plan.isLighterWeek(index),
                                    start: plan.weekStart(index))
        }
    }
}

/// The Studio's page names in warm words, each with its own key (round-2 plan B.4.5).
enum StudioWarmText {
    static var auditTitle: String { String(localized: "studio.audit.title", defaultValue: "Why this plan works") }
    static var forecastTitle: String { String(localized: "studio.forecast.title", defaultValue: "Where this takes you") }
    static var systemsTitle: String { String(localized: "studio.systems.title", defaultValue: "Tried and tested plans") }
}

enum StudioPhaseText {
    static func name(_ kind: StudioPhase.Kind) -> String {
        switch kind {
        // Warm words with their own keys (round-2 plan B.4.5), so no old translation keeps an old meaning.
        case .base: return String(localized: "studio.phase.warm.base", defaultValue: "Groundwork")
        case .build: return String(localized: "studio.phase.warm.build", defaultValue: "Build-up")
        case .peak: return String(localized: "studio.phase.warm.peak", defaultValue: "Sharpening")
        case .taper: return String(localized: "studio.phase.warm.taper", defaultValue: "Freshening up")
        case .race: return String(localized: "Race week")
        case .recovery: return String(localized: "studio.phase.warm.recovery", defaultValue: "Easy weeks")
        case .maintenance: return String(localized: "studio.phase.warm.maintenance", defaultValue: "Keeping it")
        case .accumulation: return String(localized: "studio.phase.warm.accumulation", defaultValue: "More reps")
        case .intensification: return String(localized: "studio.phase.warm.intensification", defaultValue: "Heavier")
        case .realization: return String(localized: "studio.phase.warm.realization", defaultValue: "Heaviest")
        }
    }
}

struct StudioSeasonBand: View {
    let weeks: [StudioSeasonWeek]
    /// The week holding today, if the plan has started.
    let currentWeek: Int?
    /// The week of the leading goal's event, if it has one.
    let eventWeek: Int?
    @Binding var selected: Int
    /// The compact band of the Training tab: shorter columns, no phase labels.
    var compact = false

    @ScaledMetric(relativeTo: .caption) private var columnWidth: CGFloat = 26
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var maxMinutes: Int { max(weeks.map(\.total).max() ?? 0, 60) }
    private var columnHeight: CGFloat { compact ? 44 : 96 }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .bottom, spacing: 4) {
                        ForEach(weeks) { week in column(week).id(week.id) }
                    }
                    if !compact { phaseStrip }
                }
                .padding(.horizontal, 2)
            }
            .onAppear { reader.scrollTo(currentWeek ?? selected, anchor: .center) }
            .onChange(of: selected) { _, week in
                withAnimation(reduceMotion ? nil : .snappy) { reader.scrollTo(week, anchor: .center) }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func column(_ week: StudioSeasonWeek) -> some View {
        let isSelected = week.id == selected
        return Button {
            selected = week.id
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .top) {
                    stack(week)
                        .frame(width: columnWidth, height: columnHeight, alignment: .bottom)
                    if week.id == eventWeek {
                        Image(systemName: "flag.fill")
                            .font(.system(.caption2, weight: .bold))
                            .foregroundStyle(ForgeColor.text)
                            .offset(y: -2)
                    }
                }
                Text(weekLabel(week))
                    .font(.system(.caption2, weight: isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? ForgeColor.text : ForgeColor.tertiary)
                    .monospacedDigit()
                Circle()
                    .fill(week.id == currentWeek ? ForgeColor.text : .clear)
                    .frame(width: 4, height: 4)
            }
            // A fixed width, so a two-digit week number never widens its column past the phase strip below.
            .frame(width: columnWidth)
            .padding(.vertical, 4)
            .padding(.horizontal, 2)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? ForgeColor.fill : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText(week))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The week's minutes, stacked bottom up in kind order; a lighter week is drawn paler.
    private func stack(_ week: StudioSeasonWeek) -> some View {
        VStack(spacing: 1.5) {
            Spacer(minLength: 0)
            ForEach(week.minutes.reversed(), id: \.family) { part in
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(StudioKind.tint(part.family).opacity(week.lighter ? 0.45 : 1))
                    .frame(height: max(CGFloat(part.minutes) / CGFloat(maxMinutes) * (columnHeight - 8), 3))
            }
            if week.minutes.isEmpty {
                RoundedRectangle(cornerRadius: 3).fill(ForgeColor.fill).frame(height: 3)
            }
        }
    }

    /// The phases as soft bands under their weeks, named where they are wide enough.
    private var phaseStrip: some View {
        // Each run sits under its own weeks: placed by its first week, so a week without a phase leaves a gap
        // instead of shifting every later band.
        ZStack(alignment: .leading) {
            Color.clear.frame(width: CGFloat(weeks.count) * slot - 4, height: 22)
            ForEach(phaseRuns, id: \.start) { run in
                let width = CGFloat(run.count) * slot - 4
                let named = width >= 48
                // A phase too narrow for its name is a short bar, not an empty pill; the week's VoiceOver label
                // carries its name.
                Capsule().fill(ForgeColor.fill)
                    .frame(width: width, height: named ? 22 : 6)
                    .overlay {
                        if named {
                            Text(StudioPhaseText.name(run.kind))
                                .font(.system(.caption2, weight: .semibold))
                                .foregroundStyle(ForgeColor.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .padding(.horizontal, 6)
                        }
                    }
                    .frame(height: 22)
                    .offset(x: CGFloat(index(of: run.start)) * slot)
            }
        }
        .accessibilityHidden(true)
    }

    /// One week's width in the band: the column, its padding and the spacing to the next.
    private var slot: CGFloat { columnWidth + 4 + 4 }

    private func index(of weekId: Int) -> Int { weeks.firstIndex { $0.id == weekId } ?? 0 }

    private var phaseRuns: [(kind: StudioPhase.Kind, start: Int, count: Int)] {
        var runs: [(kind: StudioPhase.Kind, start: Int, count: Int)] = []
        for week in weeks {
            guard let kind = week.phase else { continue }
            if let last = runs.last, last.kind == kind, last.start + last.count == week.id {
                runs[runs.count - 1].count += 1
            } else {
                runs.append((kind, week.id, 1))
            }
        }
        return runs
    }

    private func weekLabel(_ week: StudioSeasonWeek) -> String { "\(week.id + 1)" }

    private func accessibilityText(_ week: StudioSeasonWeek) -> String {
        var parts = [String(localized: "Week \(week.id + 1)")]
        if let phase = week.phase { parts.append(StudioPhaseText.name(phase)) }
        parts.append(String(localized: "\(week.total) min planned"))
        if week.lighter { parts.append(String(localized: "Lighter week")) }
        if week.id == eventWeek { parts.append(String(localized: "Event")) }
        if week.id == currentWeek { parts.append(String(localized: "This week")) }
        return parts.joined(separator: ", ")
    }
}
#endif
