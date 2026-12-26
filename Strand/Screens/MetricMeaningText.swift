import Foundation

// Analysis migration required: no. Words only, the same on both phones (`CoreCharts`).

/// What a value means and how it is made, for the folded end of its page. Nil for a value that only has a number to say.
enum MetricMeaningText {
    struct Text: Equatable {
        let means: String
        let made: String
    }

    static func text(_ key: String) -> Text? {
        switch key {
        case "recovery":
            return Text(means: String(localized: "Charge says how ready your body is today. A high one leaves room for a hard day, a low one asks for an easy one."),
                        made: String(localized: "It compares last night's HRV, resting pulse, breathing, skin temperature and sleep with your own usual values."))
        case "strain":
            return Text(means: String(localized: "Effort says how hard your heart worked over the day, workouts and everyday movement together."),
                        made: String(localized: "It adds up how far your pulse rose above rest, measured against your own resting and highest pulse."))
        case "sleep_performance":
            return Text(means: String(localized: "Rest says how well a night did its work."),
                        made: String(localized: "It weighs how long you slept against what you needed, how calm the night was, how regular your times are and how much deep and REM sleep you got."))
        case "hrv":
            return Text(means: String(localized: "The gap between two heartbeats keeps changing. A wider swing usually means a more rested body. Compare it only with your own usual, never with anyone else's."),
                        made: String(localized: "Read from the time between your heartbeats while you sleep."))
        case "rhr":
            return Text(means: String(localized: "How calmly your heart beats when nothing asks anything of it. It falls as you get fitter and rises with illness, alcohol or a short night."),
                        made: String(localized: "The calmest minutes of your main sleep."))
        case "resp_rate":
            return Text(means: String(localized: "How often you breathe in a minute while you sleep. It hardly changes from night to night, so a clear rise can be an early sign of illness."),
                        made: String(localized: "Read from the rhythm your breath leaves in your heartbeat."))
        case "spo2":
            return Text(means: String(localized: "How much of the oxygen your blood can carry it does carry. Most people lie between 95 and 100 % at sea level."),
                        made: String(localized: "Measured with light through the skin while you sleep."))
        case "skin_temp":
            return Text(means: String(localized: "How warm your skin was overnight. The change against your own usual says more than the figure itself."),
                        made: String(localized: "Measured at the wrist while you sleep."))
        case "steps", "steps_est":
            return Text(means: String(localized: "How much you moved on foot over the day."),
                        made: String(localized: "Counted from the movement of your wrist, or taken from the source you connected."))
        case "sleep_total_min":
            return Text(means: String(localized: "How long you were really asleep, without the time awake in bed."),
                        made: String(localized: "Read from your movement and your pulse during the night."))
        case "vo2max", "vo2max_est", "vo2max_measured":
            return Text(means: String(localized: "How much oxygen your body can use when it works at its hardest. It rises with endurance training and is one of the best signs of fitness."),
                        made: String(localized: "Estimated from your pulse and your workouts, or taken from a test or a source you connected."))
        case "weight":
            return Text(means: String(localized: "A single weighing swings with water and food. The trend is what counts."),
                        made: String(localized: "The line smooths your weighings, so one odd morning does not move it much."))
        case "stress":
            return Text(means: String(localized: "How activated your body is compared with your own usual, from calm to tense. It also rises with sport, coffee, heat and joy."),
                        made: String(localized: "It compares your pulse and the time between your heartbeats with your own last weeks."))
        case "energy":
            return Text(means: String(localized: "What your body burned over the day: what it needs at rest and what you added by moving."),
                        made: String(localized: "Estimated from your body data, your pulse and your workouts."))
        case "blood_pressure":
            return Text(means: String(localized: "The higher figure is the pressure while the heart beats, the lower one the pressure between two beats."),
                        made: String(localized: "Taken from the readings you entered or connected."))
        default:
            return nil
        }
    }
}
