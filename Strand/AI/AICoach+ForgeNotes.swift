import Foundation
import StrandAnalytics
import WhoopStore
import StrandCore

/// The redesign's proactive notes (coach phase b, see `ForgeCoachNotes`): one note after a finished
/// workout and one evening recap, written through the same seeded turn as the nudges and the weekly
/// review, so consent, model, transcript and the Stop button all behave the same.
///
/// Analysis migration required: no. Coach messages only.
extension AICoachEngine {

    @MainActor private static var forgeNotesRunning = false

    /// Coach-initiated messages written today (the budget's input). The weekly review does not count.
    func forgeInitiatedToday(now: Date = Date()) -> Int {
        let today = LogicalDay.key(now)
        return conversations.reduce(0) { total, conversation in
            total + conversation.messages.filter {
                $0.role == .assistant && $0.origin.isCoachInitiated && $0.origin != .weeklyReview
                    && LogicalDay.key($0.date) == today
            }.count
        }
    }

    /// Write whichever redesign note is due right now, at most one per call: the daily letter where the host writes
    /// one, the morning note, then a note after a workout, then the evening recap. Both hosts run this one order:
    /// Apple when Today loads (`runForgeNotesIfDue`), Android through `coach.notes.run`. `firstUseRead` says whether
    /// the first-use note was acknowledged; `announce` gets the session's start for a note after a workout.
    @discardableResult
    func writeDueNote(workouts: [WorkoutRow], now: Date = Date(), includeMorning: Bool = true, firstUseRead: Bool,
                      eveningStart: Date?,
                      letter: () async -> Bool = { false }, announce: (Int?) -> Void) async -> Bool {
        // Never before the person has read the coach's first-use note (what it is, what it sends): the
        // notes are the coach speaking unasked, so they wait for the same acknowledgement the chat does.
        guard CoachFeaturePrefs.isEnabled, proactiveLevel != .off, isConfigured, dataConsent, !sending,
              firstUseRead, !Self.forgeNotesRunning else { return false }
        // Today hands over the rows it shows, Strava's among them; the notes speak only about what the coach may see.
        let spoken = await CoachWorkouts.read(workouts, store: await repo.storeHandle()).rows
        // One note run at a time: Today reloads when a note lands and would otherwise start a second run
        // while the first is still finishing.
        Self.forgeNotesRunning = true
        defer { Self.forgeNotesRunning = false }
        let defaults = UserDefaults.standard
        let used = forgeInitiatedToday(now: now)
        // Notes are short; they use the cheap card model rather than the chat model.
        noteTurn = true
        defer { noteTurn = false }

        // The daily letters (2026-12-12) take the place of the morning note and the evening recap while they are on.
        if await letter() { return true }

        // The morning note first: the day's first word, once the night has settled. `startBriefIfNeeded`
        // owns the once-a-day stamp and stays silent while the wake time still needs review. It is not
        // announced: whoever wakes opens the app, and a notification each morning would teach to ignore them.
        if includeMorning, !CoachDailyLetters.isEnabled(.morning), ForgeCoachNotes.mayPost(.morning, now: now, enabled: ForgeCoachNotes.isEnabled(.morning),
                                   initiatedToday: used),
           !lessOftenHolds(.morning, origin: .brief, now: now),
           CoachBriefStamp.lastBriefDay() != LogicalDay.key(now) {
            // The morning note is the day's main text and runs once: it gets the chat model, not the cheap
            // note model the shorter notes below use.
            noteTurn = false
            return await startBriefIfNeeded()
        }

        if ForgeCoachNotes.mayPost(.afterWorkout, now: now, enabled: ForgeCoachNotes.isEnabled(.afterWorkout),
                                   initiatedToday: used),
           !lessOftenHolds(.afterWorkout, origin: .afterWorkout, now: now),
           let workout = ForgeCoachNotes.workoutDue(
               spoken.filter { row in
                   ForgeCoachNotes.isWorthANote(sport: row.sport, minutes: Self.noteMinutes(row),
                                                isDetected: WorkoutSource.classify(row.source) == .detected)
               },
               now: now, lastNotedId: defaults.string(forKey: ForgeCoachNotes.lastWorkoutNoteKey),
               end: { Date(timeIntervalSince1970: TimeInterval($0.endTs)) },
               id: { "\($0.startTs)|\($0.sport)" }) {
            let workoutId = "\(workout.startTs)|\(workout.sport)"
            let ended = Date(timeIntervalSince1970: TimeInterval(workout.endTs)).formatted(date: .omitted, time: .shortened)
            let spoke = await runSeededTurnCancellable(
                instruction: ForgeCoachNotes.workoutInstruction(
                    sport: WorkoutSource.localizedDisplaySport(workout.sport),
                    minutes: Self.noteMinutes(workout), ended: ended),
                prefix: String(localized: "After your workout"),
                stampKey: ForgeCoachNotes.lastWorkoutNoteKey,
                stampValue: workoutId, workoutId: workoutId, origin: .afterWorkout)
            if spoke { announce(workout.startTs) }
            return spoke
        }

        if !CoachDailyLetters.isEnabled(.evening), !lessOftenHolds(.evening, origin: .evening, now: now),
           ForgeCoachNotes.mayPost(.evening, now: now, enabled: ForgeCoachNotes.isEnabled(.evening),
                                   initiatedToday: used,
                                   eveningStart: eveningStart),
           defaults.string(forKey: ForgeCoachNotes.lastEveningDayKey) != LogicalDay.key(now) {
            let spoke = await runSeededTurnCancellable(
                instruction: ForgeCoachNotes.eveningInstruction(),
                prefix: String(localized: "Evening recap"),
                stampKey: ForgeCoachNotes.lastEveningDayKey, origin: .evening)
            if spoke { announce(nil) }
            return spoke
        }
        return false
    }

    /// Whether the note after a workout tells the wearer about `row`: it did already, or its rules let it come. The
    /// workout summary says nothing then (`ReportSummary`), so one session is not announced twice. A coach that may
    /// not notify writes its note unheard, and the summary goes out.
    func noteSpeaks(afterWorkout row: WorkoutRow, firstUseRead: Bool, mayNotify: Bool, now: Date = Date()) -> Bool {
        guard CoachFeaturePrefs.isEnabled, proactiveLevel != .off, isConfigured, dataConsent, firstUseRead, mayNotify,
              ForgeCoachNotes.isEnabled(.afterWorkout) else { return false }
        if UserDefaults.standard.string(forKey: ForgeCoachNotes.lastWorkoutNoteKey) == "\(row.startTs)|\(row.sport)" { return true }
        return ForgeCoachNotes.isWorthANote(sport: row.sport, minutes: Self.noteMinutes(row),
                                            isDetected: WorkoutSource.classify(row.source) == .detected)
            && forgeInitiatedToday(now: now) < ForgeCoachNotes.dailyBudget
            && !lessOftenHolds(.afterWorkout, origin: .afterWorkout, now: now)
    }

    /// The newest thing the coach said, the note a run just wrote.
    var latestNote: ChatMessage? { conversations.flatMap(\.messages).last(where: { $0.role == .assistant }) }

    /// The notification of a written note: its headline, under its label. After a workout the id ends with the session
    /// start: the ledger reads the moment's key after the last dot (`ConversationLedger.momentKey(of:)`), as for the
    /// rating's own id (`NotificationVoice.ratingEntryID`).
    static func noteAnnouncement(_ message: ChatMessage, afterWorkoutStart: Int?) -> (id: String, title: String, body: String) {
        let parts = ForgeTimeline.splitNote(message.text)
        let id = "coach-note.\(message.id.uuidString)" + (afterWorkoutStart.map { ".\($0)" } ?? "")
        return (id, parts.kicker ?? String(localized: "Coach"), parts.headline)
    }

    /// The coach's own messages of the timeline's days with what the reader asked under each, what each message stores,
    /// and the explanations written today by the entry they stand under.
    struct TimelineNotes {
        var notes: [ForgeTimeline.CoachNote] = []
        var messages: [String: ChatMessage] = [:]
        var explanations: [String: String] = [:]
    }

    /// `leavingOut`: the message the page already speaks elsewhere (today's advice), which the timeline does not repeat.
    func timelineNotes(days: Int, now: Date = Date(), leavingOut adviceId: String? = nil) -> TimelineNotes {
        var out = TimelineNotes()
        // Answers to "explain this" written today, by entry key; they are not follow-ups of a note.
        let prefix = ForgeCoachNotes.explanationKey("", day: LogicalDay.key(now))
        var explained: [String: String] = [:]
        for (key, value) in UserDefaults.standard.dictionaryRepresentation() where key.hasPrefix(prefix) {
            if let id = value as? String { explained[id] = String(key.dropFirst(prefix.count)) }
        }
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        for conversation in conversations {
            let thread = conversation.messages
            for (index, m) in thread.enumerated() where m.role == .assistant && m.date >= cutoff {
                if let key = explained[m.id.uuidString] { out.explanations[key] = m.text }
                let origin: ForgeTimeline.CoachNote.Origin
                switch m.origin {
                case .brief: origin = .brief
                case .checkIn: origin = .checkIn
                case .nudge: origin = ForgeTimeline.CoachNote.Origin.legacy(nudgeText: m.text)
                case .afterWorkout: origin = .afterWorkout
                case .evening: origin = .evening
                case .weeklyReview: origin = .weeklyReview
                case .reply: continue
                }
                if m.id.uuidString == adviceId { continue }
                // What the reader asked after this note and what the coach answered, until the coach
                // speaks up on its own again.
                var followUps: [ForgeTimeline.FollowUp] = []
                var j = index + 1
                while j < thread.count, !(thread[j].role == .assistant && thread[j].origin.isCoachInitiated) {
                    if thread[j].role == .user, j + 1 < thread.count, thread[j + 1].role == .assistant,
                       explained[thread[j + 1].id.uuidString] == nil {
                        followUps.append(.init(question: thread[j].text, answer: thread[j + 1].text))
                        j += 2
                    } else {
                        j += 1
                    }
                }
                out.notes.append(.init(id: m.id.uuidString, date: m.date, text: m.text, origin: origin,
                                       workoutId: m.workoutId, replies: m.replies, basis: m.basis,
                                       followUps: followUps))
                out.messages[m.id.uuidString] = m
            }
        }
        return out
    }

    /// Open the thread an unprompted note lives in, so a reply to it is read with the note in view. A
    /// morning note sits in its own day thread, archived once the day is over; replying brings it back.
    @discardableResult
    func focusConversation(containing messageId: UUID) -> Bool {
        guard let thread = conversations.first(where: { $0.messages.contains { $0.id == messageId } }) else {
            return false
        }
        if thread.archived { setArchived(thread.id, false) }
        switchTo(thread.id)
        return true
    }

    /// A question asked from a chip under a timeline note, answered briefly in the note's own thread: the
    /// question is stored as the reader's turn, the answer as the coach's reply, so both show under the note
    /// and in the chat. Figures in the answer pass the same guard as the notes.
    @discardableResult
    func answerInline(to noteId: UUID, question: String) async -> Bool {
        guard CoachFeaturePrefs.isEnabled, isConfigured, dataConsent, !sending,
              focusConversation(containing: noteId) else { return false }
        appendMessage(ChatMessage(role: .user, text: question))
        noteTurn = true
        defer { noteTurn = false }
        return await runSeededTurnCancellable(instruction: ForgeCoachNotes.inlineAnswerInstruction(question),
                                              prefix: "", stampKey: ForgeCoachNotes.lastInlineAnswerKey,
                                              origin: .reply)
    }

    /// "Explain this" on a notice or a report: two sentences about exactly that entry, from the figures the
    /// device shows with it. The answer's id is kept for the day, so the entry shows it and nothing is asked
    /// twice.
    @discardableResult
    func explainInline(key: String, title: String, figures: String, now: Date = Date()) async -> Bool {
        guard CoachFeaturePrefs.isEnabled, isConfigured, dataConsent, !sending else { return false }
        let storeKey = ForgeCoachNotes.explanationKey(key, day: LogicalDay.key(now))
        guard UserDefaults.standard.string(forKey: storeKey) == nil else { return false }
        appendMessage(ChatMessage(role: .user, text: String(localized: "Explain: \(title)")))
        noteTurn = true
        defer { noteTurn = false }
        let spoke = await runSeededTurnCancellable(
            instruction: ForgeCoachNotes.explainInstruction(title: title, figures: figures),
            prefix: "", stampKey: ForgeCoachNotes.lastInlineAnswerKey, origin: .reply)
        if spoke, let answer = conversations.first(where: { $0.id == activeConversationID })?.messages.last,
           answer.role == .assistant {
            UserDefaults.standard.set(answer.id.uuidString, forKey: storeKey)
        }
        return spoke
    }

    /// Whether a note of this kind was written on the logical day before `now`. A kind the reader asked to
    /// hear less often skips the day after one.
    func forgeWroteYesterday(_ origin: ChatMessage.Origin, now: Date = Date()) -> Bool {
        guard let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now).map({ LogicalDay.key($0) }) else { return false }
        return conversations.contains { $0.messages.contains { $0.origin == origin && LogicalDay.key($0.date) == yesterday } }
    }

    func lessOftenHolds(_ kind: ForgeCoachNotes.Kind, origin: ChatMessage.Origin, now: Date) -> Bool {
        ForgeNotices.list(ForgeNotices.lessOftenKey).contains(kind.rawValue) && forgeWroteYesterday(origin, now: now)
    }

    static func noteMinutes(_ row: WorkoutRow) -> Int {
        Int(((row.durationS ?? Double(row.endTs - row.startTs)) / 60).rounded())
    }
}

extension ChatMessage {
    /// Whether the coach drew on what it remembers about the reader for this note.
    var usedMemory: Bool {
        let memory: Set<ChatMessage.LocalContextCategory> = [.conversationMemory, .semanticMemory, .keywordMemory]
        return !memoryWrites.isEmpty || localContextUsed.contains(where: memory.contains)
            || toolsUsed.contains { $0.contains("fact") || $0.contains("memory") }
    }
}
