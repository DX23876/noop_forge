#if os(iOS)
import SwiftUI
import StrandDesign
import StrandCore

/// The test week that finds the weights: what it is and which days, then one set after another with one question, and at the end a
/// list of weights to look through and take over. Android draws the same in `ForgeStrengthTest.kt`.
///
/// Analysis migration required: no.
struct StrengthTestWeekPage: View {
    @ObservedObject private var model = StrengthTestWeekModel.shared
    @EnvironmentObject private var repo: Repository
    @State private var days: Set<Int>?
    @State private var place = "gym"
    /// The exercise that is open; the first one that is not done unless the wearer picked another.
    @State private var picked: String?
    @State private var asksEnd = false

    var body: some View {
        ForgePlainPage(title: AppPages.title(.strengthTest), tab: .training, refresh: { await model.load(repo: repo) }) {
            if let state = model.state { running(state) } else if let offer = model.offer { begin(offer) }
            if model.failed {
                ForgeStateLine(.failed(retry: { Task { await model.load(repo: repo) } })).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else if !model.loaded { ForgeStateLine(.loading(lines: 5)).forgeCard(radius: ForgeRadius.card, padding: 16) }
        }
        .task { await model.load(repo: repo) }
        .onDisappear { model.leave(repo: repo) }
    }

    // MARK: Before the start

    @ViewBuilder private func begin(_ offer: StrengthTestOffer) -> some View {
        ForgePagePhoto(name: "msg_testweek_chalk")
        card {
            line(offer.pitch)
            quiet(offer.safety)
            if let beginner = offer.beginner { quiet(beginner) }
        }
        if let blocked = offer.blockedText {
            card { warning(blocked) }
        } else {
            card {
                heading(String(localized: "On which days?"))
                quiet(offer.daysText)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { dayChips(offer) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 8) { dayChips(offer) }
                }
                if !offer.places.isEmpty {
                    heading(String(localized: "Where do you train?"))
                    WaysChipRow(label: String(localized: "Where do you train?"), items: offer.places.map { .init(id: $0.id, title: $0.title) }, chosen: place) { place = $0 }
                }
                refusal
                GuidedButton(title: offer.begin) { model.start(days: chosen(offer), place: offer.places.isEmpty ? nil : place, repo: repo) }
                    .disabled(model.busy || missing(offer) != nil)
                if let missing = self.missing(offer) { quiet(missing) }
            }
        }
    }

    private func chosen(_ offer: StrengthTestOffer) -> Set<Int> { days ?? Set(offer.suggested) }

    /// Why the week cannot start yet.
    private func missing(_ offer: StrengthTestOffer) -> String? { StrengthTestText.missing(days: chosen(offer).count)?.words }

    private func dayChips(_ offer: StrengthTestOffer) -> some View {
        ForEach(offer.days) { day in
            let on = chosen(offer).contains(day.weekday)
            ForgeChip(title: day.title, chosen: on, tint: ForgeColor.trainingAccent) {
                var next = chosen(offer)
                if on { next.remove(day.weekday) } else { next.insert(day.weekday) }
                days = next
            }
            .frame(minHeight: 44)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    // MARK: The week

    @ViewBuilder private func running(_ state: StrengthTestState) -> some View {
        card {
            if state.standing == "waits" { warning(state.text ?? "") } else { line(state.text ?? "") }
            if state.standing == "today" { quiet(state.breathe) }
        }
        if state.standing == "today", let day = state.days.first(where: { $0.day == state.day }) {
            ForEach(day.lifts) { lift in
                if lift.step == "set", lift.id == open(day) {
                    StrengthTestSetCard(lift: lift, state: state, busy: model.busy) { kg, reps, left in
                        picked = lift.id
                        StrandHaptic.commit.play()
                        model.set(lift.id, kg: kg, reps: reps, left: left, repo: repo)
                    } onHurts: { model.hurts(lift.id, repo: repo) } onUndo: { model.undo(lift.id, repo: repo) }
                    .id("\(lift.id)|\(lift.sets.count)")
                } else { closed(lift) }
            }
        } else if !state.found.isEmpty { StrengthTestWeightsCard(state: state, busy: model.busy) { model.confirm($0, repo: repo) } }
        if state.standing != "today" {
            ForEach(state.days) { day in
                card {
                    heading(day.title)
                    ForEach(day.lifts) { lift in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: lift.name).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            if let words = lift.suggestion?.text ?? (lift.step == "pain" ? lift.text : nil) { quiet(words) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        refusal
        Button(state.end) { asksEnd = true }
            .font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.secondary).frame(maxWidth: .infinity, minHeight: 44)
            .disabled(model.busy)
            .confirmationDialog(state.end, isPresented: $asksEnd, titleVisibility: .visible) {
                Button("End", role: .destructive) { picked = nil; days = nil; model.end(repo: repo) }
            } message: { Text(verbatim: state.endAsk) }
    }

    private func open(_ day: StrengthTestState.Day) -> String? {
        let free = day.lifts.filter { $0.step == "set" }
        return (free.first { $0.id == picked } ?? free.first)?.id
    }

    /// An exercise that is done, that hurt, or that waits for its turn.
    @ViewBuilder private func closed(_ lift: StrengthTestState.Lift) -> some View {
        if lift.step == "set" {
            Button { picked = lift.id } label: {
                ForgeRow(systemImage: "dumbbell", tint: ForgeColor.trainingAccent, title: lift.name, subtitle: lift.text, plainMark: true)
            }
            .buttonStyle(.plain)
            .forgeCard(radius: ForgeRadius.card, padding: 0)
        } else {
            card {
                heading(lift.name)
                quiet(lift.suggestion?.text ?? lift.text ?? "")
                if !lift.sets.isEmpty { undo(lift) }
            }
        }
    }

    private func undo(_ lift: StrengthTestState.Lift) -> some View {
        Button("Undo") { picked = lift.id; model.undo(lift.id, repo: repo) }
            .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent).frame(minHeight: 44)
            .disabled(model.busy)
            .accessibilityLabel(Text(verbatim: "\(String(localized: "Undo")), \(lift.name)"))
    }

    @ViewBuilder private var refusal: some View { if let text = model.refusal { warning(text) } }

    // MARK: Words

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
    private func heading(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
    private func line(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
    }
    private func quiet(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }
    private func warning(_ text: String) -> some View {
        Label { Text(verbatim: text).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "exclamationmark.triangle") }
            .font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
            .accessibilityElement(children: .combine)
    }
}

/// One set: how heavy, how often, and how many more would have gone. The answer logs it.
private struct StrengthTestSetCard: View {
    let lift: StrengthTestState.Lift
    let state: StrengthTestState
    let busy: Bool
    let onSet: (Double, Int, String) -> Void
    let onHurts: () -> Void
    let onUndo: () -> Void
    @State private var kg: Double?
    @State private var reps: Int?

    private var weights: [StrengthTestState.Weight] { lift.weights ?? [] }
    private var at: Int { weights.firstIndex { $0.kg == kg ?? lift.weightKg } ?? 0 }
    private var count: Int { reps ?? lift.reps ?? 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: lift.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                if let text = lift.text { Text(verbatim: text).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text) }
                if let hint = lift.hint { Text(verbatim: hint).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if weights.indices.contains(at) {
                GuidedValueRow(title: String(localized: "Weight"), value: weights[at].text, focused: false,
                               minus: { if at > 0 { kg = weights[at - 1].kg } }, plus: { if at + 1 < weights.count { kg = weights[at + 1].kg } }, edit: nil) {
                    VStack(spacing: 2) {
                        Text.forgeFigure(weights[at].text, 28).foregroundStyle(ForgeColor.text)
                        if let plates = weights[at].plates { Text(verbatim: plates).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).multilineTextAlignment(.center) }
                    }
                }
            }
            GuidedValueRow(title: String(localized: "Repetitions"), value: String(count), focused: false,
                           minus: { if count > 1 { reps = count - 1 } }, plus: { if count < 30 { reps = count + 1 } }, edit: nil) {
                Text.forgeFigure(String(count), 28).foregroundStyle(ForgeColor.text)
            }
            Text(verbatim: state.question).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                ForEach(state.answers) { answer in
                    Button {
                        guard weights.indices.contains(at) else { return }
                        onSet(weights[at].kg, count, answer.key)
                    } label: {
                        Text(verbatim: answer.text).font(ForgeFont.calloutStrong).frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.noopBordered).noopTint(ForgeColor.trainingAccent)
                }
            }
            HStack {
                Button(state.hurts, action: onHurts).foregroundStyle(ForgeColor.destructive)
                Spacer()
                if !lift.sets.isEmpty { Button("Undo", action: onUndo).foregroundStyle(ForgeColor.trainingAccent) }
            }
            .font(ForgeFont.rowLabel).frame(minHeight: 44)
        }
        .disabled(busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}

/// The weights that were found, each to be changed, and the one tap that takes them over.
private struct StrengthTestWeightsCard: View {
    let state: StrengthTestState
    let busy: Bool
    let onConfirm: ([String: Double]) -> Void
    @State private var changed: [String: Double] = [:]

    private func kg(_ lift: StrengthTestState.Lift) -> Double { changed[lift.id] ?? lift.confirmedKg ?? lift.suggestion?.weightKg ?? 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(verbatim: state.weightsTitle).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            Text(verbatim: state.estimate).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(state.found) { lift in
                let weights = lift.suggestion?.weights ?? [], at = weights.firstIndex { $0.kg == kg(lift) } ?? 0
                if weights.indices.contains(at) {
                    GuidedValueRow(title: lift.name, value: weights[at].text, focused: false,
                                   minus: { if at > 0 { changed[lift.id] = weights[at - 1].kg } },
                                   plus: { if at + 1 < weights.count { changed[lift.id] = weights[at + 1].kg } }, edit: nil) {
                        Text.forgeFigure(weights[at].text, 24).foregroundStyle(ForgeColor.text)
                    }
                }
            }
            if let taken = state.taken, changed.isEmpty {
                Label { Text(verbatim: taken).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: "checkmark") }
                    .font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
            } else {
                GuidedButton(title: state.confirm) {
                    onConfirm(Dictionary(uniqueKeysWithValues: state.found.map { ($0.id, kg($0)) }))
                }
            }
        }
        .disabled(busy)
        .onChange(of: state.found.map(\.confirmedKg)) { _, _ in changed = [:] }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        .strandHaptic(.success, trigger: state.taken)
    }
}

/// On the Training tab and the Strength page: the offer, once, when the followed plan has exercises without a weight; and while a
/// test week runs, where it stands and the way in. Draws nothing otherwise.
struct StrengthTestWeekCard: View {
    /// The page around it opens the test week: the answered offer is gone at once, and a destination of its own with it.
    let onOpen: () -> Void
    @ObservedObject private var model = StrengthTestWeekModel.shared
    @WatchedRepository(.data(.strength), .data(.workouts)) private var repo: Repository

    var body: some View {
        Group {
            if let state = model.state {
                Button(action: onOpen) {
                    ForgeRow(systemImage: "scalemass", tint: ForgeColor.trainingAccent, title: state.title, subtitle: state.text, plainMark: true)
                }
                .buttonStyle(.plain)
                .forgeCard(radius: ForgeRadius.card, padding: 0)
            } else if let offer = model.offer, offer.asks, !offer.blocked {
                ForgeOfferCard(offer: .strengthTest, title: offer.title, text: offer.pitch, yes: String(localized: "Show me"), tint: ForgeColor.trainingAccent, onYes: onOpen)
            }
        }
        .taskEvenWhileEmpty(id: repo.reloadKey(.strength, .workouts)) { await model.loadCard(repo: repo) }
    }
}
#endif
