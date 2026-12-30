// i18n: data (catalogue phrases)
import Foundation
import StrandTraining

/// The words of the ready programmes and the movement check, for both phones. What an exercise is called and how it goes comes
/// from the exercise library.
///
/// Analysis migration required: no. Words only.
public enum MovementText {
    public static func kind(_ k: MovementProgramme.Kind) -> CatalogPhrase {
        switch k {
        case .mobility: return CatalogPhrase("movement.kind.mobility", "Mobility")
        case .stretching: return CatalogPhrase("movement.kind.stretching", "Stretching")
        case .core: return CatalogPhrase("movement.kind.core", "Core")
        }
    }
    public static let strength = CatalogPhrase("movement.kind.strength", "Strength")
    public static let allKinds = CatalogPhrase("movement.kind.all", "All")

    public static func length(_ l: MovementProgrammes.Length) -> CatalogPhrase {
        switch l {
        case .any: return CatalogPhrase("movement.length.any", "Any length")
        case .upTo5: return CatalogPhrase("movement.length.5", "Up to 5 min")
        case .upTo10: return CatalogPhrase("movement.length.10", "Up to 10 min")
        case .longer: return CatalogPhrase("movement.length.longer", "Longer")
        }
    }

    public static func title(_ p: MovementProgramme) -> CatalogPhrase { CatalogPhrase("movement.title." + p.id, p.title) }

    /// The name of a block after another session (`StudioMovementExtra`).
    public static func extra(_ k: MovementProgramme.Kind) -> CatalogPhrase {
        CatalogPhrase("movement.extra." + k.rawValue, MovementProgrammes.extraTitle(k))
    }

    /// The name of a programme or of a block after training; nil for every other session.
    public static func title(of session: StudioSession) -> CatalogPhrase? {
        if let p = MovementProgrammes.named(session) { return title(p) }
        return MovementProgrammes.extraKind(session).map(extra)
    }

    /// One line on what it is for.
    public static func summary(_ p: MovementProgramme) -> CatalogPhrase {
        let text: String
        switch p.id {
        case "warm-up": text = "Moving exercises that wake up your whole body before training."
        case "before-lifting": text = "Gets your hips, back and shoulders moving before the weights."
        case "before-run": text = "Loosens your ankles and hips before the first step."
        case "after-sitting": text = "Gets your back and hips moving after hours on a chair."
        case "morning": text = "A calm start on the floor, then on your feet."
        case "desk": text = "Small movements you can do next to your desk."
        case "shoulders": text = "Moves your shoulders and your upper back."
        case "hips-ankles": text = "Takes your hips and ankles through their whole range."
        case "whole-body-mobility": text = "Every big joint once, from your ankles to your shoulders."
        case "after-run": text = "Held stretches for your calves, thighs and hips."
        case "after-lifting": text = "Held stretches for your chest, shoulders and legs."
        case "before-bed": text = "Slow stretches to end the day."
        case "legs": text = "Held stretches for the front and back of your legs."
        case "whole-body-stretch": text = "About a minute for every big muscle."
        case "core-gentle": text = "An easy start, all of it lying on your back."
        case "core-short": text = "Five exercises for the front, the sides and the back."
        case "core-ten": text = "The short round twice, with breaks."
        default: text = "Harder exercises for when the steady core feels easy."
        }
        return CatalogPhrase("movement.summary." + p.id, text)
    }

    public static func minutes(_ n: Int) -> CatalogPhrase { CatalogPhrase("movement.minutes", "%lld min", [.int(n)]) }

    public static func needs(_ p: MovementProgramme) -> CatalogPhrase? {
        switch (p.needs.contains(.wall), p.needs.contains(.chair)) {
        case (true, true): return CatalogPhrase("movement.needs.both", "You need a wall and a steady chair.")
        case (true, false): return CatalogPhrase("movement.needs.wall", "You need a wall.")
        case (false, true): return CatalogPhrase("movement.needs.chair", "You need a steady chair.")
        case (false, false): return nil
        }
    }

    public static func dose(_ d: StudioDrill) -> CatalogPhrase {
        switch (d.rounds > 1, d.perSide) {
        case (false, false): return CatalogPhrase("movement.dose", "%lld s", [.int(d.seconds)])
        case (false, true): return CatalogPhrase("movement.dose.side", "%lld s on each side", [.int(d.seconds)])
        case (true, false): return CatalogPhrase("movement.dose.rounds", "%lld times %lld s", [.int(d.rounds), .int(d.seconds)])
        case (true, true): return CatalogPhrase("movement.dose.roundsSide", "%lld times %lld s on each side", [.int(d.rounds), .int(d.seconds)])
        }
    }

    /// How hard, one line above the start.
    public static func care(_ p: MovementProgramme) -> CatalogPhrase {
        switch p.kind {
        case .mobility: return CatalogPhrase("movement.care.mobility", "Move calmly. Stop when something hurts.")
        case .stretching: return CatalogPhrase("movement.care.stretching", "Stretch until it pulls lightly, never into pain.")
        case .core: return CatalogPhrase("movement.care.core", "Keep breathing. Stop when something hurts.")
        }
    }

    public static let days = CatalogPhrase("movement.days", "On which days?")
    public static let daysNote = CatalogPhrase("movement.daysNote", "On these days it waits on the Training tab, next to any plan you follow.")
    public static let start = CatalogPhrase("movement.start", "Start")
    public static let exercises = CatalogPhrase("movement.exercises", "Exercises")
    public static let rowLine = CatalogPhrase("movement.row", "Mobility, stretching, core and strength plans")
    public static let nothingFits = CatalogPhrase("movement.nothing", "Nothing of this kind is that short.")
    public static func today(minutes n: Int) -> CatalogPhrase { CatalogPhrase("movement.today", "For today, %lld min", [.int(n)]) }

    // MARK: After training, in the Studio

    public static let offerTitle = CatalogPhrase("movement.offer.title", "A few minutes after training?")
    public static let offerLine = CatalogPhrase("movement.offer.line", "On up to three days a week, right after a session. The session gets that much shorter, so your time stays the same.")
    public static let offerNo = CatalogPhrase("movement.offer.no", "No, thanks")

    // MARK: The movement check

    public static let checkIntro = CatalogPhrase("movement.check.intro", "Four simple tests, about five minutes. You only compare yourself with your own earlier values.")
    public static let checkCare = CatalogPhrase("movement.check.care", "Stop when something hurts. This is not a medical test.")
    public static let checkStart = CatalogPhrase("movement.check.start", "Start the check")
    public static let checkAgain = CatalogPhrase("movement.check.again", "Do it again")
    public static let checkDue = CatalogPhrase("movement.check.due", "Your last check was four weeks ago or more. Time for a new one.")
    public static let checkFits = CatalogPhrase("movement.check.fits", "This fits your last check")
    public static let hurts = CatalogPhrase("movement.check.hurts", "It hurts")
    public static let hurtLine = CatalogPhrase("movement.check.hurt", "It hurt, so it is left out. If that stays, have it looked at.")
    public static let left = CatalogPhrase("movement.check.left", "Left")
    public static let right = CatalogPhrase("movement.check.right", "Right")
    public static let uneven = CatalogPhrase("movement.check.uneven", "Left and right are not the same.")
    public static let first = CatalogPhrase("movement.check.first", "Your first value")
    /// `day` is written out in the app's language.
    public static func last(_ day: String) -> CatalogPhrase { CatalogPhrase("movement.check.last", "Last check: %@", [.text(day)]) }

    public static func title(_ t: MovementTest) -> CatalogPhrase {
        switch t {
        case .kneeToWall: return CatalogPhrase("movement.test.knee", "Knee to the wall")
        case .legRaise: return CatalogPhrase("movement.test.leg", "Straight leg up")
        case .armsOverhead: return CatalogPhrase("movement.test.arms", "Arms overhead")
        case .deepSquat: return CatalogPhrase("movement.test.squat", "Deep squat")
        }
    }

    public static func steps(_ t: MovementTest) -> [CatalogPhrase] {
        let lines: [String]
        switch t {
        case .kneeToWall:
            lines = ["Stand facing a wall, one foot in front, and bend the front knee to the wall.",
                     "Slide the foot back bit by bit. The knee still touches the wall and the heel stays down."]
        case .legRaise:
            lines = ["Lie on your back with both legs straight.",
                     "Lift one leg as far as it goes with a straight knee. The other leg stays on the floor."]
        case .armsOverhead:
            lines = ["Stand with your back and your head against a wall.",
                     "Raise both straight arms, thumbs towards the wall. Your lower back does not arch."]
        case .deepSquat:
            lines = ["Stand with your feet shoulder-width apart and hold your arms out in front.",
                     "Go down slowly, as far as it is comfortable."]
        }
        return lines.enumerated().map { CatalogPhrase("movement.test.\(t.rawValue).\($0.offset)", $0.element) }
    }

    public static func question(_ t: MovementTest) -> CatalogPhrase {
        switch t {
        case .kneeToWall: return CatalogPhrase("movement.ask.knee", "How far is your big toe from the wall?")
        case .legRaise: return CatalogPhrase("movement.ask.leg", "How high does your heel get?")
        case .armsOverhead: return CatalogPhrase("movement.ask.arms", "How far are your thumbs from the wall?")
        case .deepSquat: return CatalogPhrase("movement.ask.squat", "How far down do you get?")
        }
    }

    /// The three answers of a test without a ruler, from 1 to 3; nil for a test that is measured.
    public static func level(_ n: Int, _ t: MovementTest) -> CatalogPhrase? {
        let texts: [String]
        switch t {
        case .kneeToWall, .armsOverhead: return nil
        case .legRaise: texts = ["Not halfway up", "More than halfway up", "Almost straight up"]
        case .deepSquat: texts = ["Not as low as a chair", "My thighs are level", "All the way down, heels on the floor"]
        }
        guard (1...3).contains(n) else { return nil }
        return CatalogPhrase("movement.level.\(t.rawValue).\(n)", texts[n - 1])
    }

    public static func change(_ c: MovementCheckup.Change) -> CatalogPhrase {
        switch c {
        case .further: return CatalogPhrase("movement.change.further", "Further than last time")
        case .same: return CatalogPhrase("movement.change.same", "About the same as last time")
        case .less: return CatalogPhrase("movement.change.less", "Less far than last time")
        }
    }

    // MARK: The guided run

    public static func ready(_ key: String?) -> CatalogPhrase? {
        switch key {
        case GuidedScript.readyKey: return CatalogPhrase("movement.run.ready", "Get ready")
        case GuidedScript.changeSidesKey: return CatalogPhrase("movement.run.sides", "Change sides")
        case GuidedScript.againKey: return CatalogPhrase("movement.run.again", "Once more")
        default: return nil
        }
    }
    public static func side(_ n: Int) -> CatalogPhrase {
        n == 0 ? CatalogPhrase("movement.run.first", "First side") : CatalogPhrase("movement.run.second", "Other side")
    }
    public static func number(_ n: Int, of count: Int) -> CatalogPhrase {
        CatalogPhrase("movement.run.number", "Exercise %lld of %lld", [.int(n), .int(count)])
    }
    public static let go = CatalogPhrase("movement.run.go", "Go")
}
