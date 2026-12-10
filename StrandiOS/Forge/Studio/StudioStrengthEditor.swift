#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The strength editor (ui-brief.md §6): exercise rows; a tap opens the exercise's sets as a compact table (kind,
// repetitions, reps in reserve, load, tempo) with its rest. Swipe deletes, the row's menu moves it up or down, and two
// neighbours can be joined into a superset, shown by a link glyph between them. Simple mode speaks of "leave 2 in the
// tank"; Detailed shows RIR, tempo and the share of the estimated max.
//
// Analysis migration required: no.

struct StudioStrengthEditor: View {
    @Binding var session: StudioSession
    let detailed: Bool
    let exercises: [TrainingExercise]
    var onAddExercise: () -> Void = {}

    @State private var open: String?

    private var strength: StudioStrength {
        if case .strength(let s) = session.content { return s }
        return StudioStrength(exercises: [])
    }

    private func set(_ items: [StudioExercise]) {
        session.content = .strength(StudioStrength(exercises: items))
    }

    private func name(_ id: String) -> String { exercises.first { $0.id == id }?.title ?? id }

    var body: some View {
        List {
            ForEach(Array(strength.exercises.enumerated()), id: \.element.id) { index, exercise in
                Section {
                    exerciseRow(exercise, index: index)
                    if open == exercise.id { setTable(index: index) }
                } footer: {
                    if index + 1 < strength.exercises.count { supersetToggle(index: index) }
                }
            }
            Section {
                Button(action: onAddExercise) {
                    Label(String(localized: "Add exercise"), systemImage: "plus.circle.fill")
                        .font(.system(.callout, weight: .semibold))
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 0, for: .scrollContent)
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
        .animation(.snappy, value: open)
    }

    private func exerciseRow(_ exercise: StudioExercise, index: Int) -> some View {
        Button { open = open == exercise.id ? nil : exercise.id } label: {
            HStack(spacing: 12) {
                ForgeSymbolTile(symbol: "dumbbell.fill", tint: StudioKind.tint(.strength), size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name(exercise.exerciseId))
                        .font(.system(.callout, weight: .semibold))
                        .foregroundStyle(ForgeColor.text)
                        .lineLimit(2)
                    Text(summary(exercise))
                        .font(.system(.footnote))
                        .foregroundStyle(ForgeColor.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: open == exercise.id ? "chevron.up" : "chevron.down")
                    .font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions {
            Button(role: .destructive) {
                var copy = strength.exercises
                copy.remove(at: index)
                set(copy)
            } label: { Label(String(localized: "Delete"), systemImage: "trash") }
        }
        .contextMenu {
            if index > 0 {
                Button { move(index, by: -1) } label: { Label(String(localized: "Move up"), systemImage: "arrow.up") }
            }
            if index + 1 < strength.exercises.count {
                Button { move(index, by: 1) } label: { Label(String(localized: "Move down"), systemImage: "arrow.down") }
            }
        }
        .accessibilityHint(String(localized: "Shows the sets"))
    }

    private func move(_ index: Int, by offset: Int) {
        var copy = strength.exercises
        copy.swapAt(index, index + offset)
        set(copy)
    }

    /// "3 × 6–8 · 2 in the tank · 2:30 rest"
    private func summary(_ exercise: StudioExercise) -> String {
        let working = exercise.sets.filter { $0.kind != .warmup }
        var parts: [String] = []
        if let first = working.first { parts.append("\(working.count) × \(StudioSetText.reps(first))") }
        if let rir = working.first?.rir { parts.append(StudioSetText.reserve(rir, detailed: detailed)) }
        parts.append(String(localized: "\(StudioStepText.length(.seconds(exercise.restSeconds))) rest"))
        return parts.joined(separator: " · ")
    }

    // MARK: Sets

    @ViewBuilder private func setTable(index: Int) -> some View {
        let exercise = strength.exercises[index]
        ForEach(Array(exercise.sets.enumerated()), id: \.offset) { s, entry in
            StudioSetRow(set: Binding(get: { strength.exercises[index].sets[s] }, set: { value in
                var copy = strength.exercises
                copy[index].sets[s] = value
                set(copy)
            }), number: s + 1, detailed: detailed)
        }
        .onDelete { offsets in
            var copy = strength.exercises
            copy[index].sets.remove(atOffsets: offsets)
            set(copy)
        }
        HStack {
            Button {
                var copy = strength.exercises
                copy[index].sets.append(copy[index].sets.last ?? StudioSet(repsMin: 8, repsMax: 10, rir: 2))
                set(copy)
            } label: { Label(String(localized: "Add set"), systemImage: "plus") }
            .buttonStyle(.borderless)
            Spacer()
            Stepper(value: Binding(get: { exercise.restSeconds }, set: { value in
                var copy = strength.exercises
                copy[index].restSeconds = value
                set(copy)
            }), in: 15...600, step: 15) {
                Text(String(localized: "Rest \(StudioStepText.length(.seconds(exercise.restSeconds)))"))
                    .font(.system(.footnote)).monospacedDigit()
            }
            .fixedSize()
        }
    }

    // MARK: Supersets

    /// Joins this exercise with the next one (or parts them). Shown between the two, as a link glyph and a word.
    private func supersetToggle(index: Int) -> some View {
        let a = strength.exercises[index], b = strength.exercises[index + 1]
        let joined = a.supersetGroup != nil && a.supersetGroup == b.supersetGroup
        return Button {
            var copy = strength.exercises
            if joined {
                copy[index + 1].supersetGroup = nil
                if !(index > 0 && copy[index - 1].supersetGroup == copy[index].supersetGroup) {
                    copy[index].supersetGroup = nil
                }
            } else {
                let group = copy[index].supersetGroup ?? ((copy.compactMap(\.supersetGroup).max() ?? 0) + 1)
                copy[index].supersetGroup = group
                copy[index + 1].supersetGroup = group
            }
            set(copy)
        } label: {
            Label(joined ? String(localized: "Superset with the next") : String(localized: "Join as superset"),
                  systemImage: joined ? "link" : "link.badge.plus")
                .font(.system(.caption, weight: joined ? .semibold : .regular))
                .foregroundStyle(joined ? StudioKind.tint(.strength) : ForgeColor.secondary)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.top, 2)
    }
}

/// One set as a compact row: kind, repetitions, reserve, load and (Detailed) tempo.
struct StudioSetRow: View {
    @Binding var set: StudioSet
    let number: Int
    let detailed: Bool

    var body: some View {
        DisclosureGroup {
            Picker(String(localized: "Kind"), selection: $set.kind) {
                ForEach(StudioSet.Kind.allCases, id: \.self) { Text(StudioSetText.kind($0)).tag($0) }
            }
            Stepper(value: Binding(get: { set.repsMin ?? 8 }, set: { set.repsMin = $0; set.repsMax = max($0, set.repsMax ?? $0) }),
                    in: 1...50) {
                row(String(localized: "Reps from"), "\(set.repsMin ?? 8)")
            }
            Stepper(value: Binding(get: { set.repsMax ?? set.repsMin ?? 8 },
                                   set: { set.repsMax = $0; set.repsMin = min($0, set.repsMin ?? $0) }),
                    in: 1...50) {
                row(String(localized: "Reps to"), "\(set.repsMax ?? set.repsMin ?? 8)")
            }
            Stepper(value: Binding(get: { set.rir ?? 2 }, set: { set.rir = $0 }), in: 0...5, step: 1) {
                row(detailed ? String(localized: "Reps in reserve") : String(localized: "In the tank"),
                    (set.rir ?? 2).formatted(.number.precision(.fractionLength(0))))
            }
            if detailed {
                Stepper(value: Binding(get: { set.percent1RM ?? 0.75 }, set: { set.percent1RM = $0 }),
                        in: 0.3...1.0, step: 0.025) {
                    row(String(localized: "Of your max"), (set.percent1RM ?? 0.75).formatted(.percent.precision(.fractionLength(0...1))))
                }
                TextField(String(localized: "Tempo, e.g. 3-1-1"), text: Binding(get: { set.tempo ?? "" },
                                                                                  set: { set.tempo = $0.isEmpty ? nil : $0 }))
                    .textInputAutocapitalization(.never)
                    .keyboardType(.numbersAndPunctuation)
            }
        } label: {
            HStack(spacing: 10) {
                Text("\(number)")
                    .font(.system(.footnote, weight: .bold))
                    .foregroundStyle(ForgeColor.secondary)
                    .frame(width: 20)
                    .monospacedDigit()
                Text(StudioSetText.kind(set.kind))
                    .font(.system(.footnote))
                    .foregroundStyle(ForgeColor.secondary)
                Spacer()
                Text(StudioSetText.reps(set))
                    .font(.system(.callout, weight: .medium))
                    .monospacedDigit()
                if let rir = set.rir {
                    Text(StudioSetText.reserve(rir, detailed: detailed))
                        .font(.system(.footnote))
                        .foregroundStyle(ForgeColor.secondary)
                }
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).monospacedDigit().foregroundStyle(ForgeColor.secondary) }
    }
}

enum StudioSetText {
    static func kind(_ kind: StudioSet.Kind) -> String {
        switch kind {
        case .warmup: return String(localized: "Warm-up")
        case .working: return String(localized: "Working")
        case .top: return String(localized: "Top set")
        case .backoff: return String(localized: "Back-off")
        case .amrap: return String(localized: "As many as you can")
        }
    }

    static func reps(_ set: StudioSet) -> String {
        switch (set.repsMin, set.repsMax) {
        case let (lo?, hi?) where lo != hi: return "\(lo)–\(hi)"
        case let (lo?, _): return "\(lo)"
        case let (nil, hi?): return "\(hi)"
        default: return set.durationS.map { StudioStepText.length(.seconds($0)) } ?? "–"
        }
    }

    static func reserve(_ rir: Double, detailed: Bool) -> String {
        let n = Int(rir.rounded())
        return detailed ? String(localized: "RIR \(n)") : String(localized: "\(n) in the tank")
    }
}
#endif
