// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-sharing-and-voice-strings.md)
import Foundation
import StrandTraining

// FigureVoice.swift: how each of the three talks. Svea is warm and a little cheeky, Marv says little, Grist reports as on a parade
// ground and never laughs. What is said follows from the facts in `Figure`; only the words are somebody's own.
//
// Analysis migration required: no.

public extension Figure {
    /// Counts the days, so a picture and a remark change from one day to the next and stay the same within one.
    static func turn(on day: String) -> Int { abs(StudioDay.days(from: "2026-01-01", to: day) ?? 0) }

    /// What the messages it says have in common, as far as a remark goes.
    internal enum Remark: String, CaseIterable, Sendable { case read, go, easy, done, steps, bed, back }

    /// Nil where a remark could say more than is known, such as an illness or a night that is not there.
    internal static func remarkGroup(_ kind: String) -> Remark? {
        switch kind {
        case "recoveryRead", "morningTalk": return .read
        case "advice.planned", "advice.behindGoal", "advice.steady", "advice.cardioWellAbove", "advice.strengthWellAbove": return .go
        case "restDayNeeded", "advice.plannedShorter", "advice.lowCharge", "advice.bothWellAbove", "advice.strainedRecovery": return .easy
        case "advice.done", "workoutMoment", "personal-best": return .done
        case "stepGoalReached": return .steps
        case "sleep-debt", "sleepCatchUp", "bedtimeTarget": return .bed
        case "backOnFeet", "state.welcomeBack": return .back
        default: return nil
        }
    }

    /// A few words of its own under a message it says. The caller asks for none while the figure keeps quiet (`Shown.quiet`).
    static func remark(_ kind: String, by who: Person, on day: String) -> CatalogPhrase? {
        guard let g = remarkGroup(kind) else { return nil }
        let all = who.remarks(g)
        return all[turn(on: day) % all.count]
    }

    /// Every remark for today by the kind of its message, for a phone that asks once.
    static func remarks(by who: Person, on day: String) -> [String: CatalogPhrase] {
        Dictionary(uniqueKeysWithValues: MessageKinds.figureKinds.compactMap { k in remark(k, by: who, on: day).map { (k, $0) } })
    }
}

extension Figure.Person {
    private func own(_ topic: String, _ texts: [String]) -> [CatalogPhrase] {
        texts.enumerated().map { CatalogPhrase("figure.\(topic).\(rawValue)\($0.offset + 1)", $0.element) }
    }

    func remarks(_ g: Figure.Remark) -> [CatalogPhrase] { own("remark." + g.rawValue, remarkTexts(g)) }

    private func remarkTexts(_ g: Figure.Remark) -> [String] {
        switch (self, g) {
        case (.svea, .read): return ["I looked it up for you.", "Hot off the press."]
        case (.svea, .go): return ["I am in. Are you?", "I will bring the good mood."]
        case (.svea, .easy): return ["Slow counts too.", "Take it easy. I will do the same."]
        case (.svea, .done): return ["High five!", "I am a little proud."]
        case (.svea, .steps): return ["Your shoes say thank you.", "Look at those feet go!"]
        case (.svea, .bed): return ["Shh. The sheep are waiting.", "I am already in my pajamas."]
        case (.svea, .back): return ["So good to see you!"]
        case (.marv, .read): return ["Just so you know.", "Quick look."]
        case (.marv, .go): return ["I will be here.", "One thing at a time."]
        case (.marv, .easy): return ["Easy does it.", "No rush."]
        case (.marv, .done): return ["Solid.", "Respect."]
        case (.marv, .steps): return ["Those add up.", "Step by step."]
        case (.marv, .bed): return ["One more page, then sleep.", "Lamp off soon."]
        case (.marv, .back): return ["There you are."]
        case (.grist, .read): return ["Daily report.", "Read and understood?"]
        case (.grist, .go): return ["Laces tied? Good.", "I have the stopwatch ready."]
        case (.grist, .easy): return ["At ease.", "Rest is part of the service."]
        case (.grist, .done): return ["I have nothing to criticize. Unusual.", "Noted. With approval."]
        case (.grist, .steps): return ["Feet, dismissed.", "Orderly marching."]
        case (.grist, .bed): return ["Lights out.", "The hot-water bottle is ready."]
        case (.grist, .back): return ["Present again. Very good."]
        }
    }

    /// Its own sentences about a topic; the shared ones of `Figure.phrases` follow when these were said.
    func phrases(_ t: Figure.Topic, _ f: Figure.Facts) -> [CatalogPhrase] {
        // The second sentence about a short night looks ahead, so it is the one that is still true in the evening.
        if t == .shortNight, f.late { return Array(own(t.rawValue, texts(t, f)).suffix(1)) }
        return own(t == .race ? "race.\(f.raceIn ?? 0)" : t.rawValue, texts(t, f))
    }

    private func texts(_ t: Figure.Topic, _ f: Figure.Facts) -> [String] {
        switch (self, t) {
        case (_, .workout): return []
        case (.svea, .race) where f.raceIn == 1: return ["Tomorrow is the day. I am excited for two."]
        case (.svea, .race) where f.raceIn == 0: return ["Race day! Smile at the start, it helps."]
        case (.marv, .race) where f.raceIn == 1: return ["Your race is tomorrow. Tonight, just rest."]
        case (.marv, .race) where f.raceIn == 0: return ["Race day. Nice and calm, then go."]
        case (.grist, .race) where f.raceIn == 1: return ["Race tomorrow. Shoes ready, then sleep."]
        case (.grist, .race) where f.raceIn == 0: return ["Race day. Chin up, shoulders down."]
        case (_, .race): return []
        case (.svea, .welcomeBack): return ["You are back! I kept your spot warm."]
        case (.svea, .medal): return ["New medal! I may have cheered out loud."]
        case (.svea, .shortNight): return ["Short night, hm? We will take it easy today.", "Tonight we both go to bed on time. Deal?"]
        case (.svea, .longNight): return ["Look at you, all rested. I am a little jealous."]
        case (.svea, .restDay): return ["Sofa day! I brought the blanket.", "Rest day. My book and I approve."]
        case (.svea, .ready): return ["You look ready. I already tied my hair.", "Today feels good. Are we doing this?"]
        case (.marv, .welcomeBack): return ["Hey. Good to see you."]
        case (.marv, .medal): return ["New medal. Respect."]
        case (.marv, .shortNight): return ["Short night. Slow start. All good.", "Early to bed tonight. Trust me."]
        case (.marv, .longNight): return ["Long sleep. Good call."]
        case (.marv, .restDay): return ["Rest day. I saved you a spot.", "Doing nothing is also a skill."]
        case (.marv, .ready): return ["You are ready. I can tell.", "Good day to go a little harder."]
        case (.grist, .welcomeBack): return ["Back at your post. Good."]
        case (.grist, .medal): return ["A new medal. I have something in my eye."]
        case (.grist, .shortNight): return ["Short night noted. Reduced duty today.", "Lights out early tonight. That is an order."]
        case (.grist, .longNight): return ["A full night of sleep. Exemplary."]
        case (.grist, .restDay): return ["Rest day. Sit down. That is an order.", "Today the sofa is your post."]
        case (.grist, .ready): return ["You are fit for duty. Make use of it.", "Rested, upright, ready. Carry on."]
        }
    }
}
