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
            let notes: [String] = Self.pieces(routine.notes)
            let rows = Array(routine.exercises.enumerated())
            if notes.count > 1 {
                all.append(AnyView(title(of: routine, notes: notes[0])))
                for piece in notes.dropFirst() { all.append(AnyView(line(piece, size: 10))) }
                if let first = rows.first { all += row(first.element, number: 1) }
            } else {
                let opening: [AnyView] = rows.first.map { row($0.element, number: 1) } ?? []
                all.append(AnyView(VStack(alignment: .leading, spacing: 0) {
                    title(of: routine, notes: notes.first)
                    if let first = opening.first { first }
                }))
                all += opening.dropFirst()
            }
            for (index, exercise) in rows.dropFirst() { all += row(exercise, number: index + 1) }
        }
        all.append(AnyView(line(sheet.footer, size: 9).padding(.top, 24)))
        return all
    }

    /// A note in pieces that each fit on a page, for only between two parts can the paper turn: at most twelve lines or
    /// about nine hundred letters, cut at a line's end or a space.
    nonisolated static func pieces(_ note: String?) -> [String] {
        guard let note, !note.isEmpty else { return [] }
        let longest = 900, mostLines = 12
        var lines: [String] = []
        for paragraph in note.split(separator: "\n", omittingEmptySubsequences: false) {
            var rest = paragraph
            while rest.count > longest {
                let limit = rest.index(rest.startIndex, offsetBy: longest)
                let cut = rest[..<limit].lastIndex(of: " ") ?? limit
                lines.append(String(rest[..<cut]))
                rest = rest[cut...].drop { $0 == " " }
            }
            lines.append(String(rest))
        }
        var out: [String] = [], open: [String] = [], letters = 0
        for text in lines {
            if !open.isEmpty, open.count == mostLines || letters + text.count > longest {
                out.append(open.joined(separator: "\n"))
                open = []; letters = 0
            }
            open.append(text)
            letters += text.count
        }
        return out + [open.joined(separator: "\n")]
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

    private func title(of routine: TrainingPlanSheet.Routine, notes: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            line(routine.title, size: 16, weight: .bold, ink: Self.ink)
            line(routine.count, size: 10)
            if let notes { line(notes, size: 10) }
        }
        .padding(.top, 24)
    }

    /// The exercise, and what a very long note runs on with as parts of its own.
    private func row(_ exercise: TrainingPlanSheet.Exercise, number: Int) -> [AnyView] {
        let note: [String] = Self.pieces(exercise.note)
        let more: [AnyView] = note.dropFirst().map { AnyView(line($0, size: 10).padding(.leading, 28)) }
        return [AnyView(row(exercise, number: number, note: note.first))] + more
    }

    private func row(_ exercise: TrainingPlanSheet.Exercise, number: Int, note: String?) -> some View {
        HStack(alignment: .top, spacing: 8) {
            line(number.formatted(), size: 12, weight: .semibold).frame(width: 20, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                line(exercise.name, size: 12, weight: .semibold, ink: Self.ink)
                line(exercise.sets, size: 10)
                if let progression = exercise.progression { line(progression, size: 10) }
                if let note { line(note, size: 10) }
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
