// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation
import StrandAnalytics

/// The one sentence for each `ValueState` and, where there is one, what to do next.
public enum ValueStateText {
    /// Nil for a measured value: there is nothing to say.
    public static func sentence(_ s: ValueState, metric: MetricStates.Metric? = nil) -> CatalogPhrase? {
        switch s {
        case .measured: return nil
        case .estimated(let from): return estimated(from)
        case .learning(let days):
            let nights = metric?.isNightly ?? true
            if nights { return days == 1 ? CatalogPhrase("value.learning.night", "Still learning. One more night.") : CatalogPhrase("value.learning.nights", "Still learning. %lld more nights.", [.int(days)]) }
            return days == 1 ? CatalogPhrase("value.learning.day", "Still learning. One more day.") : CatalogPhrase("value.learning.days", "Still learning. %lld more days.", [.int(days)])
        case .wornTooLittle(let seconds?):
            let minutes = max(1, (seconds + 59) / 60)
            if minutes >= 90 { return CatalogPhrase("value.wornTooLittle.hours", "Not worn long enough yet. About %lld more hours.", [.int((minutes + 30) / 60)]) }
            return minutes == 1 ? CatalogPhrase("value.wornTooLittle.minute", "Not worn long enough yet. About one more minute.")
                : CatalogPhrase("value.wornTooLittle.minutes", "Not worn long enough yet. About %lld more minutes.", [.int(minutes)])
        case .wornTooLittle(nil):
            return metric?.isNightly ?? false ? CatalogPhrase("value.wornTooLittle.night", "Your strap recorded too little last night.")
                : CatalogPhrase("value.wornTooLittle", "Too few readings so far today.")
        case .moved: return CatalogPhrase("value.moved", "You were moving too much to measure this.")
        case .notWorn: return metric?.isNightly ?? false ? CatalogPhrase("value.notWorn.night", "You did not wear your strap last night.") : CatalogPhrase("value.notWorn", "Your strap was not on your wrist.")
        case .neverRecorded: return CatalogPhrase("value.neverRecorded", "Nothing recorded yet.")
        case .notSupported: return CatalogPhrase("value.notSupported", "Your strap does not measure this.")
        case .afterNight: return CatalogPhrase("value.afterNight", "Comes after your next night.")
        case .notLoaded: return CatalogPhrase("value.notLoaded", "Still on your strap.")
        case .notConnected: return CatalogPhrase("value.notConnected", "Your strap is not connected.")
        case .unclear: return CatalogPhrase("value.unclear", "No value today. The app cannot tell why.")
        }
    }

    static func estimated(_ from: ValueState.From) -> CatalogPhrase {
        switch from {
        case .neighbours: return CatalogPhrase("value.estimated.neighbours", "Estimated from the readings before and after.")
        case .watch: return CatalogPhrase("value.estimated.watch", "Estimated. A watch measures only now and then.")
        case .partial: return CatalogPhrase("value.estimated.partial", "Estimated. Part of the data is missing.")
        case .shortBaseline: return CatalogPhrase("value.estimated.shortBaseline", "Estimated. The app is still getting to know you.")
        case .pulseOnly: return CatalogPhrase("value.estimated.pulseOnly", "Estimated from your pulse alone.")
        case .beats: return CatalogPhrase("value.estimated.beats", "Estimated from the time between your heartbeats.")
        case .unconfirmed: return CatalogPhrase("value.estimated.unconfirmed", "Your strap's own figure. Nobody has confirmed how accurate it is.")
        }
    }

    /// The next step, nil when waiting or nothing is all there is to do.
    public static func next(_ s: ValueState, metric: MetricStates.Metric? = nil) -> CatalogPhrase? {
        let nightly = metric?.isNightly ?? false
        switch s {
        case .measured, .estimated, .notSupported, .unclear: return nil
        case .learning: return nightly ? CatalogPhrase("value.next.nights", "Wear your strap at night.") : nil
        case .wornTooLittle: return nightly ? CatalogPhrase("value.next.fit", "Wear your strap snug, a finger's width above the wrist bone.") : CatalogPhrase("value.next.keepOn", "Keep your strap on.")
        case .moved: return CatalogPhrase("value.next.still", "It works again once you are calm.")
        case .notWorn: return nightly ? CatalogPhrase("value.next.tonight", "Wear your strap tonight.") : CatalogPhrase("value.next.putOn", "Put your strap on.")
        case .neverRecorded: return metric == .trainingLoad ? CatalogPhrase("value.next.train", "It starts with your first workout.") : nightly ? CatalogPhrase("value.next.tonight", "Wear your strap tonight.") : CatalogPhrase("value.next.putOn", "Put your strap on.")
        case .afterNight: return CatalogPhrase("value.next.tonight", "Wear your strap tonight.")
        case .notLoaded, .notConnected: return CatalogPhrase("value.next.sync", "Keep your strap near your phone with the app open.")
        }
    }
}
