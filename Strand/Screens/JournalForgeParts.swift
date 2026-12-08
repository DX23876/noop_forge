import SwiftUI
import StrandDesign

// The journal's Forge pieces: the head with what is still open, a ring with one segment per question,
// the week as a strip of days that fill as they are answered, and the round answer buttons. Presentation
// only; the answers, their storage and their day attribution stay in `JournalLogCard`.
// Analysis migration required: no.

extension JournalGroup {
    /// The group's colour: its questions' icons, ring segments and lit answers carry it.
    var tint: Color {
        switch self {
        case .nutrition: StrandPalette.metricAmber
        case .supplements: StrandPalette.metricPurple
        case .lifestyle: StrandPalette.chargeColor
        case .health: StrandPalette.metricRose
        case .behaviour: StrandPalette.metricCyan
        case .other: StrandPalette.textSecondary
        }
    }

    var symbol: String {
        switch self {
        case .nutrition: "fork.knife"
        case .supplements: "pills.fill"
        case .lifestyle: "figure.walk"
        case .health: "heart.fill"
        case .behaviour: "brain.head.profile"
        case .other: "ellipsis"
        }
    }
}

/// A group's symbol in a soft disc of its colour. `lit` false greys it, for a question answered "no".
struct JournalGroupIcon: View {
    let group: JournalGroup
    var lit = true
    var size: CGFloat = 30

    var body: some View {
        let tint = lit ? group.tint : StrandPalette.textTertiary
        Image(systemName: group.symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.16), in: Circle())
            .accessibilityHidden(true)
    }
}

/// One ring around the day: a segment per shown question, lit in its group's colour once answered,
/// grey for "no", faint while open.
struct JournalDayRing: View {
    struct Segment: Identifiable {
        let id: String
        let tint: Color
        let answered: Bool
    }

    let segments: [Segment]
    var size: CGFloat = 76
    /// Up to this many questions each gets its own segment.
    static let segmentLimit = 24

    var body: some View {
        let count = max(1, segments.count)
        let gap = segments.count > 1 ? min(0.012, 0.3 / Double(count)) : 0
        let done = segments.filter(\.answered).count
        ZStack {
            if segments.count <= Self.segmentLimit {
                ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                    let start = Double(index) / Double(count) + gap / 2
                    let end = Double(index + 1) / Double(count) - gap / 2
                    Circle()
                        .trim(from: start, to: max(start, end))
                        .stroke(segment.answered ? segment.tint : StrandPalette.hairline,
                                style: StrokeStyle(lineWidth: 7, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
            } else {
                // Past a few dozen questions the segments shrink to a dashed hairline (a real store tracks 78), so
                // the ring shows one continuous share answered instead.
                Circle().stroke(StrandPalette.hairline, lineWidth: 7)
                Circle()
                    .trim(from: 0, to: Double(done) / Double(count))
                    .stroke(StrandPalette.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            Text(verbatim: "\(done)/\(segments.count)")
                .font(StrandFont.footnote.monospacedDigit())
                .foregroundStyle(StrandPalette.textSecondary)
        }
        .frame(width: size, height: size)
        .animation(.easeOut(duration: 0.25), value: segments.map(\.answered))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(segments.filter(\.answered).count) of \(segments.count) answered"))
    }
}

/// The week as days in a row: weekday letter, the date in a ring that fills with the share answered.
struct JournalWeekStrip: View {
    struct Day: Identifiable {
        let offset: Int
        let key: String
        let date: Date
        let fraction: Double
        var id: Int { offset }
    }

    let days: [Day]
    let selected: Int
    let onPick: (Int) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                Button { onPick(day.offset) } label: { cell(day) }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func cell(_ day: Day) -> some View {
        let isSelected = day.offset == selected
        return VStack(spacing: 6) {
            Text(day.date.formatted(.dateTime.weekday(.narrow).locale(AppLanguage.activeLocale)))
                .font(StrandFont.caption)
                .foregroundStyle(isSelected ? StrandPalette.textPrimary : StrandPalette.textTertiary)
            ZStack {
                Circle().stroke(StrandPalette.hairline, lineWidth: 3)
                Circle()
                    .trim(from: 0, to: day.fraction)
                    .stroke(StrandPalette.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(day.date.formatted(.dateTime.day()))
                    .font(StrandFont.footnote.monospacedDigit())
                    .foregroundStyle(isSelected ? StrandPalette.forgeOnAccent : StrandPalette.textPrimary)
                    .frame(width: 30, height: 30)
                    .background(isSelected ? StrandPalette.accent : Color.clear, in: Circle())
            }
            .frame(width: 36, height: 36)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(day.date.formatted(date: .complete, time: .omitted)))
        .accessibilityValue(Text("\(Int((day.fraction * 100).rounded())) percent answered"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The round yes and no buttons of a question row. Tapping the lit one again clears the answer.
struct JournalAnswerButtons: View {
    let answer: Bool?
    let tint: Color
    let onAnswer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            button(value: false, symbol: "xmark", label: "No")
            button(value: true, symbol: "checkmark", label: "Yes")
        }
    }

    private func button(value: Bool, symbol: String, label: LocalizedStringKey) -> some View {
        let lit = answer == value
        let fill = value ? tint : StrandPalette.textTertiary
        return Button { onAnswer(value) } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(lit ? StrandPalette.surfaceBase : StrandPalette.textSecondary)
                .frame(width: 40, height: 40)
                .background(lit ? fill : StrandPalette.surfaceInset, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(lit ? .isSelected : [])
    }
}

/// The short notice after "same as the day before", with a way back.
struct JournalUndoToast: View {
    let label: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: label)
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textPrimary)
            Spacer(minLength: 0)
            Button("Undo", action: onUndo)
                .font(StrandFont.footnote.weight(.semibold))
                .foregroundStyle(StrandPalette.accent)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 48)
        .background(StrandPalette.surfaceInset, in: Capsule())
    }
}
