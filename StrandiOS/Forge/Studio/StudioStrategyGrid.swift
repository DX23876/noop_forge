#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining
import StrandCore

// The strategy choice (ui-brief.md, focal moment 2; owner 2026-12-10: a comparison grid). Goals are rows in their
// rank order, the three ways to train are columns, each cell a coverage bar with a word. Under each column: hours a
// week, sessions a week and what that way gives up. One column is chosen; Balanced starts chosen.
//
// Analysis migration required: no.

/// A goal's name, symbol and colour, shared by the goal stack, the grid and the audit.
enum StudioGoalText {
    static func title(_ goal: StudioGoal) -> String {
        switch goal.kind {
        case .race:
            if let d = goal.distanceM { return String(localized: "Race over \(distance(d))") }
            return String(localized: "Race")
        case .endurance:
            // The sport alone, as on its tile ("Cycling"): short enough for one line in the stack.
            return goal.family.map(StudioKind.name) ?? String(localized: "More endurance")
        case .strength: return String(localized: "Get stronger")
        case .muscle: return String(localized: "Build muscle")
        case .weightLoss: return String(localized: "Lose weight")
        case .health: return String(localized: "Stay healthy")
        case .mobility: return String(localized: "Move better")
        case .sport: return goal.sport.map(StudioSportText.name) ?? String(localized: "Fit for my sport")
        case .maintain: return String(localized: "Keep what I have")
        }
    }

    static func symbol(_ goal: StudioGoal) -> String {
        switch goal.kind {
        case .race: return "flag.checkered"
        case .endurance: return goal.family.map(StudioKind.symbol) ?? "figure.run"
        case .strength: return "dumbbell.fill"
        case .muscle: return "figure.strengthtraining.traditional"
        case .weightLoss: return "scalemass.fill"
        case .health: return "heart.fill"
        case .mobility: return "figure.flexibility"
        case .sport: return "sportscourt.fill"
        case .maintain: return "equal.circle.fill"
        }
    }

    /// The picture of a goal tile. The app's goal photos until the owner's Studio set (photo-prompts.md 5 to 13)
    /// arrives.
    /// The title of a picker tile: an endurance tile names its sport ("Cycling"), the others their goal.
    static func tileTitle(_ tile: StudioGoal.Tile) -> String {
        if let family = tile.family { return StudioKind.name(family) }
        return title(StudioGoal(kind: tile.kind))
    }

    /// The photo of a picker tile: running and cycling each their own.
    static func photo(_ tile: StudioGoal.Tile) -> String {
        switch tile.family {
        case .running?: return "trainingPlanRunFemale"
        case .cycling?: return "goalPhoto_ride"
        default: return photo(tile.kind)
        }
    }

    /// A goal's photo: its sport where it has one, else its kind's.
    static func photo(_ goal: StudioGoal) -> String {
        switch goal.family {
        case .running?: return "goalPhoto_run"
        case .cycling?: return "goalPhoto_ride"
        case .swimming?: return "goalPhoto_swim"
        case .walking?, .hiking?: return "trainingPlanWalk"
        default: return photo(goal.kind)
        }
    }

    static func photo(_ kind: StudioGoal.Kind) -> String {
        switch kind {
        case .strength: return "goalPhoto_strength"
        case .muscle: return "dietGoal_recomp_m"
        case .race: return "goalPhoto_run"
        case .endurance: return "goalPhoto_ride"
        case .weightLoss: return "goalPhoto_daily"
        case .health: return "trainingPlanWalk"
        case .mobility: return "goalPhoto_body"
        case .sport: return "goalPhoto_fitness"
        case .maintain: return "goalPhoto_habits"
        }
    }

    static func tint(_ goal: StudioGoal) -> Color {
        switch goal.kind {
        case .race, .endurance: return StudioKind.tint(goal.family ?? .running)
        case .strength, .muscle, .maintain: return StudioKind.tint(.strength)
        case .weightLoss: return ForgeColor.food
        case .health: return ForgeColor.charge
        case .mobility: return StudioKind.tint(.mobility)
        case .sport: return StudioKind.tint(.other)
        }
    }

    static func distance(_ meters: Double) -> String {
        switch meters {
        case 42_000...42_300: return String(localized: "marathon distance")
        case 21_000...21_200: return String(localized: "half marathon distance")
        default:
            let km = Measurement(value: meters / 1000, unit: UnitLength.kilometers)
            return km.formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                             numberFormatStyle: .number.precision(.fractionLength(0...1))))
        }
    }

    /// Coverage in a word: what share of what the goal could use this way of training gives it.
    static func coverageWord(_ coverage: Double) -> String {
        switch coverage {
        case 0.9...: return String(localized: "Full")
        case 0.65..<0.9: return String(localized: "Most")
        case 0.35..<0.65: return String(localized: "Some")
        default: return String(localized: "Held")
        }
    }
}

enum StudioStrategyText {
    static func name(_ kind: StudioStrategy.Kind) -> String {
        switch kind {
        case .primaryFirst: return String(localized: "Goal 1 first")
        case .balanced: return String(localized: "Balanced")
        case .minimal: return String(localized: "studio.strategy.minimal", defaultValue: "Short on time")
        }
    }

    /// Weekly minutes as hours, one decimal at most.
    static func hours(_ minutes: Int) -> String {
        (Double(minutes) / 60).formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.activeLocale)) + " h"
    }

    /// A length as people say it: minutes up to an hour and a half ("45 min"), hours past it ("2,5 h"), so a short
    /// session never reads as "0,3 h".
    static func duration(_ minutes: Int) -> String {
        minutes < 90 ? String(localized: "\(minutes) min") : hours(minutes)
    }

    /// The reason under the way's photo, where the week's time already stands as a figure: without the hours, and
    /// with the leading goal said by name.
    static func heroReason(_ candidate: StudioCandidate, leading: String?) -> String? {
        if PlanSolver.coversEveryGoal(candidate) {
            return String(localized: "Every goal gets most of what it needs.")
        }
        if candidate.strategy == .primaryFirst, candidate.outlooks.count > 1, let leading {
            return String(localized: "\(leading) gets the most; the others keep going.")
        }
        return nil
    }
}

/// The chosen way first (round-2 plan B.4.4): the suggestion as one card with the week's hours as its figure, why in a
/// sentence and each goal's share as a bar. The three ways side by side stay one tap away, under it.
struct StudioStrategyHero: View {
    let goals: [StudioGoal]
    let candidate: StudioCandidate
    let recommended: Bool

    /// The way's name with the leading goal said by name ("Running first"), not by its place in the list.
    private var wayName: String {
        if candidate.strategy == .primaryFirst, let first = goals.first {
            return String(localized: "\(StudioGoalText.title(first)) first")
        }
        return StudioStrategyText.name(candidate.strategy)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // The way on the leading goal's photo, its week's time and sessions as the figures: the choice looks like
            // the plan it will make. The photo is the card's top edge to edge, not a card inside the card.
            StudioPhotoHeader(photo: goals.first.map(StudioGoalText.photo) ?? "goalPhoto_fitness",
                              title: recommended ? String(localized: "We suggest: \(wayName)") : wayName,
                              figures: [(StudioStrategyText.duration(candidate.weeklyMinutes),
                                         String(localized: "studio.hero.perWeek", defaultValue: "per week")),
                                        ("\(candidate.plan.week(0).count)",
                                         String(localized: "studio.hero.sessions", defaultValue: "sessions"))],
                              height: 200)
                .contentTransition(.numericText())
            VStack(alignment: .leading, spacing: 16) {
            if let reason = StudioStrategyText.heroReason(candidate, leading: goals.first.map(StudioGoalText.title)) {
                Text(reason)
                    .font(ForgeFont.body)
                    .foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(goals, id: \.id) { goal in
                    let coverage = candidate.outlooks.first { $0.goalId == goal.id }?.coverage ?? 0
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Image(systemName: StudioGoalText.symbol(goal))
                                .font(.system(.caption, weight: .semibold))
                                .foregroundStyle(StudioGoalText.tint(goal))
                                .frame(width: 16)
                                .accessibilityHidden(true)
                            Text(StudioGoalText.title(goal))
                                .font(ForgeFont.body)
                                .foregroundStyle(ForgeColor.text)
                            Spacer(minLength: 8)
                            Text(StudioGoalText.coverageWord(coverage))
                                .font(.system(.footnote, weight: .semibold))
                                .foregroundStyle(ForgeColor.secondary)
                        }
                        StudioMeterBar(value: coverage, tint: StudioGoalText.tint(goal))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ForgeColor.card)
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
    }
}

/// What a plan does to AgeLess, in words (round-2 plan C.P2.2). The years always say "by the numbers": AgeLess is a
/// model, not a promise.
enum StudioAgeLessText {
    static func number(_ years: Double) -> String {
        abs(years).formatted(.number.precision(.fractionLength(1)).locale(AppLanguage.activeLocale))
    }

    /// One strategy's cell.
    static func cell(_ gain: StudioAgeLess.Gain) -> String {
        if gain.isAboutTheSame { return String(localized: "About the same") }
        return gain.years < 0 ? String(localized: "\(number(gain.years)) years younger")
                              : String(localized: "Less than now")
    }

    /// The plan page's line.
    static func headline(_ gain: StudioAgeLess.Gain) -> String {
        if gain.isAboutTheSame {
            return String(localized: "If you train like this, AgeLess stays about the same by the numbers.")
        }
        return gain.years < 0
            ? String(localized: "If you train like this: AgeLess about \(number(gain.years)) years younger by the numbers.")
            : String(localized: "Your current training counts for more in AgeLess than this plan.")
    }

    static func basis(_ gain: StudioAgeLess.Gain) -> String {
        switch gain.level {
        case .measured: return String(localized: "From your own AgeLess.")
        case .yours: return String(localized: "From your answers.")
        case .typical: return String(localized: "For people your age who already do the recommended amount.")
        }
    }

    /// The line under the basis: how far the wearer is from an AgeLess of their own (round-2 plan C.P2.4).
    static func countdown(_ c: StudioAgeLess.Countdown) -> String {
        switch c {
        case .nights(let n): return String(localized: "Your own AgeLess in \(n) nights.")
        case .needs(let parts):
            let names = parts.map { HealthspanSection.componentName($0).lowercased() }
            return String(localized: "Your own AgeLess needs \(names.formatted(.list(type: .and))) first.")
        case .settling: return String(localized: "Your AgeLess is still settling until it has half a year of data.")
        }
    }

    /// The detailed mode's numbers behind the line.
    static func minutes(_ gain: StudioAgeLess.Gain) -> String {
        func m(_ v: Double) -> Int { Int(v.rounded()) }
        return String(localized: "Moderate \(m(gain.before.zone13)) → \(m(gain.after.zone13)) min, hard \(m(gain.before.zone45)) → \(m(gain.after.zone45)) min, strength \(m(gain.before.strength)) → \(m(gain.after.strength)) min a week.")
    }

    static var footnote: String {
        String(localized: "By the numbers, if this were your usual week for half a year. Only your training minutes change; sleep, steps and fitness stay as they are.")
    }
}

struct StudioStrategyGrid: View {
    let goals: [StudioGoal]
    let candidates: [StudioCandidate]
    @Binding var chosen: StudioStrategy.Kind
    /// What each way would do to AgeLess; empty without an age in the profile, and then the row is left out.
    var ageLess: [StudioStrategy.Kind: StudioAgeLess.Gain] = [:]

    @ScaledMetric(relativeTo: .caption) private var goalColumn: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            ForEach(goals, id: \.id) { goal in
                goalRow(goal)
            }
            if !ageLess.isEmpty { ageLessRow }
            footer
        }
        // The chosen way stands as a raised column behind its cells, so the eye reads one column top to bottom.
        .background(alignment: .topLeading) { columnHighlight }
        .forgeCard(radius: ForgeRadius.card, padding: 12)
        .sensoryFeedback(.selection, trigger: chosen)
        .animation(reduceMotion ? nil : .spring(duration: 0.35), value: chosen)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var columnHighlight: some View {
        HStack(spacing: 6) {
            Color.clear.frame(width: goalColumn)
            ForEach(candidates, id: \.strategy) { candidate in
                RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous)
                    .fill(candidate.strategy == chosen ? ForgeColor.trainingAccent.opacity(ForgeOpacity.wash)
                                                       : Color.clear)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 6) {
            Color.clear.frame(width: goalColumn, height: 1)
            ForEach(candidates, id: \.strategy) { candidate in
                Button { chosen = candidate.strategy } label: {
                    VStack(spacing: 6) {
                        Image(systemName: chosen == candidate.strategy ? "checkmark.circle.fill" : "circle")
                            .font(.system(.body, weight: .semibold))
                            .foregroundStyle(chosen == candidate.strategy ? ForgeColor.trainingAccent
                                                                         : ForgeColor.tertiary)
                        Text(StudioStrategyText.name(candidate.strategy))
                            .font(.system(.caption, design: .rounded, weight: .semibold))
                            .foregroundStyle(ForgeColor.text)
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(StudioStrategyText.name(candidate.strategy))
                .accessibilityAddTraits(chosen == candidate.strategy ? .isSelected : [])
            }
        }
        .padding(.bottom, 8)
    }

    private func goalRow(_ goal: StudioGoal) -> some View {
        HStack(alignment: .center, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: StudioGoalText.symbol(goal))
                    .font(.system(.caption, weight: .semibold))
                    .foregroundStyle(StudioGoalText.tint(goal))
                    .frame(width: 16)
                Text(StudioGoalText.title(goal))
                    .font(.system(.caption))
                    .foregroundStyle(ForgeColor.text)
                    .lineLimit(3)
            }
            .frame(width: goalColumn, alignment: .leading)
            ForEach(candidates, id: \.strategy) { candidate in
                cell(coverage: candidate.outlooks.first { $0.goalId == goal.id }?.coverage ?? 0,
                     tint: StudioGoalText.tint(goal), chosen: chosen == candidate.strategy)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(StudioStrategyText.name(candidate.strategy)), \(StudioGoalText.title(goal))")
                    .accessibilityValue(StudioGoalText.coverageWord(
                        candidate.outlooks.first { $0.goalId == goal.id }?.coverage ?? 0))
            }
        }
        .padding(.vertical, 12)
    }

    private var ageLessRow: some View {
        HStack(alignment: .center, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "hourglass")
                    .font(.system(.caption, weight: .semibold))
                    .foregroundStyle(ForgeColor.charge)
                    .frame(width: 16)
                Text(String(localized: "AgeLess"))
                    .font(.system(.caption))
                    .foregroundStyle(ForgeColor.text)
            }
            .frame(width: goalColumn, alignment: .leading)
            ForEach(candidates, id: \.strategy) { candidate in
                let gain = ageLess[candidate.strategy]
                Text(gain.map(StudioAgeLessText.cell) ?? "–")
                    .font(.system(.caption2, weight: chosen == candidate.strategy ? .semibold : .regular))
                    .foregroundStyle(chosen == candidate.strategy ? ForgeColor.text : ForgeColor.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { chosen = candidate.strategy }
                    .accessibilityLabel("\(StudioStrategyText.name(candidate.strategy)), \(String(localized: "AgeLess"))")
                    .accessibilityValue(gain.map(StudioAgeLessText.cell) ?? "")
            }
        }
        .padding(.vertical, 12)
    }

    private func cell(coverage: Double, tint: Color, chosen: Bool) -> some View {
        VStack(spacing: 4) {
            StudioMeterBar(value: coverage, tint: tint)
                .opacity(chosen ? 1 : 0.5)
            Text(StudioGoalText.coverageWord(coverage))
                .font(.system(.caption2, weight: chosen ? .semibold : .regular))
                .foregroundStyle(chosen ? ForgeColor.text : ForgeColor.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
    }

    private var footer: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "Per week")).font(.system(.caption2)).foregroundStyle(ForgeColor.secondary)
            }
            .frame(width: goalColumn, alignment: .leading)
            ForEach(candidates, id: \.strategy) { candidate in
                VStack(spacing: 4) {
                    Text(hours(candidate.weeklyMinutes))
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(ForgeColor.text)
                        .contentTransition(.numericText())
                    Text(String(localized: "\(sessionCount(candidate)) sessions"))
                        .font(.system(.caption2))
                        .foregroundStyle(ForgeColor.secondary)
                    if let lessFor = givesUp(candidate) {
                        Text(lessFor)
                            .font(.system(.caption2))
                            .foregroundStyle(ForgeColor.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 8)
                .contentShape(Rectangle())
                .onTapGesture { chosen = candidate.strategy }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 12)
    }

    private func hours(_ minutes: Int) -> String { StudioStrategyText.hours(minutes) }

    /// Sessions in the plan's first full week.
    private func sessionCount(_ candidate: StudioCandidate) -> Int { candidate.plan.week(0).count }

    /// The goals this way gives clearly less than the best of the three does: what choosing it costs. A goal every
    /// way holds back (a short week) is not a cost of one of them, and the conflict line under the grid says so.
    private func givesUp(_ candidate: StudioCandidate) -> String? {
        let names = candidate.sacrifices.compactMap { id -> String? in
            let mine = coverage(candidate, id)
            let best = candidates.map { coverage($0, id) }.max() ?? mine
            guard best - mine >= 0.1 else { return nil }
            return goals.first { $0.id == id }.map(StudioGoalText.title)
        }
        return names.isEmpty ? nil : String(localized: "Less for: \(names.joined(separator: ", "))")
    }

    private func coverage(_ candidate: StudioCandidate, _ goalId: String) -> Double {
        candidate.outlooks.first { $0.goalId == goalId }?.coverage ?? 0
    }
}

/// A plan's title as the wearer reads it. The engine names a plan after its first two goals in English
/// (`PlanSolver.title`); while the title is still that name, it is read in the wearer's language from the same goals.
/// A title the wearer or the coach gave stays as written.
enum StudioPlanText {
    static func title(_ plan: StudioPlan) -> String {
        guard plan.title == PlanSolver.title(plan.goals) else { return plan.title }
        let names = plan.goals.goals.prefix(2).map(name)
        return names.isEmpty ? String(localized: "Training plan") : names.formatted(.list(type: .and))
    }

    /// A goal's short name in a plan title, the same words `PlanSolver.name` uses, in the wearer's language.
    private static func name(_ goal: StudioGoal) -> String {
        switch goal.kind {
        case .race:
            guard let d = goal.distanceM else { return String(localized: "studio.title.race", defaultValue: "Race") }
            if PlanSolver.marathonDistance.contains(d) { return String(localized: "Marathon") }
            if PlanSolver.halfMarathonDistance.contains(d) { return String(localized: "Half marathon") }
            return String(localized: "\(Int((d / 1000).rounded())) km race")
        case .strength: return String(localized: "studio.title.strength", defaultValue: "Strength")
        case .muscle: return String(localized: "studio.title.muscle", defaultValue: "Muscle")
        case .endurance: return String(localized: "studio.title.endurance", defaultValue: "Endurance")
        case .weightLoss: return String(localized: "Weight loss")
        case .health: return String(localized: "studio.title.health", defaultValue: "Health")
        case .mobility: return String(localized: "studio.family.mobility", defaultValue: "Mobility")
        case .sport: return String(localized: "studio.title.sport", defaultValue: "Sport")
        case .maintain: return String(localized: "studio.title.maintain", defaultValue: "Maintain")
        }
    }
}
#endif
