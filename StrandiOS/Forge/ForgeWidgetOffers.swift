#if os(iOS)
import Foundation
import StrandCore

/// What the gallery offers as cards, apart from the view, so the tests can walk all of it (`TileProofIOSTests`).
/// The flags say what applies to this wearer; with all of them on, every card of the app is offered.
struct ForgeWidgetOffers {
    /// The chosen theme brings a set of its own (`LumenSet.isOffered`).
    var themeSet = false
    var cycle = false
    var ageless = false
    var coach = false
    /// Whether anything has been eaten at all.
    var foodLogged = false
    /// The two cards behind a switch of their own (`ForgePageCard.isOn`).
    var forgecore = false
    var sober = false

    /// One card on offer.
    struct Offer: Identifiable {
        let widget: ForgeTodayWidget
        let symbol: String
        let title: String
        let subtitle: String
        var id: String { [widget.kind.rawValue, widget.key ?? "", widget.wide == true ? "wide" : ""].joined(separator: ".") }
    }

    struct CardGroup: Identifiable {
        let id: String
        let title: String
        let offers: [Offer]
    }

    /// The chosen theme's own set first and apart (`Theme.widgetSet`), then one group per page, then what belongs to none.
    var groups: [CardGroup] {
        var out: [CardGroup] = []
        if themeSet {
            out.append(CardGroup(id: "theme", title: String(localized: "This theme's widgets"),
                             offers: LumenPiece.allCases.filter { LumenPiece.shows($0.rawValue, cycle: cycle) }.map {
                Offer(widget: .init(kind: .lumen, key: $0.rawValue), symbol: $0.symbol, title: $0.galleryTitle, subtitle: $0.gallerySubtitle)
            }))
        }
        out.append(CardGroup(id: "training", title: String(localized: "Training"), offers: training))
        out.append(CardGroup(id: "food", title: String(localized: "Nutrition"), offers: food))
        out.append(CardGroup(id: "sleep", title: String(localized: "Sleep"), offers: sleep))
        out.append(CardGroup(id: "health", title: String(localized: "Health"), offers: health))
        out.append(CardGroup(id: "more", title: String(localized: "More"), offers: more))
        return out
    }

    func offer(_ widget: ForgeTodayWidget, _ symbol: String, _ title: String, _ subtitle: String) -> Offer {
        Offer(widget: widget, symbol: symbol, title: title, subtitle: subtitle)
    }

    func page(_ card: ForgePageCard, _ symbol: String) -> Offer {
        Offer(widget: .init(kind: .page, key: card.rawValue), symbol: symbol, title: card.title, subtitle: card.gallerySubtitle)
    }

    var training: [Offer] {
        [offer(.init(kind: .trainingLoad), "chart.bar.fill", String(localized: "Training load"),
               String(localized: "Wide · both lanes against your usual")),
         offer(.init(kind: .lastWorkout), "figure.run", String(localized: "Latest workout"),
               String(localized: "Wide · your last session and its Effort")),
         offer(.init(kind: .nextSession), "dumbbell.fill", String(localized: "Next session"),
               String(localized: "Wide · your next planned routine, ready to start")),
         offer(.init(kind: .weekPlan), "calendar", String(localized: "This week's plan"),
               String(localized: "Wide · done and planned days")),
         page(.enough, "checkmark.circle"),
         page(.muscles, "figure.strengthtraining.traditional")]
    }

    var food: [Offer] {
        var out: [Offer] = []
        // Offered only once something has been eaten, as the cycle card is offered only to the people it is for: an
        // empty Nutrition tile is a goal with nothing to weigh against it.
        if foodLogged {
            out.append(offer(.init(kind: .nutrition), "fork.knife", String(localized: "Nutrition"),
                             String(localized: "Small · what is left of today")))
            out.append(page(.nutrients, "leaf.fill"))
        }
        out.append(offer(.init(kind: .water), "drop.fill", String(localized: "Hydration"),
                         String(localized: "Small · water today against your goal")))
        out.append(offer(.init(kind: .dietGoal), "mountain.2.fill", String(localized: "Way to your goal"),
                         String(localized: "Wide · how far your diet plan has come")))
        out.append(page(.fasting, "timer"))
        return out
    }

    var sleep: [Offer] {
        [offer(.init(kind: .lastNight), "moon.fill", String(localized: "Last night"),
               String(localized: "Wide · hours asleep and bedtime")),
         offer(.init(kind: .sleepWeek), "bed.double.fill", String(localized: "Sleep duration"),
               String(localized: "Wide · seven nights against your usual")),
         offer(.init(kind: .tonight), "moon.stars.fill", String(localized: "Tonight"),
               String(localized: "Wide · bedtime for a full night and the alarm")),
         page(.balance, "scalemass"),
         page(.bedtime, "clock"),
         page(.freeDays, "calendar")]
    }

    var health: [Offer] {
        var out: [Offer] = []
        if ageless {
            out.append(offer(.init(kind: .ageless), "hourglass", "AgeLess", String(localized: "Small · your AgeLess age")))
            out.append(offer(.init(kind: .ageless, wide: true), "hourglass", "AgeLess",
                             String(localized: "Wide · your AgeLess age on the age line")))
        }
        out.append(page(.week, "chart.line.uptrend.xyaxis"))
        out.append(offer(.init(kind: .dayHeart), "heart.text.square.fill", String(localized: "Heart rate through the day"),
                         String(localized: "Wide · the whole day, with sleep and workouts")))
        out.append(offer(.init(kind: .liveHeart), "heart.fill", String(localized: "Live heart rate"),
                         String(localized: "Small · a heart beating with your pulse")))
        out.append(offer(.init(kind: .liveHeart, wide: true), "waveform.path.ecg", String(localized: "Live heart rate"),
                         String(localized: "Wide · your heart rate as a curve")))
        out.append(offer(.init(kind: .energy), "flame.fill", String(localized: "Energy"),
                         String(localized: "Wide · what you burned today and its parts")))
        if cycle {
            out.append(offer(.init(kind: .cycle), "drop.fill", String(localized: "Cycle"),
                             String(localized: "Wide · cycle day and phase")))
        }
        out.append(offer(.init(kind: .breathe), "wind", String(localized: "Breathe"),
                         String(localized: "Small · two calm minutes, one tap away")))
        return out
    }

    var more: [Offer] {
        var out = [offer(.init(kind: .goals), "flag.fill", String(localized: "Goals"), String(localized: "Wide · this week's goals")),
                   offer(.init(kind: .momentum), "sparkles", String(localized: "Momentum"),
                         String(localized: "Wide · what matters most right now")),
                   offer(.init(kind: .changes), "chart.line.uptrend.xyaxis", String(localized: "What changed"),
                         String(localized: "Wide · this week against last, in a word")),
                   offer(.init(kind: .whatWorks), "lightbulb.fill", String(localized: "What works"),
                         String(localized: "Wide · the habit that moves your Charge most"))]
        if coach {
            out.append(offer(.init(kind: .coachNote), "bubble.left.fill", String(localized: "Coach note"),
                             String(localized: "Wide · the coach's latest line")))
        }
        if forgecore { out.append(page(.forgecore, "circle.dotted.circle")) }
        if sober { out.append(page(.sober, "leaf")) }
        out.append(offer(.init(kind: .strap), "battery.75percent", String(localized: "Strap"),
                         String(localized: "Small · battery and last sync")))
        return out
    }
}
#endif
