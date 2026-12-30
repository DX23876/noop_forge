import Foundation
import StrandCore
import StrandTraining

/// The quick counter as both phones and their widgets show it, in finished words.
///
/// Analysis migration required: no.
struct RepCounterPage: Codable, Equatable {
    struct Row: Codable, Equatable, Identifiable {
        /// `RepMove`.
        var id: String
        var name: String
        var symbol: String
        var total: Int
        var target: Int?
        var amount: Int
        /// "40 of 100", or the bare number without a target.
        var line: String
        /// "27 of them from workouts", "4 days in a row"; what applies, in that order.
        var notes: [String]
        var share: Double?
        var met: Bool
        var week: [Int]
        /// For VoiceOver and TalkBack: what a tap does.
        var spoken: String
        var used: Bool
    }

    struct Undo: Codable, Equatable {
        var id: String
        var text: String
    }

    var day: String
    /// The day turns here, unix seconds.
    var validUntil: Int
    var rows: [Row]
    var undo: Undo?

    static func make(_ b: RepCounterBook.Board) -> RepCounterPage {
        let rows = b.rows.map { r -> Row in
            let name = RepCounterText.name(r.move).words
            var notes: [String] = []
            if r.met { notes.append(RepCounterText.met.words) }
            if r.fromWorkouts > 0 { notes.append(RepCounterText.fromWorkouts(r.fromWorkouts).words) }
            if let streak = RepCounterText.streak(r.streak) { notes.append(streak.words) }
            return Row(id: r.id, name: name, symbol: RepCounterText.symbol(r.move), total: r.total, target: r.target, amount: r.amount,
                       line: r.target.map { RepCounterText.ofTarget(r.total, $0).words } ?? "\(r.total)", notes: notes, share: r.share, met: r.met,
                       week: r.week, spoken: RepCounterText.tap(r.amount, name).words, used: r.target != nil || r.week.contains { $0 > 0 })
        }
        var undo: Undo?
        if let id = b.lastTapId, let move = b.lastTapMove, let reps = b.lastTapReps {
            undo = Undo(id: id, text: "\(RepCounterText.undo.words): \(reps) × \(RepCounterText.name(move).words)")
        }
        return RepCounterPage(day: b.day, validUntil: b.validUntil, rows: rows, undo: undo)
    }

    /// Steps offered for "One tap adds" and for the target.
    static let amounts = [1, 3, 5, 8, 10, 12, 15, 20, 25, 30, 40, 50, 75, 100]
    static let targets = [0, 10, 20, 30, 50, 75, 100, 150, 200, 300, 500]
}
