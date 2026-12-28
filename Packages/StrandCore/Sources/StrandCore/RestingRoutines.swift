import Foundation
import StrandTraining
import WhoopStore

/// The routines of the plans the wearer holds and is not following. `TrainingPlan` leaves them out on purpose, so they
/// reach neither the week nor the quick start; the training page lists them here, or a saved routine could not be opened.
/// Analysis migration required: no.
public struct RestingRoutine: Encodable, Identifiable, Sendable {
    public let routine: TrainingRoutine
    /// The plan's name, empty for the unnamed one.
    public let planTitle: String
    public let weekdays: [Int]
    public var id: UUID { routine.id }

    /// By plan, each in the order of its week. The holders of Studio sessions are no plan anyone made and stay out.
    public static func list(routines: [TrainingRoutine], programs: [TrainingProgram]) -> [RestingRoutine] {
        let followed = Set(TrainingProgramActivation.activePlans(in: programs).map(\.id))
        return programs.filter { !followed.contains($0.id) && !StudioPlanSync.isCarrier($0) }
            .sorted { ($0.title.lowercased(), $0.createdAt) < ($1.title.lowercased(), $1.createdAt) }
            .flatMap { program in
                TrainingProgramEditing.inWeekOrder(routines.filter { $0.programId == program.id }, schedule: program.schedule)
                    .map { RestingRoutine(routine: $0, planTitle: program.title,
                                          weekdays: RoutineEditing.weekdays(of: $0.id, in: program.schedule).map(\.rawValue).sorted()) }
            }
    }

    public static func read(store: WhoopStore) async -> [RestingRoutine] {
        list(routines: (try? await store.trainingRoutines()) ?? [], programs: (try? await store.trainingPrograms()) ?? [])
    }
}
