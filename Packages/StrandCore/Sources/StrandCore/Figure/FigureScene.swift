import Foundation

// FigureScene.swift: what the figure does. A gesture is a clip of its name (`Tools/figure_clips.py`), from standing at rest back to standing
// at rest. For a phone without the clip it is also a few pictures one after another with a small movement of the whole body, a hop or a lean.
// Which gestures fit follows from the facts of the day and from the place; the phones play what they are handed and decide nothing.
//
// The rules: it reacts to good news, never to a bad value. With somebody ill or on a break it rests, whatever else is true. Nobody sees the
// same gesture twice in a row.
//
// Analysis migration required: no.

public extension Figure {
    /// Stored as the last one shown, so never change a raw value.
    enum Gesture: String, Codable, CaseIterable, Sendable {
        case cheer, proud, wave, idea, listen, stretch, yawn, warmUp, relax, playful, funny
        /// The clothes and props of an hour (`Outfit`).
        case morning, training, after, restDay, night
    }

    /// The gestures somebody shows in painted pictures alone, on every phone: Svea's clothes of an hour and her blanket are painted, her clips
    /// know only her shirt and leggings.
    static let painted: [Person: Set<Gesture>] = [.svea: [.morning, .training, .after, .restDay, .night, .relax]]

    /// One picture and how the body stands in it. Lengths are for a figure 164 points high and grow and shrink with it.
    struct Step: Equatable, Codable, Sendable {
        public var picture: String
        public var ms: Int
        /// Points off the ground, and degrees to the right about the soles.
        public var lift: Double, lean: Double
        public init(picture: String, ms: Int, lift: Double = 0, lean: Double = 0) { self.picture = picture; self.ms = ms; self.lift = lift; self.lean = lean }
    }

    struct Scene: Equatable, Codable, Sendable {
        public var gesture: Gesture
        public var steps: [Step]
        /// The picture it stays in after the pictures, and the only one shown where nothing may move.
        public var end: String
        /// The picture the clip begins and ends in; without one the picture it stays in.
        public var stand: String
        /// It has no clip (`Figure.painted`), and nobody walks off out of it: the walk shows other clothes.
        public var painted: Bool
        public init(gesture: Gesture, steps: [Step], end: String, stand: String, painted: Bool = false) {
            self.gesture = gesture; self.steps = steps; self.end = end; self.stand = stand; self.painted = painted
        }

        /// The picture it stands in before and after, where the phone plays the clip (`moving`) and where it does not.
        public func rests(moving: Bool) -> String { moving ? stand : end }
    }

    /// Where it may stand. A new place is a new case, so the switch in one core function covers all of them.
    enum Spot: String, Codable, CaseIterable, Sendable {
        /// Beside the message on Today, and at the foot of Today while no message has it.
        case today, pageEnd
        /// Beside an earned medal, on the summary of a workout just saved, on the page of Core Battery, where a list is still empty.
        case medal, workout, battery, empty
    }

    /// What fits the day, the reaction to it first. At least two, all different.
    static func gestures(_ f: Facts, at spot: Spot = .today) -> [Gesture] {
        if f.quiet { return f.late ? [.night, .relax] : [.restDay, .relax] }
        switch spot {
        case .today, .pageEnd: return reactions(f)
        case .medal: return [.cheer, .proud, .playful, .wave]
        case .workout: return celebrates(f) ? [.cheer, .after, .proud, .stretch, .funny] : [.after, .proud, .stretch, .funny]
        // Beside a value it never reacts to the value.
        case .battery: return f.late ? [.relax, .night, .listen] : [.idea, .stretch, .relax, .listen]
        case .empty: return [.idea, .wave, .listen, .funny, .playful]
        }
    }

    private static func celebrates(_ f: Facts) -> Bool { f.newMedal || f.workout.flatMap(words) != nil }

    private static func reactions(_ f: Facts) -> [Gesture] {
        if celebrates(f) { return [.cheer, .proud, .playful, .wave, .funny] }
        if f.back { return [.wave, .listen, .idea, .funny] }
        if f.late { return [.relax, .night, .yawn, .listen] }
        if f.justTrained { return [.after, .proud, .stretch, .funny] }
        // Nobody on the way back is warmed up for a hard day; a session of the plan stands.
        let warm = !f.over && (f.planned || (!f.easing && (f.raceIn == 0 || f.stance == .push)))
        if let n = f.nightDelta, n <= shortNightMinutes, !f.trained {
            return warm ? [.yawn, .warmUp, .stretch, .relax, .funny] : [.yawn, .stretch, .relax, .funny]
        }
        if warm { return [.warmUp, .training, .stretch, .playful, .idea] }
        if f.stance == .rest, !f.planned { return [.stretch, .restDay, .relax, .funny, .listen] }
        if f.morning { return [.wave, .morning, .stretch, .idea, .funny] }
        return [.wave, .idea, .stretch, .playful, .listen, .funny]
    }

    /// The gestures of a place in the order they are played: the reaction first, the others in another order every day.
    static func scenes(_ f: Facts, at spot: Spot = .today, by who: Person, turn: Int) -> [Scene] {
        let all = gestures(f, at: spot)
        let others = Array(all.dropFirst())
        guard let first = all.first, !others.isEmpty else { return all.map(who.scene) }
        let from = turn % others.count
        var order: [Gesture] = [first]
        order.append(contentsOf: others[from...])
        order.append(contentsOf: others[..<from])
        return order.map(who.scene)
    }

    /// When it appears: the reaction to the day, or the one after it where that was the last one seen.
    static func arrival(_ scenes: [Scene], last: String?) -> Scene? { arrival(scenes.map(\.gesture.rawValue), last: last).map { scenes[$0] } }
    /// For a tap: the one after the last one seen, round and round.
    static func next(_ scenes: [Scene], last: String?) -> Scene? { next(scenes.map(\.gesture.rawValue), last: last).map { scenes[$0] } }

    /// The same by the gestures' names, for a phone that holds the scenes itself.
    static func arrival(_ names: [String], last: String?) -> Int? { names.isEmpty ? nil : names.count > 1 && names[0] == last ? 1 : 0 }
    static func next(_ names: [String], last: String?) -> Int? { names.isEmpty ? nil : ((names.firstIndex { $0 == last } ?? -1) + 1) % names.count }
}

public extension Figure.Gesture {
    /// The clothes it is played in; nil for the usual ones.
    var outfit: Figure.Outfit? {
        switch self {
        case .morning: return .morning
        case .training: return .training
        case .after: return .after
        case .restDay: return .rest
        case .night: return .night
        default: return nil
        }
    }
}

public extension Figure.Person {
    /// The gestures shown in painted pictures, never as a clip.
    var painted: Set<Figure.Gesture> { Figure.painted[self] ?? [] }

    /// The clips somebody needs before any of them is played: the ways in and out and the gestures that are not painted.
    var clips: [String] { ["walkL", "halt", "start", "walkR"] + Figure.Gesture.allCases.filter { !painted.contains($0) }.map(\.rawValue) }

    /// Standing at rest in those clothes, as every clip begins and ends, or in the painted picture of clothes no clip knows.
    func standing(_ outfit: Figure.Outfit?) -> String {
        guard let outfit else { return "figure_\(rawValue)" }
        return painted.contains { $0.outfit == outfit } ? still(.calm, outfit) : "figure_\(rawValue)_\(outfit.rawValue)0"
    }

    /// The clips of the way out after that gesture.
    func leaving(_ outfit: Figure.Outfit?, after scene: Figure.Scene?) -> [String] { scene?.painted == true ? [] : leaving(outfit) }

    func scene(_ g: Figure.Gesture) -> Figure.Scene {
        func p(_ look: String) -> String { "figure_\(rawValue)_\(look)" }
        func s(_ look: String, _ ms: Int, lift: Double = 0, lean: Double = 0) -> Figure.Step { Figure.Step(picture: p(look), ms: ms, lift: lift, lean: lean) }
        /// One picture that rocks a little.
        func sway(_ look: String, _ by: Double = 1.5) -> [Figure.Step] { [s(look, 450, lean: -by), s(look, 450, lean: by), s(look, 350)] }
        let steps: [Figure.Step]
        switch g {
        case .cheer: steps = [s("cheer1", 260), s("cheer2", 280, lift: 7), s("cheer1", 200), s("cheer2", 280, lift: 7), s("cheer1", 200), s("cheer2", 700)]
        case .proud: steps = [s("proud", 300, lift: 3), s("proud", 300), s("proud", 500, lean: -1.5), s("proud", 400)]
        case .wave: steps = sway("waving", 2) + [s("waving", 350, lean: -2), s("waving", 350)]
        case .idea: steps = [s("calm", 220, lift: 3), s("calm", 700)]
        case .listen: steps = [s("calm2", 600, lean: -2), s("calm2", 500)]
        case .stretch: steps = [s("stretch1", 1_000, lean: -1), s("stretch2", 1_000, lean: 1), s("stretch1", 800, lean: -1), s("calm2", 300)]
        case .yawn: steps = [s("sleepy", 500), s("yawn", 1_500, lean: -1.5), s("sleepy", 500)]
        case .warmUp:
            var run: [Figure.Step] = []
            for _ in 0..<3 { run.append(s("run1", 230, lift: 3)); run.append(s("run2", 230, lift: 3)) }
            // It stays in the clothes it ran in.
            run.append(s(painted.contains(.training) ? "action" : "training", 300))
            steps = run
        case .relax: steps = [s("relax", 900, lean: -1), s("relax", 900, lean: 1), s("relax", 500)]
        case .playful: steps = sway("fun1", 3)
        case .funny: steps = [s("fun2", 250, lift: 2), s("fun2", 900)]
        case .morning: steps = sway("morning") + [s("morning2", 700)]
        case .training: steps = sway("training") + [s("training2", 700)]
        case .after: steps = sway("after", 1) + [s("after2", 700)]
        case .restDay: steps = sway("rest", 1) + [s("rest2", 700)]
        case .night: steps = sway("night", 1) + [s("night2", 700)]
        }
        let end = steps[steps.count - 1].picture, isPainted = painted.contains(g)
        return Figure.Scene(gesture: g, steps: steps, end: end, stand: isPainted ? end : standing(g.outfit), painted: isPainted)
    }
}
