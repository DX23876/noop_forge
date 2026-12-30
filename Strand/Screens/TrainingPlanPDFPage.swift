import SwiftUI
import StrandDesign
import StrandTraining

/// The current routines and the weekly schedule on white A4 pages: black on white whatever design the app wears, since
/// it is meant for a printer. Android draws the same words (`TrainingPlanPdf.kt`).
/// Completed workouts, dates overridden for one week and tracker identifiers are intentionally absent.
@MainActor
struct TrainingPlanPDFPage {
    let sheet: TrainingPlanSheet

    init(plan: TrainingPlan, exercises: [TrainingExercise], generatedOn: String) {
        sheet = TrainingPlanSheet(plan: plan, exercises: exercises, generatedOn: generatedOn)
    }

    /// The page's parts from top to bottom. A part is never cut by a page break, so a routine's title travels with its
    /// first exercise.
    var parts: [AnyView] {
        var all = [AnyView(header), AnyView(week)]
        if let empty = sheet.empty { all.append(AnyView(line(empty, size: 12).padding(.top, 24))) }
        for routine in sheet.routines {
            let rows = Array(routine.exercises.enumerated())
            all.append(AnyView(VStack(alignment: .leading, spacing: 0) {
                title(of: routine)
                if let first = rows.first { row(first.element, number: 1) }
            }))
            for (index, exercise) in rows.dropFirst() { all.append(AnyView(row(exercise, number: index + 1))) }
        }
        all.append(AnyView(line(sheet.footer, size: 9).padding(.top, 24)))
        return all
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            line(sheet.title, size: 22, weight: .bold, ink: Self.ink)
            line(sheet.generated, size: 10)
        }
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 8) {
            line(sheet.weekTitle, size: 10, weight: .semibold)
            ForEach(Array(sheet.days.enumerated()), id: \.offset) { _, day in
                HStack(alignment: .top, spacing: 12) {
                    line(day.name, size: 12, weight: .semibold, ink: Self.ink).frame(width: 108, alignment: .leading)
                    line(day.routines, size: 12)
                }
            }
        }
        .padding(.top, 20)
    }

    private func title(of routine: TrainingPlanSheet.Routine) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            line(routine.title, size: 16, weight: .bold, ink: Self.ink)
            line(routine.count, size: 10)
            if let notes = routine.notes { line(notes, size: 10) }
        }
        .padding(.top, 24)
    }

    private func row(_ exercise: TrainingPlanSheet.Exercise, number: Int) -> some View {
        HStack(alignment: .top, spacing: 8) {
            line(number.formatted(), size: 12, weight: .semibold).frame(width: 20, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                line(exercise.name, size: 12, weight: .semibold, ink: Self.ink)
                line(exercise.sets, size: 10)
                if let progression = exercise.progression { line(progression, size: 10) }
                if let note = exercise.note { line(note, size: 10) }
            }
            Spacer(minLength: 8)
            line(exercise.rest, size: 10)
        }
        .padding(.top, 12)
    }

    // Ink on paper, not a colour of the app's design.
    private static let ink = Color(.sRGB, white: 0, opacity: 1)
    private static let faint = Color(.sRGB, white: 0.32, opacity: 1)

    /// Paper has fixed sizes: the reader's text size is for the screen.
    private func line(_ text: String, size: CGFloat, weight: Font.Weight = .regular, ink: Color = Self.faint) -> some View {
        Text(verbatim: text)
            .font(.system(size: size, weight: weight)) // theme-ok: ink on printed paper
            .foregroundStyle(ink)
            .fixedSize(horizontal: false, vertical: true)
    }
}
