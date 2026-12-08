import Foundation

/// What the body card tells the plan builder (strength planner, 2026-12-07): spots that hurt, which the plan spares,
/// and regions the wearer wants stronger or bigger, which the plan gives more work. Also the exercises the wearer
/// chose on the board, which every later rebuild keeps.
///
/// **What sparing means.** NOOP does not diagnose and does not treat. A sore spot changes only how a movement is
/// loaded: an accessory that loads the spot directly is left out, and a main movement near it is kept but filled
/// with a guided or lighter implement (machine, cable, dumbbell, body weight) instead of a barbell. These pairs are
/// NOOP's own conservative choice after the usual advice to modify load and range around pain rather than stop
/// moving; they are written out here so they can be read and argued with. A warning sign still goes through the
/// safety layer, never through this.
///
/// Analysis migration required: no. It shapes a plan the wearer has not saved yet; nothing derived is stored.
extension BodyCare.Part {

    /// Accessory patterns that load the part directly and are left out while it is spared. A main movement is never
    /// dropped for it, only made gentler (`gentle`).
    public var avoided: Set<TrainingMovementPattern> {
        switch self {
        case .shoulder: return [.verticalPush, .shoulderIsolation]
        case .elbow: return [.elbowExtension, .elbowFlexion]
        case .wrist: return [.carry]
        case .back: return [.trunkExtension, .carry]
        case .hip: return [.lunge]
        case .knee: return [.lunge, .kneeExtension]
        case .ankle: return [.calfRaise, .lunge]
        case .neck: return [.carry, .shoulderIsolation]
        }
    }

    /// Patterns that are kept but filled with a guided or lighter implement while the part is spared.
    public var gentle: Set<TrainingMovementPattern> {
        switch self {
        case .shoulder: return [.horizontalPush, .verticalPush, .verticalPull]
        case .elbow: return [.horizontalPush, .verticalPush, .horizontalPull, .verticalPull]
        case .wrist: return [.horizontalPush, .verticalPush, .elbowFlexion, .elbowExtension]
        case .back: return [.hinge, .squat, .horizontalPull]
        case .hip: return [.squat, .hinge, .lunge]
        case .knee: return [.squat, .lunge, .hinge]
        case .ankle: return [.squat, .lunge]
        case .neck: return [.verticalPush, .verticalPull, .hinge]
        }
    }
}

/// An exercise the wearer picked on the board for the `occurrence`-th time a pattern comes up in the week (the first
/// horizontal push, the second one, ...). Keyed by pattern and count rather than by session, so it survives a change
/// of days that renames the sessions.
public struct PlanPin: Codable, Equatable, Hashable, Sendable {
    public let pattern: TrainingMovementPattern
    public let occurrence: Int
    public let exerciseId: String

    public init(pattern: TrainingMovementPattern, occurrence: Int, exerciseId: String) {
        self.pattern = pattern
        self.occurrence = max(0, occurrence)
        self.exerciseId = exerciseId
    }

    /// The pins with this one in place of any earlier pin for the same pattern and count.
    public static func setting(_ pin: PlanPin, in pins: [PlanPin]) -> [PlanPin] {
        pins.filter { !($0.pattern == pin.pattern && $0.occurrence == pin.occurrence) } + [pin]
    }
}

/// Why an exercise is on the board, for the small chip under it.
public enum PlanReason: Codable, Equatable, Hashable, Sendable {
    /// Extra work for a region the wearer asked for.
    case focus(TrainingBodyRegion)
    /// A gentler implement because this part is spared (`BodyCare`).
    case spares(BodyCare.Part)
    /// The wearer chose it.
    case chosen
}

/// A built plan with the reason each exercise is there, keyed by the routine entry's id.
public struct PlanDraft: Equatable, Sendable {
    public let program: TrainingProgram
    public let routines: [TrainingRoutine]
    public let reasons: [UUID: PlanReason]
    /// The pattern and count each entry fills, so a swap on the board can be written back as a `PlanPin`.
    public let slots: [UUID: PlanPinSlot]
    /// What the board says above the plan because of the safety layer (`PlanLimits`).
    public var notes: [PlanNote] = []
}

/// The pattern and the count of a board entry.
public struct PlanPinSlot: Codable, Equatable, Hashable, Sendable {
    public let pattern: TrainingMovementPattern
    public let occurrence: Int
}

extension PlanBuilder {

    /// The accessory a focused region gets in a session that already trains its half of the body. One per region
    /// and session: weekly work then grows with the days, which is how `VolumeTargets` scales too.
    static func focusPattern(_ region: TrainingBodyRegion) -> TrainingMovementPattern? {
        switch region {
        case .chest: return .horizontalPush
        case .back: return .verticalPull
        case .shoulders: return .shoulderIsolation
        case .arms: return .elbowFlexion
        case .core: return .trunkStability
        case .legs: return .kneeFlexion
        case .other: return nil
        }
    }

    static func trainsHalf(of region: TrainingBodyRegion, in slots: [Slot]) -> Bool {
        switch region {
        case .chest, .back, .shoulders, .arms: return slots.contains { isUpper($0.pattern) }
        case .legs: return slots.contains { isLower($0.pattern) }
        case .core: return true
        case .other: return false
        }
    }

    /// Implements that make a movement gentler, best first: guided, then free but light, then body weight.
    static func gentleRank(_ exercise: TrainingExercise) -> Int? {
        let ids = exercise.equipmentIds.map(TrainingEquipmentCatalog.canonical)
        if ids.contains("barbell") { return nil }
        if ids.contains("machine") || ids.contains("cable") { return 0 }
        if ids.contains("dumbbell") || ids.contains("band") || ids.contains("kettlebell") { return 1 }
        return 2
    }
}
