#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// "What your training shows about you" (ui-brief.md §6): the athlete model in words. Strength, endurance, recovery and
// habits, each value with its range and where it comes from (measured, yours, or typical values while there is too
// little of your own), and how many sessions it rests on. Simple mode keeps the words and the ranges; Detailed adds
// the basis line under every value.
//
// Analysis migration required: no.

struct StudioAthleteProfileView: View {
    let profile: AthleteProfile
    let detailed: Bool
    var exerciseName: (String) -> String = { $0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                StudioPhotoHeader(photo: "goalPhoto_daily", title: String(localized: "What your training shows"),
                                  height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                if !story.isEmpty { storyCard }
                if !lifts.isEmpty || profile.strengthGainPerWeek != nil { strength }
                if hasEndurance { endurance }
                if !profile.recoveryHours.isEmpty { recovery }
                if !profile.adherenceByWeekday.isEmpty || profile.durationKept != nil { habits }
                if isEmpty {
                    empty
                } else {
                    Text(String(localized: "Values marked typical come from people like you until your own sessions show more. Each new session moves them toward yours."))
                        .font(ForgeFont.caption)
                        .foregroundStyle(ForgeColor.secondary)
                }
            }
            .padding(16)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .navigationTitle(String(localized: "What your training shows"))
        .navigationBarTitleDisplayMode(.inline)
        // The photo carries the page's name; the bar keeps it only for the way back.
        .toolbar { ToolbarItem(placement: .principal) { Text(verbatim: "").accessibilityHidden(true) } }
    }

    private var story: [StudioProfileStory.Sentence] { StudioProfileStory.sentences(profile) }

    /// What the numbers below say, in up to three sentences (round-2 plan B.4.7): the page's one lead, read first.
    private var storyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(story.enumerated()), id: \.offset) { _, sentence in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    StudioDeepSymbol(symbol: StudioProfileText.storySymbol(sentence),
                                     tint: StudioProfileText.storyTint(sentence), size: 36)
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                    Text(StudioProfileText.story(sentence))
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard()
    }

    /// The lifts with a catalogue name, heaviest first. A lift whose key names no catalogue exercise (an imported
    /// title the catalogue lacks) is left out rather than shown by its internal key.
    private var lifts: [(key: String, value: StudioEstimate)] {
        profile.oneRepMax.sorted { $0.value.value > $1.value.value }.filter { exerciseName($0.key) != $0.key }
    }

    /// Running paces, the wearer's stated cycling power or swim test, or a pulse: any of them shows the section.
    private var hasEndurance: Bool {
        profile.criticalSpeed != nil || profile.criticalPower != nil || profile.criticalSwimSpeed != nil
            || profile.maxHeartRate != nil
    }

    private var isEmpty: Bool {
        lifts.isEmpty && profile.strengthGainPerWeek == nil && !hasEndurance && profile.recoveryHours.isEmpty && profile.adherenceByWeekday.isEmpty
            && profile.durationKept == nil
    }

    /// Nothing measured yet: what the page will show and what fills it, instead of an empty page.
    private var empty: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                ForEach([("dumbbell.fill", StudioKind.tint(.strength)), ("figure.run", StudioKind.tint(.running)),
                         ("leaf.fill", ForgeColor.charge), ("calendar", ForgeColor.rest)], id: \.0) { symbol, tint in
                    StudioDeepSymbol(symbol: symbol, tint: tint, size: 48)
                }
            }
            .accessibilityHidden(true)
            Text(String(localized: "This fills in as you train"))
                .font(ForgeFont.cardTitle)
                .foregroundStyle(ForgeColor.text)
            Text(String(localized: "After a few logged runs and strength sessions, this page shows your paces, your strength, how long you take to recover and the days you really train. The plan uses each of them as soon as it is known."))
                .font(ForgeFont.body)
                .foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard()
    }

    // MARK: Sections

    private var strength: some View {
        section(String(localized: "Strength"), photo: "goalPhoto_strength", symbol: "dumbbell.fill", tint: StudioKind.tint(.strength)) {
            ForEach(lifts, id: \.key) { id, estimate in
                valueRow(exerciseName(id), StudioProfileText.kg(estimate), estimate)
            }
            if let gain = profile.strengthGainPerWeek {
                valueRow(String(localized: "Gain per week"), StudioProfileText.percent(gain), gain)
            }
        }
    }

    private var endurance: some View {
        section(String(localized: "Endurance"), photo: "trainingPlanRun", symbol: "figure.run", tint: StudioKind.tint(.running)) {
            if let cs = profile.criticalSpeed {
                valueRow(String(localized: "Easy pace"), StudioProfileText.pace(cs, share: StudioConstants.easyCeilingFractionOfCS),
                         cs, note: String(localized: "slower than this stays easy"))
                valueRow(String(localized: "Threshold pace"), StudioProfileText.pace(cs, share: 1.0), cs,
                         note: String(localized: "about what you can hold for half an hour"))
            }
            if let cp = profile.criticalPower {
                valueRow(String(localized: "Cycling power"), StudioProfileText.watts(cp), cp,
                         note: String(localized: "Your own value: about what you can hold on the bike for half an hour"))
            }
            if let css = profile.criticalSwimSpeed {
                valueRow(String(localized: "Swim threshold pace"), StudioProfileText.swimPace(css), css,
                         note: String(localized: "Your own value, from your swim test"))
            }
            if let max = profile.maxHeartRate {
                valueRow(String(localized: "Highest pulse"), StudioProfileText.bpm(max), max)
            }
            if let resting = profile.restingHeartRate {
                valueRow(String(localized: "Resting pulse"), StudioProfileText.bpm(resting), resting)
            }
        }
    }

    private var recovery: some View {
        section(String(localized: "Recovery"), photo: "goalPhoto_sleep", symbol: "leaf.fill", tint: ForgeColor.charge) {
            ForEach(profile.recoveryHours.sorted { $0.key.rawValue < $1.key.rawValue }, id: \.key) { kind, estimate in
                valueRow(StudioProfileText.recoveryKind(kind), StudioProfileText.hours(estimate), estimate,
                         note: String(localized: "until your Charge is back to usual"))
            }
        }
    }

    private var habits: some View {
        section(String(localized: "Habits"), photo: "goalPhoto_habits", symbol: "calendar", tint: ForgeColor.rest) {
            let best = profile.adherenceByWeekday.sorted { $0.value.value > $1.value.value }.prefix(3)
            if !best.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "Days you train most reliably"))
                        .font(.system(.callout, weight: .semibold))
                    Text(best.map { StudioWeekdayText.name($0.key) }.joined(separator: ", "))
                        .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                }
                .padding(.vertical, 6)
            }
            if let kept = profile.durationKept {
                valueRow(String(localized: "Share of a session you usually do"), StudioProfileText.percent(kept), kept)
            }
        }
    }

    // MARK: Pieces

    /// One part of the profile: its photo with the title on it, the values in a card joined to its foot (design round
    /// 2026-12-11, "big photos, bold"; the symbol stays for VoiceOver's sake in the label only).
    private func section<Content: View>(_ title: String, photo: String, symbol: String, tint: Color,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StudioPhotoHeader(photo: photo, title: title, height: 120)
                .overlay(alignment: .topTrailing) {
                    StudioDeepSymbol(symbol: symbol, tint: tint, size: 34).padding(12)
                }
            VStack(alignment: .leading, spacing: 0) { content() }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ForgeColor.card)
        }
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
    }

    private func valueRow(_ title: String, _ value: String, _ estimate: StudioEstimate, note: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                Text(value).font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                    .foregroundStyle(ForgeColor.text)
            }
            if let note { Text(note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            if detailed || estimate.basis == .population {
                Text(StudioProfileText.basis(estimate))
                    .font(.system(.caption2))
                    .foregroundStyle(estimate.basis == .population ? ForgeColor.tertiary : ForgeColor.secondary)
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// Words and numbers of the athlete profile, shared with the coach's explanations.
enum StudioProfileText {
    static func basis(_ e: StudioEstimate) -> String {
        switch e.basis {
        case .measured: return String(localized: "Measured")
        case .personal where e.observations == 0: return String(localized: "Your own value")
        case .personal: return String(localized: "Yours, from \(e.observations) sessions")
        case .population: return String(localized: "Typical value, not yet yours")
        }
    }

    static func kg(_ e: StudioEstimate) -> String {
        let f: (Double) -> String = {
            Measurement(value: $0, unit: UnitMass.kilograms)
                .formatted(.measurement(width: .abbreviated, usage: .personWeight,
                                        numberFormatStyle: .number.precision(.fractionLength(0))))
        }
        return e.high - e.low < 1 ? f(e.value) : "\(f(e.low)) – \(f(e.high))"
    }

    static func percent(_ e: StudioEstimate) -> String {
        e.value.formatted(.percent.precision(.fractionLength(0...1)))
    }

    static func bpm(_ e: StudioEstimate) -> String { String(localized: "\(Int(e.value.rounded())) bpm") }

    static func hours(_ e: StudioEstimate) -> String {
        let low = Int(e.low.rounded()), high = Int(e.high.rounded())
        return low == high ? String(localized: "\(low) h") : String(localized: "\(low) to \(high) h")
    }

    /// A pace at a share of critical speed (m/s), as min:ss per km.
    static func pace(_ cs: StudioEstimate, share: Double) -> String {
        guard cs.value > 0 else { return "–" }
        let seconds = Int((1000 / (cs.value * share)).rounded())
        return StudioStepText.pace(seconds) + " /km"
    }

    /// Watts, whole numbers.
    static func watts(_ e: StudioEstimate) -> String { String(localized: "\(Int(e.value.rounded())) W") }

    /// A critical swim speed (m/s) as min:ss per 100 m.
    static func swimPace(_ css: StudioEstimate) -> String {
        guard css.value > 0 else { return "–" }
        return StudioStepText.pace(Int((100 / css.value).rounded())) + " /100 m"
    }

    static func story(_ sentence: StudioProfileStory.Sentence) -> String {
        switch sentence {
        case let .recovers(fast, fastHours, slow, slowHours):
            return String(localized: "You recover faster after \(storyKind(fast)) than after \(storyKind(slow)) (\(fastHours) h against \(slowHours) h).")
        case let .bestDays(days):
            let names = days.map { StudioWeekdayText.name($0) }.formatted(.list(type: .and))
            return String(localized: "Your best days are \(names).")
        case let .keepsLength(percent):
            return String(localized: "You usually do \(percent) % of a planned session.")
        }
    }

    static func storySymbol(_ sentence: StudioProfileStory.Sentence) -> String {
        switch sentence {
        case .recovers: return "leaf.fill"
        case .bestDays: return "calendar"
        case .keepsLength: return "timer"
        }
    }

    static func storyTint(_ sentence: StudioProfileStory.Sentence) -> Color {
        switch sentence {
        case .recovers: return ForgeColor.charge
        case .bestDays: return ForgeColor.rest
        case .keepsLength: return ForgeColor.trainingAccent
        }
    }

    /// A kind of session inside the recovery sentence ("after …").
    private static func storyKind(_ kind: StudioRecoveryKind) -> String {
        switch kind {
        case .heavyLowerBody: return String(localized: "studio.story.kind.heavyLowerBody", defaultValue: "heavy leg days")
        case .heavyUpperBody: return String(localized: "studio.story.kind.heavyUpperBody", defaultValue: "heavy upper-body days")
        case .intervals: return String(localized: "studio.story.kind.intervals", defaultValue: "intervals")
        case .longEndurance: return String(localized: "studio.story.kind.longEndurance", defaultValue: "long sessions")
        case .easyEndurance: return String(localized: "studio.story.kind.easyEndurance", defaultValue: "easy sessions")
        }
    }

    static func recoveryKind(_ kind: StudioRecoveryKind) -> String {
        switch kind {
        case .heavyLowerBody: return String(localized: "After heavy leg days")
        case .heavyUpperBody: return String(localized: "After heavy upper-body days")
        case .intervals: return String(localized: "After intervals")
        case .longEndurance: return String(localized: "After long sessions")
        case .easyEndurance: return String(localized: "After easy sessions")
        }
    }
}
#endif
