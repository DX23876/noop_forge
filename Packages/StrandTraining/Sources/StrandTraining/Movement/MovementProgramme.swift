import Foundation

// i18n: data: English catalogue keys; `MovementText` hands them out as phrases, never shown as is.

// MARK: - Ready programmes for mobility, stretching and core
//
// Short sessions the wearer picks and does along the figure, without the Training Studio: what is in them, in which order and
// for how long. Every drill is an exercise of the shipped catalogue, so the figure, the name and the steps are already there.
//
// The amounts follow general guidance for healthy adults:
// - Stretching: hold 10 to 30 seconds (older people up to 60), about a minute per muscle in all, on two or three days a week,
//   to a light pull and never into pain (ACSM). `whole-body-stretch` reaches the full minute; the short ones say less.
// - Before training: moving drills only. No drill of a warm-up is held, since long holds straight before lifting or running
//   bring nothing there (Kay and Blazevich 2012; Behm et al. 2016).
// - Core: 25 to 40 seconds of work with a short break, two or three days a week (NOOP choice).
// Nothing here is for a complaint: general movement, no treatment.
//
// Analysis migration required: no. A catalogue; what the wearer does with it is stored as an ordinary workout.

/// A part of the body a programme moves and a movement check looks at.
public enum MovementArea: String, Codable, CaseIterable, Sendable {
    case ankles, hips, hamstrings, upperBack, shoulders, neck, trunk
}

public struct MovementProgramme: Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case mobility, stretching, core }
    /// When it fits best; nil for any time.
    public enum Moment: String, Codable, CaseIterable, Sendable {
        case beforeTraining, beforeRun, afterRun, afterLifting, afterSitting, morning, desk, beforeBed
    }
    public enum Need: String, Codable, CaseIterable, Sendable { case wall, chair }

    public let id: String
    /// The English name a session stores; a screen words it in the app's language (`MovementText` in StrandCore).
    public let title: String
    public let kind: Kind
    public let moment: Moment?
    public let areas: Set<MovementArea>
    public let drills: [StudioDrill]

    public var needs: [Need] {
        let ids = Set(drills.compactMap(\.exerciseId))
        return Need.allCases.filter { !ids.isDisjoint(with: MovementProgrammes.needing($0)) }
    }

    /// Minutes from the first drill to the last, changes of side and position included.
    public var minutes: Int { MovementProgrammes.minutes(drills) }
    public var isShort: Bool { minutes <= MovementProgrammes.shortMinutes }

    /// The programme as a session the guided player runs and the history records as stretching: never a set for a muscle and
    /// never a strain of its own.
    public func session(weekday: TrainingWeekday) -> StudioSession {
        StudioSession(id: "movement-\(id)", family: .mobility, effort: .recovery, title: title, weekday: weekday,
                      minutes: minutes, content: .mobility(drills), reasons: [.wantedByWearer])
    }
}

public enum MovementProgrammes {
    /// A programme of at most this many minutes is a short one.
    public static let shortMinutes = 10
    /// Seconds to get into position, change sides and catch a breath.
    static let settle = 8
    static let rest = 15

    private static func d(_ id: String, _ seconds: Int, sides: Bool = false, rounds: Int = 1, ready: Int = settle) -> StudioDrill {
        StudioDrill(exerciseId: "exdb:" + id, seconds: seconds, perSide: sides, rounds: rounds, ready: ready)
    }
    private static func c(_ id: String, _ seconds: Int, sides: Bool = false, rounds: Int = 1) -> StudioDrill {
        d(id, seconds, sides: sides, rounds: rounds, ready: rest)
    }

    static func needing(_ need: MovementProgramme.Need) -> Set<String> {
        switch need {
        case .wall: return ["exdb:1407"]
        case .chair: return ["exdb:1548", "exdb:2567", "exdb:1405"]
        }
    }

    /// Every programme in the order the pages list them: the short ones of a day first, then the longer ones.
    public static let all: [MovementProgramme] = mobility + stretching + core

    static let mobility: [MovementProgramme] = [
        .init(id: "warm-up", title: "Warm up", kind: .mobility, moment: .beforeTraining, areas: [.hips, .ankles, .upperBack], drills: [
            d("1373", 30), d("1685", 40), d("1688", 40), d("1604", 40), d("1471", 40), d("1687", 40),
        ]),
        .init(id: "before-lifting", title: "Before lifting", kind: .mobility, moment: .beforeTraining, areas: [.hips, .shoulders], drills: [
            d("1685", 40), d("1365", 30), d("3021", 30), d("1471", 40), d("1604", 40), d("1422", 40), d("1688", 40),
        ]),
        .init(id: "before-run", title: "Before a run", kind: .mobility, moment: .beforeRun, areas: [.ankles, .hips], drills: [
            d("1368", 20, sides: true), d("1373", 30), d("1685", 40), d("1688", 40), d("1604", 40), d("1460", 40),
        ]),
        .init(id: "after-sitting", title: "Back after sitting", kind: .mobility, moment: .afterSitting, areas: [.upperBack, .hips], drills: [
            d("1365", 30), d("0794", 20, sides: true), d("1688", 40), d("1604", 60), d("1366", 30), d("1422", 40), d("3561", 40),
        ]),
        .init(id: "morning", title: "Start the day", kind: .mobility, moment: .morning, areas: [.upperBack, .hips], drills: [
            d("1422", 50), d("1366", 40), d("1604", 60), d("0794", 20, sides: true), d("1685", 50),
        ]),
        .init(id: "desk", title: "Neck, shoulders and wrists", kind: .mobility, moment: .desk, areas: [.neck, .shoulders], drills: [
            d("1403", 25, sides: true), d("0669", 25, sides: true), d("0643", 25, sides: true), d("1405", 30),
            d("0721", 25, sides: true), d("1428", 30),
        ]),
        .init(id: "shoulders", title: "Free shoulders", kind: .mobility, moment: nil, areas: [.shoulders, .upperBack], drills: [
            d("1365", 30, rounds: 2), d("3021", 30), d("1346", 30, rounds: 2), d("0643", 30, sides: true), d("1405", 30),
        ]),
        .init(id: "hips-ankles", title: "Hips and ankles", kind: .mobility, moment: nil, areas: [.hips, .ankles], drills: [
            d("1368", 30, sides: true), d("1685", 40), d("1604", 60), d("2571", 40), d("1407", 30, sides: true),
            d("1424", 30, sides: true), d("2567", 30, sides: true), d("1494", 45),
        ]),
        .init(id: "whole-body-mobility", title: "Whole body mobility", kind: .mobility, moment: nil,
              areas: [.ankles, .hips, .upperBack, .shoulders], drills: [
            d("1373", 30), d("1685", 40), d("1688", 40), d("1687", 40), d("1604", 60), d("1471", 40), d("3021", 30),
            d("1365", 30), d("0794", 25, sides: true), d("1346", 30), d("1366", 30), d("2571", 45),
            d("1368", 25, sides: true), d("1422", 45), d("3561", 40),
        ]),
    ]

    static let stretching: [MovementProgramme] = [
        .init(id: "after-run", title: "After a run", kind: .stretching, moment: .afterRun, areas: [.hamstrings, .ankles, .hips], drills: [
            d("1407", 40, sides: true), d("0613", 40, sides: true), d("1548", 40, sides: true), d("1424", 40, sides: true), d("1494", 45),
        ]),
        .init(id: "after-lifting", title: "After lifting", kind: .stretching, moment: .afterLifting, areas: [.shoulders, .hips, .hamstrings], drills: [
            d("1405", 30), d("0669", 30, sides: true), d("0643", 30, sides: true), d("1346", 30),
            d("0613", 40, sides: true), d("1548", 40, sides: true), d("1424", 40, sides: true),
        ]),
        .init(id: "before-bed", title: "Before bed", kind: .stretching, moment: .beforeBed, areas: [.neck, .hips, .upperBack], drills: [
            d("1403", 30, sides: true), d("0794", 30, sides: true), d("2567", 40, sides: true), d("1424", 40, sides: true), d("1494", 60),
        ]),
        .init(id: "legs", title: "Loose legs", kind: .stretching, moment: nil, areas: [.hamstrings], drills: [
            d("1548", 30, sides: true, rounds: 2), d("0613", 30, sides: true), d("1407", 30, sides: true),
        ]),
        .init(id: "whole-body-stretch", title: "Whole body stretch", kind: .stretching, moment: nil,
              areas: [.hamstrings, .ankles, .hips, .shoulders, .neck], drills: [
            d("1407", 30, sides: true, rounds: 2), d("1548", 30, sides: true, rounds: 2), d("0613", 30, sides: true, rounds: 2),
            d("1424", 30, sides: true, rounds: 2), d("1494", 30, rounds: 2), d("1346", 30, rounds: 2),
            d("1405", 30, rounds: 2), d("0669", 30, sides: true, rounds: 2), d("1403", 30, sides: true),
        ]),
    ]

    static let core: [MovementProgramme] = [
        .init(id: "core-gentle", title: "Gentle core", kind: .core, moment: nil, areas: [.trunk], drills: [
            c("1422", 40, rounds: 2), c("0276", 30, rounds: 2), c("3561", 30, rounds: 2),
        ]),
        .init(id: "core-short", title: "Short core", kind: .core, moment: nil, areas: [.trunk], drills: [
            c("0276", 40), c("3561", 40), c("0705", 25, sides: true), c("0006", 40), c("0872", 30),
        ]),
        .init(id: "core-ten", title: "Steady core", kind: .core, moment: nil, areas: [.trunk], drills: [
            c("0276", 40, rounds: 2), c("3561", 40, rounds: 2), c("0705", 25, sides: true, rounds: 2),
            c("0872", 30, rounds: 2), c("0006", 40, rounds: 2),
        ]),
        .init(id: "core-strong", title: "Strong core", kind: .core, moment: nil, areas: [.trunk], drills: [
            c("0276", 40, rounds: 2), c("0464", 40, rounds: 2), c("0705", 30, sides: true, rounds: 2),
            c("3645", 30, sides: true, rounds: 2), c("3360", 30, rounds: 2), c("0872", 35, rounds: 2),
        ]),
    ]

    // MARK: Reading

    public static func programme(_ id: String) -> MovementProgramme? { all.first { $0.id == id } }

    /// The programme a session came from, by its stored name; nil for every other session.
    public static func named(_ session: StudioSession) -> MovementProgramme? {
        guard session.family == .mobility else { return nil }
        return all.first { $0.title == session.title }
    }

    /// The stored name of a block after another session (`StudioMovementExtra`).
    public static func extraTitle(_ kind: MovementProgramme.Kind) -> String {
        switch kind {
        case .mobility: return "Mobility after training"
        case .stretching: return "Stretching after training"
        case .core: return "Core after training"
        }
    }

    /// The kind of such a block, nil for every other session.
    public static func extraKind(_ session: StudioSession) -> MovementProgramme.Kind? {
        guard session.family == .mobility else { return nil }
        return MovementProgramme.Kind.allCases.first { extraTitle($0) == session.title }
    }

    static func minutes(_ drills: [StudioDrill]) -> Int {
        max(1, Int((StudioDuration.drillSeconds(drills) / 60).rounded()))
    }

    /// How long a programme may take, as the filter of the page offers it.
    public enum Length: String, Codable, CaseIterable, Sendable {
        case any, upTo5, upTo10, longer
        public func holds(_ minutes: Int) -> Bool {
            switch self {
            case .any: return true
            case .upTo5: return minutes <= 5
            case .upTo10: return minutes <= 10
            case .longer: return minutes > 10
            }
        }
    }

    public static func list(kind: MovementProgramme.Kind?, length: Length = .any) -> [MovementProgramme] {
        all.filter { (kind == nil || $0.kind == kind) && length.holds($0.minutes) }
    }

    /// The short programme for the areas in their order of need, the first area deciding. Nil without an area.
    public static func short(for areas: [MovementArea]) -> MovementProgramme? {
        for area in areas {
            let fits = all.filter { $0.isShort && $0.areas.contains(area) }
            // One made for no moment of the day before one that is, and the more of the other areas it covers the better.
            let best = fits.max { a, b in
                let x = (a.moment == nil ? 1 : 0, a.areas.intersection(areas).count)
                let y = (b.moment == nil ? 1 : 0, b.areas.intersection(areas).count)
                return x < y
            }
            if let best { return best }
        }
        return nil
    }

    /// The weekdays offered first for a programme the wearer wants to keep doing: three, with a day between.
    public static let usualDays: [TrainingWeekday] = [.monday, .wednesday, .friday]

    // MARK: A block after another session

    /// The drills of `kind` that fit `minutes` after a session of `family`, the ones made for it first; empty when none fits.
    /// `spared` are exercises that load an area the wearer spares.
    static func block(_ kind: MovementProgramme.Kind, minutes: Int, after family: PlannedDay.Family,
                      spared: (String) -> Bool = { _ in false }) -> [StudioDrill] {
        let sources: [String]
        switch kind {
        case .stretching: sources = [family == .strength ? "after-lifting" : "after-run", "whole-body-stretch"]
        case .mobility: sources = ["hips-ankles", "whole-body-mobility"]
        case .core: sources = ["core-short", "core-strong"]
        }
        var out: [StudioDrill] = [], used = Set<String>(), left = Double(minutes * 60)
        for drill in sources.compactMap(programme).flatMap(\.drills) {
            guard let id = drill.exerciseId, !used.contains(id), !spared(id) else { continue }
            var one = drill
            one.rounds = 1
            let cost = StudioDuration.drillSeconds([one])
            guard cost <= left else { continue }
            out.append(one)
            used.insert(id)
            left -= cost
        }
        // Time left over goes to a second round, in the same order.
        for i in out.indices {
            var once = out[i]
            once.rounds = 1
            let cost = StudioDuration.drillSeconds([once])
            guard cost <= left else { continue }
            out[i].rounds = 2
            left -= cost
        }
        return out
    }
}
