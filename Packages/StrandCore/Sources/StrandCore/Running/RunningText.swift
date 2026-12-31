// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-running-strings.md until the catalogue has them)
import Foundation
import StrandTraining

/// The words of "What you could run", "Are you getting fitter", following a route, the step beat and the track, for both
/// phones.
///
/// Analysis migration required: no. Words only.
public enum RunningText {
    /// "48:12", "1:52:30": digits only, the same in every language.
    public static func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds).rounded())
        return s >= 3_600 ? String(format: "%d:%02d:%02d", s / 3_600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// A range as wide as it is meant: full minutes from an hour on, ten seconds below.
    public static func range(_ t: TimeRange) -> (low: String, high: String) {
        func round(_ s: Double, up: Bool) -> Double { let step = t.valueS >= 3_600 ? 60.0 : 10; return (up ? (s / step).rounded(.up) : (s / step).rounded(.down)) * step }
        return (clock(round(t.lowS, up: false)), clock(round(t.highS, up: true)))
    }

    /// A distance in the wearer's unit (`units.distance`) and the phrase that goes with it: "km" and "mi" are sentences of their own.
    static func far(_ id: String, _ key: String, miles: Bool, _ args: (Double) -> [CatalogPhrase.Argument]) -> CatalogPhrase {
        miles ? CatalogPhrase(id + ".miles", key.replacingOccurrences(of: "%.1f km", with: "%.1f mi"), args(1_609.344)) : CatalogPhrase(id, key, args(1_000))
    }
    /// "5:12 /km" or "8:22 /mi", from seconds per kilometre.
    public static func pace(_ secondsPerKm: Double, miles: Bool) -> String {
        miles ? clock(secondsPerKm * 1.609344) + " /mi" : clock(secondsPerKm) + " /km"
    }

    // MARK: What you could run

    public enum Outlook {
        public static let title = CatalogPhrase("outlook.title", "What you could run")
        public static let conditions = CatalogPhrase("outlook.conditions", "On a flat course, in cool weather and without breaks.")
        public static let race = CatalogPhrase("outlook.race", "The distance of your race. Its page adds the course and the weather.")
        public static func time(_ t: TimeRange) -> CatalogPhrase { let r = RunningText.range(t); return CatalogPhrase("outlook.time", "%@ to %@", [.text(r.low), .text(r.high)]) }

        /// What the times rest on, in one sentence. `day` is the run's date as the phone writes it.
        public static func basis(_ b: RunBasis, day: String?, miles: Bool = false) -> CatalogPhrase {
            switch b {
            case .stated(let r):
                return far("outlook.basis.stated", "This rests on the result you entered: %.1f km in %@.", miles: miles) { [.double(r.distanceM / $0), .text(clock(r.seconds))] }
            case .efforts(_, let n) where n > 0:
                return CatalogPhrase("outlook.basis.efforts", "This rests on %lld hard stretches in your runs of the last %lld weeks.", [.int(n), .int(RunOutlook.weeks)])
            case .efforts: return CatalogPhrase("outlook.basis.pace", "This rests on the threshold pace you entered.")
            case .shown(_, let s) where s.hard == true:
                return far("outlook.basis.hard", "This rests on your run of %@: %.1f km in %@.", miles: miles) { [.text(day ?? s.day), .double(s.distanceM / $0), .text(clock(s.seconds))] }
            case .shown(_, let s):
                return far("outlook.basis.easy", "This rests on your run of %@: %.1f km in %@. You may not have given your all, so you could well be faster.",
                           miles: miles) { [.text(day ?? s.day), .double(s.distanceM / $0), .text(clock(s.seconds))] }
            }
        }
        public static func tooFar(longestM: Double, needsM: Double, miles: Bool = false) -> CatalogPhrase {
            far("outlook.tooFar", "Too far to say. Your longest run was %.1f km, from about %.1f km on there is a time here.", miles: miles) { [.double(longestM / $0), .double(needsM / $0)] }
        }
        public static let nothing = CatalogPhrase("outlook.nothing", "No run yet to read this from. Record a run of at least 1.5 km.")
        public static let stopped = CatalogPhrase("outlook.stopped", "No times for now. Have the warning sign looked at first.")
    }

    // MARK: Are you getting fitter

    public enum Fitness {
        public static let title = CatalogPhrase("runFitness.title", "Are you getting fitter?")
        public static func what(bpm: Double) -> CatalogPhrase {
            CatalogPhrase("runFitness.what", "How fast you run at a pulse of %lld, month by month. Only steady kilometres count. Hills and heat are taken out.", [.int(Int(bpm))])
        }
        public static func direction(_ r: RunFitness.Reading) -> CatalogPhrase {
            let percent = Int((abs(r.change ?? 0) * 100).rounded()), months = r.points.count
            switch r.direction {
            case .up: return CatalogPhrase("runFitness.up", "Yes. At the same pulse you are about %lld percent faster than in the first of these months.", [.int(percent)])
            case .down: return CatalogPhrase("runFitness.down", "Not at the moment. At the same pulse you are about %lld percent slower than in the first of these months.", [.int(percent)])
            case .steady: return CatalogPhrase("runFitness.steady", "You hold your level. At the same pulse you are about as fast as before.")
            case .unclear: return CatalogPhrase("runFitness.unclear", "Hard to say. Your runs differ more from each other than the months do.")
            case nil: return CatalogPhrase("runFitness.early", "Too early to say. It takes three months with at least three runs each, you have %lld.", [.int(months)])
            }
        }
        public static let caveat = CatalogPhrase("runFitness.caveat", "Medicines that change your pulse, an illness, little sleep or a new strap position can shift this without your fitness changing.")
        public static let medication = CatalogPhrase("runFitness.medication", "You take a medicine that changes your pulse. This cannot say whether you are getting fitter.")
        /// Why there is no reading, and what would give one. No run at all says it as every page does (`ValueStateText`).
        public static func missing(_ m: RunFitness.Missing) -> CatalogPhrase {
            switch m {
            case .noPulseRange: return CatalogPhrase("runFitness.missing.pulse", "Your resting and your highest pulse are not known yet. They come with some nights and a hard session, or enter them in your profile.")
            case .noRuns: return ValueStateText.sentence(.neverRecorded) ?? advice
            case .notRecorded: return CatalogPhrase("runFitness.missing.recorded", "Your runs have no pulse for each kilometre. Record them here in the app with your strap connected.")
            case .noHeights: return CatalogPhrase("runFitness.missing.heights", "Your runs do not say how much they went uphill, so a slow hill looks like a slow run. Record them outside with this phone.")
            case .hilly: return CatalogPhrase("runFitness.missing.hilly", "Your runs were too hilly to compare. A flatter easy run now and then is enough.")
            case .hot: return CatalogPhrase("runFitness.missing.hot", "It was too hot on your runs to compare them. Cooler days count.")
            case .notSteady: return advice
            }
        }
        static let advice = CatalogPhrase("runFitness.nothing", "No steady run yet with pulse and height. Record easy runs of 20 minutes or more.")
        public static func thin(_ n: Int) -> CatalogPhrase? {
            n > 0 ? CatalogPhrase("runFitness.thin", "%lld months had fewer than three such runs and have no point.", [.int(n)]) : nil
        }
        public static func weather(_ n: Int) -> CatalogPhrase? {
            n > 0 ? CatalogPhrase("runFitness.weather", "For %lld runs the weather is missing, so heat could play a part.", [.int(n)]) : nil
        }
    }

    // MARK: Following a route

    public enum Follow {
        public static func state(_ s: RouteFollower.State) -> CatalogPhrase {
            switch s {
            case .toStart: return CatalogPhrase("follow.toStart", "Go to the route")
            case .on: return CatalogPhrase("follow.on", "On the route")
            case .off: return CatalogPhrase("follow.off", "Off the route")
            case .wrongWay: return CatalogPhrase("follow.wrongWay", "You are running the route backwards")
            case .finished: return CatalogPhrase("follow.finished", "You reached the end of the route")
            case .noSignal: return CatalogPhrase("follow.noSignal", "No position right now")
            }
        }
        /// What is said aloud, once for each event.
        public static func event(_ e: RouteFollower.Event, miles: Bool = false) -> CatalogPhrase {
            switch e {
            case .started: return CatalogPhrase("follow.say.started", "You are on the route.")
            case .leftRoute(let m) where miles: return CatalogPhrase("follow.say.left.miles", "You left the route. It is about %lld yards away.", [.int(Int((m / 9.144).rounded()) * 10)])
            case .leftRoute(let m): return CatalogPhrase("follow.say.left", "You left the route. It is about %lld metres away.", [.int(Int((m / 10).rounded()) * 10)])
            case .backOnRoute: return CatalogPhrase("follow.say.back", "Back on the route.")
            case .wrongWay: return CatalogPhrase("follow.say.wrongWay", "You are running the route backwards.")
            case .rightWay: return CatalogPhrase("follow.say.rightWay", "The direction is right again.")
            case .finished: return CatalogPhrase("follow.say.finished", "You reached the end of the route.")
            case .signalLost: return CatalogPhrase("follow.say.signalLost", "The position is lost for the moment.")
            case .signalBack: return CatalogPhrase("follow.say.signalBack", "The position is back.")
            }
        }
        // Turns
        public static func turn(_ k: RouteTurn.Kind) -> CatalogPhrase {
            switch k {
            case .left: return CatalogPhrase("follow.turn.left", "Turn left")
            case .right: return CatalogPhrase("follow.turn.right", "Turn right")
            case .sharpLeft: return CatalogPhrase("follow.turn.sharpLeft", "Turn sharp left")
            case .sharpRight: return CatalogPhrase("follow.turn.sharpRight", "Turn sharp right")
            case .around: return CatalogPhrase("follow.turn.around", "Turn around")
            }
        }
        /// Said aloud. Whole tens, because nobody counts single metres while running.
        public static func say(_ c: RouteTurnCaller.Call, miles: Bool = false) -> CatalogPhrase {
            let n = max(1, Int((c.inM / (miles ? 9.144 : 10)).rounded())) * 10
            let id = "follow.say.turn." + c.turn.kind.rawValue + (miles ? ".miles" : ""), args: [CatalogPhrase.Argument] = [.int(n)]
            switch (c.turn.kind, miles) {
            case (.left, false): return CatalogPhrase(id, "Turn left in %lld metres.", args)
            case (.right, false): return CatalogPhrase(id, "Turn right in %lld metres.", args)
            case (.sharpLeft, false): return CatalogPhrase(id, "Turn sharp left in %lld metres.", args)
            case (.sharpRight, false): return CatalogPhrase(id, "Turn sharp right in %lld metres.", args)
            case (.around, false): return CatalogPhrase(id, "Turn around in %lld metres.", args)
            case (.left, true): return CatalogPhrase(id, "Turn left in %lld yards.", args)
            case (.right, true): return CatalogPhrase(id, "Turn right in %lld yards.", args)
            case (.sharpLeft, true): return CatalogPhrase(id, "Turn sharp left in %lld yards.", args)
            case (.sharpRight, true): return CatalogPhrase(id, "Turn sharp right in %lld yards.", args)
            case (.around, true): return CatalogPhrase(id, "Turn around in %lld yards.", args)
            }
        }

        // The race against an earlier time
        /// Closer than this the two are level, seconds. The position is not better than that.
        static let level = 3.0
        /// "0:24 ahead of your best here".
        public static func race(aheadS: Double) -> CatalogPhrase {
            if abs(aheadS) < level { return CatalogPhrase("follow.race.level", "Level with your best here") }
            let by: [CatalogPhrase.Argument] = [.text(clock(abs(aheadS)))]
            return aheadS > 0 ? CatalogPhrase("follow.race.ahead", "%@ ahead of your best here", by) : CatalogPhrase("follow.race.behind", "%@ behind your best here", by)
        }
        public static func say(raceAheadS a: Double, isFinal: Bool) -> CatalogPhrase {
            if abs(a) < level { return CatalogPhrase("follow.say.race.level", "Level with your best time here.") }
            let s = Int(abs(a).rounded())
            if isFinal, a > 0 { return CatalogPhrase("follow.say.race.record", "That was your fastest time on this route.") }
            if s < 90 {
                return a > 0 ? CatalogPhrase("follow.say.race.ahead", "%lld seconds ahead of your best time here.", [.int(s)])
                    : CatalogPhrase("follow.say.race.behind", "%lld seconds behind your best time here.", [.int(s)])
            }
            let m = Int((abs(a) / 60).rounded())
            return a > 0 ? CatalogPhrase("follow.say.race.aheadMinutes", "About %lld minutes ahead of your best time here.", [.int(m)])
                : CatalogPhrase("follow.say.race.behindMinutes", "About %lld minutes behind your best time here.", [.int(m)])
        }
        public static func say(_ n: RouteGuide.News, miles: Bool = false) -> CatalogPhrase {
            switch n {
            case .follow(let e): return event(e, miles: miles)
            case .turn(let c): return say(c, miles: miles)
            case .race(let a, let isFinal): return say(raceAheadS: a, isFinal: isFinal)
            }
        }

        // Back before the end
        public static func back(_ k: RouteReturn.Kind) -> CatalogPhrase {
            switch k {
            case .sameWay: return CatalogPhrase("follow.back.sameWay", "The same way back")
            case .path: return CatalogPhrase("follow.back.path", "Along paths on your map")
            case .cut: return CatalogPhrase("follow.back.cut", "Join the route again right here")
            }
        }
        public static func noWayBack(_ n: RouteReturn.Nothing) -> CatalogPhrase {
            switch n {
            case .startIsNear: return CatalogPhrase("follow.back.near", "The start is close by. Look at the map.")
            case .goingOnIsShorter: return CatalogPhrase("follow.back.none", "Going on is the shortest way back.")
            case .goingOnIsAboutAsShort: return CatalogPhrase("follow.back.same", "Going on is hardly longer than turning around.")
            }
        }
        public static let safety = CatalogPhrase("follow.safety", "Watch the road first. The route can be out of date or blocked.")
    }

    // MARK: The beat

    public enum Beat {
        public static let title = CatalogPhrase("stepBeat.title", "Beat for your steps")
        public static func usual(_ u: StepBeat.Usual) -> CatalogPhrase {
            u.runs > 0 ? CatalogPhrase("stepBeat.usual", "You usually take %lld steps a minute, read from %lld runs.", [.int(u.cadence), .int(u.runs)])
                : CatalogPhrase("stepBeat.counted", "You counted %lld steps a minute.", [.int(u.cadence)])
        }
        public static func target(_ t: Int, usual: Int) -> CatalogPhrase {
            t > usual ? CatalogPhrase("stepBeat.target", "The beat is %lld a minute, a little quicker than usual. Take shorter steps, do not run faster.", [.int(t)])
                : CatalogPhrase("stepBeat.hold", "The beat is %lld a minute, as you run anyway. It helps you hold it when you get tired.", [.int(t)])
        }
        public static let count = CatalogPhrase("stepBeat.count", "No runs with a step count yet. Count your steps for 30 seconds on an easy run and enter the number.")
        public static let method = CatalogPhrase("stepBeat.method", "One minute of beats, three minutes of quiet. It stays quiet while you walk, warm up or cool down, and when you hold the rhythm by yourself.")
        public static let promise = CatalogPhrase("stepBeat.promise", "In a study with 5 percent more steps a minute the knee had less to absorb. That this prevents injuries is not shown. Stop when something hurts.")
    }

    // MARK: Track

    public enum Track {
        public static let title = CatalogPhrase("track.title", "Running track")
        public static func lane(_ l: TrackLane) -> CatalogPhrase { CatalogPhrase("track.lane", "Lane %lld: one lap is %.1f m.", [.int(l.lane), .double(l.meters)]) }
        public static let how = CatalogPhrase("track.how", "Start at a line you will pass again. Laps are counted there, and the pace comes from the length of your lane.")
        public static let tapOnly = CatalogPhrase("track.tapOnly", "Your way does not come back to the start. Tap once for each lap.")
        public static let halved = CatalogPhrase("track.halved", "One lap was missed. Both laps have the same time here.")
        public static func lap(_ l: TrackLaps.Lap) -> CatalogPhrase { CatalogPhrase("track.lap", "Lap %lld: %@", [.int(l.number), .text(clock(l.seconds))]) }
    }
}
