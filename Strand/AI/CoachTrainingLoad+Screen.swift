import Foundation
import StrandAnalytics

/// The Training Load screen's reading (`TrainingLoadPreparation.Prepared`, what `TrainingLoadModel` shows) rendered for
/// the model. Shared with the Android core, which prepares the same reading (`CoreTrainingLoad`).
extension CoachTrainingLoadBrief {
    static func text(_ p: TrainingLoadPreparation.Prepared) -> String {
        var lines = ["TRAINING LOAD (the app's Training Load screen; three lanes, each in its own unit — never add "
                     + "or convert them)"]
        lines.append("Statement: " + statement(p.statement))
        lines.append("")
        lines.append(contentsOf: laneLines("Strength", unit: "weighted working sets", lane: p.strength,
                                           verdict: p.strengthVerdict,
                                           coverage: "RPE-rated working sets"))
        lines.append("  performance evidence (e1RM of the main lifts): \(evidence(LaneEvidence(p.response.direction)))")
        lines.append(contentsOf: laneLines("Cardio", unit: "heart-rate load (TRIMP)", lane: p.cardio,
                                           verdict: p.cardioVerdict,
                                           coverage: "sessions priced from heart rate"))
        lines.append("  performance evidence (\(cardioSource(p.cardioEvidence.source))): "
                     + evidence(p.cardioEvidence.evidence))
        lines.append(contentsOf: laneLines("Session load", unit: "RPE × minutes", lane: p.session,
                                           verdict: nil, coverage: "rated sessions"))
        lines.append("")
        lines.append(contentsOf: outlookLines(p.outlook))
        lines.append("Recovery over the last 7 nights: \(p.recovery.state.rawValue)")
        if !p.history.isEmpty {
            lines.append("Week-end bands, oldest first:")
            lines.append("  strength: " + p.history.map { $0.strength.map(bandPhrase) ?? "-" }.joined(separator: ", "))
            lines.append("  cardio: " + p.history.map { $0.cardio.map(bandPhrase) ?? "-" }.joined(separator: ", "))
        }
        lines.append("")
        lines.append("How to read this: bands compare with the wearer's own usual, not with anyone else. A verdict "
                     + "(productive, overreaching, …) exists only where performance evidence supports it; where a "
                     + "lane says 'load only', describe the load and do not claim it is working or harmful. Far above "
                     + "usual is no problem by itself and no reason to hold the wearer back. A lane "
                     + "without a band has too little history — say so instead of guessing.")
        return lines.joined(separator: "\n")
    }

    /// The top of the screen: how much is good, how much it was and whether the wearer copes with it. Nil without a reading.
    static func scaleText(_ scale: TrainingLoadScale?, nights: RecoveryState?) -> String? {
        guard let scale else { return nil }
        var lines = ["AMOUNT AND STRAIN (what the wearer reads first on that screen)",
                     "Headline: " + TrainingLoadScaleText.headline(scale)]
        for lane in [scale.strength, scale.cardio].compactMap({ $0 }) {
            var parts = [TrainingLoadScaleText.amount(lane.reading)]
            if !scale.unrated {
                parts.append("rated \(TrainingLoadScaleText.word(lane.reading.word))")
                parts.append(TrainingLoadScaleText.mark(lane))
            }
            if let sentence = TrainingLoadScaleText.sentence(lane, scale: scale) { parts.append(sentence) }
            lines.append("  \(lane.reading.lane.rawValue), last 7 days: " + parts.joined(separator: " · "))
        }
        let reasons = TrainingLoadScaleText.reasons(scale, nights: nights ?? .unknown)
        if !reasons.isEmpty { lines.append("Why: " + reasons.joined(separator: "; ")) }
        if let feeling = scale.feeling { lines.append("The wearer said this week felt: \(feeling.rawValue)") }
        if scale.unrated { lines.append("The wearer asked not to have the amount rated: do not call it too little or a lot.") }
        lines.append("The amount is rated against what is good for health (cardio 150 to 300 active minutes, strength 2 days), "
                     + "not against the wearer's own usual: too little stays too little when it is usual. A lot is never too much "
                     + "by itself. Say it is too much only when the headline does, and never that the wearer is overtrained.")
        return lines.joined(separator: "\n")
    }

    static func laneLines(_ name: String, unit: String, lane: TrainingLoadPreparation.Lane, verdict: LaneVerdict?,
                          coverage: String) -> [String] {
        var head = "\(name) (\(unit)): last 7 days \(number(lane.sevenDayTotal))"
        if lane.isLowerBound { head += " (lower bound: some days could not be measured)" }
        var lines = [head]
        var comparison: [String] = []
        if let change = lane.trend?.percentChange { comparison.append("vs usual \(percent(change))") }
        if let band = lane.reading?.band {
            let edges = lane.reading?.thresholds?.isPersonal == true ? "personal range" : "provisional edges"
            comparison.append("band: \(bandPhrase(band)) (\(edges))")
        }
        if let reading = lane.reading, let note = guardNote(reading.guardState, band: reading.band) {
            comparison.append(note)
        }
        if let weekOverWeek = lane.weekOverWeek { comparison.append("week over week \(percent(weekOverWeek))") }
        if let monotony = lane.distribution?.monotony {
            comparison.append("monotony " + String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), monotony))
        }
        if !comparison.isEmpty { lines.append("  " + comparison.joined(separator: " · ")) }
        if let verdict { lines.append("  verdict: " + verdictText(verdict)) }
        if lane.possibleCount > 0 {
            lines.append("  coverage: \(lane.measuredCount) of \(lane.possibleCount) \(coverage)")
        }
        return lines
    }

    /// Room left today and the settling day, per lane — where the edges are, not a target.
    static func outlookLines(_ outlook: TrainingLoadPreparation.Outlook) -> [String] {
        var lines: [String] = []
        for (name, unit, room, settles) in [("Strength", "weighted sets", outlook.strengthRoom, outlook.strengthSettles),
                                            ("Cardio", "TRIMP", outlook.cardioRoom, outlook.cardioSettles)] {
            var parts: [String] = []
            if let room {
                parts.append("room today \(number(room.beforeAbove)) \(unit) before above usual"
                             + (room.beforeWellAbove.map { ", \(number($0)) before well above usual" } ?? ""))
            }
            if let settles { parts.append("back to usual on \(settles) if every day from now is rest") }
            if !parts.isEmpty { lines.append("\(name): " + parts.joined(separator: "; ")) }
        }
        guard !lines.isEmpty else { return [] }
        return ["Room and settling (edges of the usual week, not targets):"] + lines.map { "  " + $0 }
    }
}
