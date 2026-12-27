// i18n: data
import Foundation

/// What has to be said before some habits are stopped, and the few health facts the counter may show. Facts come only
/// from the WHO, the CDC, the NHS or a study, each with its link, and say "can". There is no plan for drinking less
/// step by step, here or anywhere: that belongs to a doctor.
public enum SoberSafety {

    public struct Source: Equatable, Codable, Sendable {
        public let name: String
        public let url: String
    }

    /// Shown before the counter starts; the wearer confirms having read it.
    public struct Notice: Equatable, Codable, Sendable {
        public let id: String
        public let title: CatalogPhrase
        /// Paragraphs, in this order.
        public let body: [CatalogPhrase]
        public let source: Source
        /// Further sources, where one page alone does not carry every sentence.
        public var more: [Source] = []
        public var sources: [Source] { [source] + more }
    }

    static let withdrawal = Notice(
        id: "alcohol.withdrawal",
        title: CatalogPhrase("sober.notice.alcohol.title", "Before you stop drinking"),
        body: [
            CatalogPhrase("sober.notice.alcohol.danger",
                          "If you drink a lot every day, stopping suddenly can be very dangerous. It can lead to seizures and confusion."),
            CatalogPhrase("sober.notice.alcohol.doctor",
                          "In that case, talk to a doctor before you stop. This counter does not replace that."),
            CatalogPhrase("sober.notice.alcohol.emergency",
                          "Call the emergency number right away if you shake badly, get confused, see or hear things that are not there, or have a seizure after stopping."),
        ],
        source: Source(name: "NHS", url: "https://www.nhs.uk/conditions/alcohol-use-disorder/"))

    /// For a counter with a name of the wearer's own. It can be a sleeping pill, a painkiller or a kind of alcohol, and no
    /// list of words would catch every name, so it is always said. The NHS names withdrawal after a sudden stop and has
    /// the doctor reduce the dose; that withdrawal can be dangerous, with seizures, it says on the page about alcohol, so both are named.
    static let ownHabit = Notice(
        id: "custom.withdrawal",
        title: CatalogPhrase("sober.notice.custom.title", "Before you stop"),
        body: [
            CatalogPhrase("sober.notice.custom.danger",
                          "If this is something you take or drink every day, such as a sleeping pill, a tranquilliser, a strong painkiller or alcohol, stopping suddenly can cause withdrawal symptoms, and some can be dangerous."),
            CatalogPhrase("sober.notice.custom.doctor",
                          "In that case, talk to a doctor before you stop. This counter does not replace that. For any other habit you can go on."),
            withdrawal.body[2],
        ],
        source: Source(name: "NHS, diazepam", url: "https://www.nhs.uk/medicines/diazepam/"),
        more: [Source(name: "NHS, alcohol use disorder", url: withdrawal.source.url)])

    /// The notice due before `kind` starts. For alcohol and for every name of one's own always: the app does not ask how
    /// much someone takes and does not judge from an answer whom the danger concerns; the text says it.
    public static func notice(beforeStarting kind: SoberKind) -> Notice? {
        switch kind {
        case .alcohol: return withdrawal
        case .custom: return ownHabit
        case .nicotine, .cannabis, .caffeine, .sugar: return nil
        }
    }

    /// One health fact.
    public struct Fact: Equatable, Codable, Sendable, Identifiable {
        public let id: String
        public let kind: SoberKind
        /// Shown from this day of a stretch without the habit; nil for a fact that fits at any time.
        public let fromDay: Int?
        public let text: CatalogPhrase
        public let source: Source
    }

    static let whoSmoking = Source(
        name: "WHO", url: "https://www.who.int/news-room/questions-and-answers/item/tobacco-health-benefits-of-smoking-cessation")

    public static let facts: [Fact] = [
        fact("alcohol.sleep", .alcohol, nil, "Drinking less can make you sleep deeper and wake up more rested.",
             Source(name: "NHS", url: "https://www.nhs.uk/live-well/alcohol-advice/tips-on-cutting-down-alcohol/")),
        fact("alcohol.longTerm", .alcohol, nil, "In the long run, drinking less can lower blood pressure and the risk of cancer and liver disease.",
             Source(name: "NHS", url: "https://www.nhs.uk/better-health/drink-less/")),
        fact("nicotine.minutes", .nicotine, 0, "Within 20 minutes after the last cigarette, heart rate and blood pressure can drop.", whoSmoking),
        fact("nicotine.carbonMonoxide", .nicotine, 1, "After 12 hours without a cigarette, the carbon monoxide in the blood can be back to normal.", whoSmoking),
        fact("nicotine.circulation", .nicotine, 14, "Two to twelve weeks after the last cigarette, circulation and lung function can improve.", whoSmoking),
        fact("nicotine.cough", .nicotine, 30, "One to nine months after the last cigarette, coughing and shortness of breath can ease.", whoSmoking),
        fact("nicotine.year", .nicotine, 365, "One year after the last cigarette, the added risk of heart disease can be about half that of someone who smokes.", whoSmoking),
        fact("cannabis.firstWeeks", .cannabis, 0, "After stopping, you can be irritable, sleep badly and have less appetite for a while.",
             Source(name: "WHO", url: "https://www.who.int/teams/mental-health-and-substance-use/alcohol-drugs-and-addictive-behaviours/drugs-psychoactive/cannabis")),
        fact("caffeine.headache", .caffeine, 0, "After the last caffeine, a headache can start within a day and last a few days.",
             Source(name: "Juliano and Griffiths, 2004", url: "https://pubmed.ncbi.nlm.nih.gov/15448977/")),
        fact("caffeine.sleep", .caffeine, nil, "Caffeine can shorten sleep even when it was six hours before bed.",
             Source(name: "Drake et al., 2013", url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC3805807/")),
        fact("sugar.risk", .sugar, nil, "Eating less added sugar can lower the risk of tooth decay and of being overweight.",
             Source(name: "WHO", url: "https://www.who.int/news/item/04-03-2015-who-calls-on-countries-to-reduce-sugars-intake-among-adults-and-children")),
    ]

    private static func fact(_ id: String, _ kind: SoberKind, _ fromDay: Int?, _ text: String, _ source: Source) -> Fact {
        Fact(id: id, kind: kind, fromDay: fromDay, text: CatalogPhrase("sober.fact.\(id)", text), source: source)
    }

    /// The facts that fit now: the ones that fit at any time and, while it counts "none", the ones whose day has come.
    public static func facts(for status: SoberCounter.Status) -> [Fact] {
        facts.filter { f in
            guard f.kind == status.kind else { return false }
            guard let from = f.fromDay else { return true }
            return status.goal == .none && status.state == .counting && status.days >= from
        }
    }
}
