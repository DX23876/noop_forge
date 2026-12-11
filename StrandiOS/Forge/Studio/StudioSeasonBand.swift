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

    /// A phase by its season part when a sport's season shapes it (round-2 plan E slice 4b), else by its kind.
    static func name(_ phase: StudioPhase) -> String {
        switch phase.season {
        case .offSeason?: return String(localized: "Off-season")
        case .preSeason?: return String(localized: "Pre-season")
        case .inSeason?: return String(localized: "Season")
        case nil: return name(phase.kind)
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

    @ScaledMetric(relativeTo: .caption) private var minimumSlot: CGFloat = 24
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The band's own width, so a short season fills it instead of hugging the left edge.
    @State private var available: CGFloat = 0
    /// The phase strip's height above the curve, so the scale's words sit on their lines at every text size.
    @State private var stripHeight: CGFloat = 0

    private var maxMinutes: Int { max(weeks.map(\.total).max() ?? 0, 60) }
    private var curveHeight: CGFloat { compact ? 40 : 120 }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 8) {
                    if !compact {
                        phaseStrip.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stripHeight = $0 }
                    }
                    HStack(spacing: 0) {
                        ForEach(weeks) { week in column(week).id(week.id) }
                    }
                    .background(alignment: .top) {
                        StudioSeasonCurve(weeks: weeks, selected: selected, eventWeek: eventWeek, slot: slot,
                                          maxMinutes: maxMinutes, labelled: !compact)
                            .frame(width: CGFloat(weeks.count) * slot, height: curveHeight)
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
            // The scale's words at the band's visible right edge, outside the scrolling season, so a long season at a
            // large text size still shows what its lines mean.
            .overlay(alignment: .topTrailing) {
                if !compact {
                    ZStack(alignment: .topTrailing) {
                        ForEach([maxMinutes, maxMinutes / 2], id: \.self) { level in
                            StudioSeasonCurve.scaleLabel(level)
                                .offset(y: stripHeight + 8 + StudioSeasonCurve.levelY(level, of: maxMinutes,
                                                                                         height: curveHeight) + 4)
                        }
                    }
                    .padding(.trailing, 4)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onAppear { reader.scrollTo(currentWeek ?? selected, anchor: .center) }
            .onChange(of: selected) { _, week in
                withAnimation(reduceMotion ? nil : .snappy) { reader.scrollTo(week, anchor: .center) }
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
        .accessibilityElement(children: .contain)
    }

    private func column(_ week: StudioSeasonWeek) -> some View {
        let isSelected = week.id == selected
        return Button {
            selected = week.id
        } label: {
            VStack(spacing: 4) {
                Color.clear.frame(height: curveHeight)
                Text(weekLabel(week))
                    .font(.system(.caption2, design: .rounded, weight: isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? ForgeColor.text : ForgeColor.tertiary)
                    .monospacedDigit()
                Circle()
                    .fill(week.id == currentWeek ? ForgeColor.text : .clear)
                    .frame(width: 4, height: 4)
            }
            .frame(width: slot)
            .padding(.bottom, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityText(week))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The phases as names over thin lines under their weeks; the phase of the selected week is drawn darker.
    private var phaseStrip: some View {
        // Each run sits over its own weeks: placed by its first week, so a week without a phase leaves a gap
        // instead of shifting every later band.
        ZStack(alignment: .topLeading) {
            Color.clear.frame(width: CGFloat(weeks.count) * slot, height: 22)
            ForEach(phaseRuns, id: \.start) { run in
                let width = CGFloat(run.count) * slot - 6
                let current = (run.start..<(run.start + run.count)).contains(selected)
                VStack(alignment: .leading, spacing: 4) {
                    Text(width >= 48 ? StudioPhaseText.name(run.kind) : " ")
                        .font(.system(.caption2, weight: .semibold))
                        .foregroundStyle(current ? ForgeColor.text : ForgeColor.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Capsule()
                        .fill(current ? ForgeColor.text : ForgeColor.separator)
                        .frame(height: 3)
                }
                .frame(width: width, alignment: .leading)
                .offset(x: CGFloat(index(of: run.start)) * slot + 3)
            }
        }
        // Chart labels, read in full elsewhere: past this size a short phase was cut to its first letters.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }

    /// One week's width in the band: the band's width shared out, never narrower than a readable week number.
    private var slot: CGFloat {
        guard !weeks.isEmpty, available > 0 else { return minimumSlot }
        return max(minimumSlot, available / CGFloat(weeks.count))
    }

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
