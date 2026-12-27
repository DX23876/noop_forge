#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

/// The small microphone beside a set: say "80 kilos for 8" and confirm what was understood. Not there on a phone that cannot turn
/// speech into text by itself, without a network.
///
/// Analysis migration required: no.
struct SpokenSetButton: View {
    let model: NativeWorkoutSessionModel
    let entry: UUID
    let exercises: [TrainingExercise]
    /// The set's id, and whether it is a new one.
    var onSaved: (UUID, Bool) -> Void = { _, _ in }
    @State private var open = false
    @FollowsSettings("coach.chat.replyLanguage") private var followed

    /// Asked once per language: the rows are drawn often and the answer does not change while the app runs.
    private static var known: [String: Bool] = [:]
    private static var offered: Bool {
        let language = CoachVoiceInput.recognitionLocale.identifier
        if let answer = known[language] { return answer }
        let answer = CoachVoiceInput.isSupported
        known[language] = answer
        return answer
    }

    var body: some View {
        if Self.offered {
            Button { open = true } label: {
                Image(systemName: "mic").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    .frame(width: 44, height: 44)
                    .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Say your set"))
            .sheet(isPresented: $open) {
                SpokenSetPage(model: model, entry: entry, exercises: exercises, onSaved: onSaved)
                    .presentationDetents([.medium, .large])
            }
        }
    }
}

/// Listening, what was understood, and the one tap that saves it. The words and the reading are `SpokenSetSheet`'s; Android draws
/// the same states in `ForgeSpokenSet.kt`.
struct SpokenSetPage: View {
    @ObservedObject var model: NativeWorkoutSessionModel
    let entry: UUID
    let exercises: [TrainingExercise]
    let onSaved: (UUID, Bool) -> Void

    private enum Step { case waiting, listening, typing, answered }
    @StateObject private var voice = CoachVoiceInput()
    @State private var step = Step.waiting
    @State private var denied = false
    @State private var text = ""
    @State private var answer: SpokenSetSheet.Answer?
    @State private var card: SpokenSetSheet.Card?
    @State private var typed: [String: String] = [:]
    @State private var problem: String?
    @FocusState private var typing: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    private let words = SpokenSetSheet.Words()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch step {
                    case .waiting: ForgeStateLine(.loading(lines: 2))
                    case .listening: listening
                    case .typing: typingField
                    case .answered: answered
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(ForgeSpacing.gutterDetail)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(words.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .task { if step == .waiting { start() } }
        // A pause ends the sentence, so nobody has to reach for the phone with chalk on the hands.
        .task(id: "\(step)|\(voice.partialTranscript)") {
            guard step == .listening else { return }
            try? await Task.sleep(nanoseconds: voice.partialTranscript.isEmpty ? 10_000_000_000 : 1_800_000_000)
            if !Task.isCancelled, step == .listening { finish() }
        }
        .onDisappear { voice.cancel() }
    }

    // MARK: Listening and typing

    private var listening: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label { Text(verbatim: words.listening) } icon: { Image(systemName: "mic.fill").foregroundStyle(ForgeColor.trainingAccent) }
                .font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
            Text(verbatim: voice.partialTranscript.isEmpty ? words.example : voice.partialTranscript)
                .font(ForgeFont.text(.title3)).foregroundStyle(voice.partialTranscript.isEmpty ? ForgeColor.secondary : ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
            ForgeCardButtons(first: words.stop, second: words.type, tint: ForgeColor.trainingAccent, onFirst: finish, onSecond: typeInstead)
            quiet(words.stays)
        }
    }

    private var typingField: some View {
        VStack(alignment: .leading, spacing: 16) {
            if denied {
                quiet(words.denied)
                Button(words.settings) { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent).frame(minHeight: 44)
            } else if let message = voice.statusMessage { quiet(message) }
            TextField(words.field, text: $text, prompt: Text(verbatim: words.example))
                .font(ForgeFont.text(.body)).textFieldStyle(.roundedBorder)
                .submitLabel(.done).autocorrectionDisabled()
                .focused($typing)
                .onSubmit { read([text]) }
            ForgeCardButtons(first: words.read, second: denied ? nil : words.speak, tint: ForgeColor.trainingAccent,
                             onFirst: { read([text]) }, onSecond: start)
        }
        .onAppear { typing = true }
    }

    // MARK: What was understood

    @ViewBuilder private var answered: some View {
        if let card {
            ForgeReadCard(title: card.title, value: card.value, from: card.from, doubt: card.doubt, refusal: problem, yes: card.yes, no: secondWord,
                          enabled: ready(card), tint: ForgeColor.trainingAccent, onYes: { save(card) }, onNo: secondTry) { fields(card) }
        } else if let answer, !answer.cards.isEmpty {
            if let several = answer.several { Text(verbatim: several).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader) }
            ForgeGroup {
                ForEach(Array(answer.cards.enumerated()), id: \.offset) { i, item in
                    if i > 0 { ForgeRowDivider(inset: 16) }
                    choice(item.value, item.title) { pick(item) }
                }
            }
            again
        } else {
            Text(verbatim: answer?.refusal ?? "").font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            again
        }
    }

    @ViewBuilder private func fields(_ card: SpokenSetSheet.Card) -> some View {
        ForEach(card.notes, id: \.self) { quiet($0) }
        if let choose = card.choose {
            Text(verbatim: choose).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
            ForEach(card.choices) { item in choice(item.title, nil) { read([card.proposal.heard], chosen: item.id) } }
        }
        ForEach(card.asks) { ask in
            HStack(spacing: 8) {
                Text(verbatim: ask.title).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                TextField(ask.title, text: Binding(get: { typed[ask.field] ?? "" }, set: { typed[ask.field] = $0; problem = nil }), prompt: Text(verbatim: ""))
                    .keyboardType(ask.decimal ? .decimalPad : .numberPad).multilineTextAlignment(.trailing)
                    .textFieldStyle(.roundedBorder).frame(width: 96).frame(minHeight: 44)
                if let unit = ask.unit { Text(verbatim: unit).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
            }
        }
    }

    private func choice(_ title: String, _ detail: String?, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            ForgeRow(systemImage: "dumbbell", tint: ForgeColor.trainingAccent, title: title, subtitle: detail, plainMark: true)
        }
        .buttonStyle(.plain)
    }

    private var again: some View {
        ForgeCardButtons(first: denied ? words.type : words.again, second: denied ? nil : words.type, tint: ForgeColor.trainingAccent,
                         onFirst: denied ? typeInstead : start, onSecond: typeInstead)
    }
    private var secondWord: String { denied ? words.type : words.again }
    private func secondTry() { if denied { typeInstead() } else { start() } }

    private func quiet(_ line: String) -> some View {
        Text(verbatim: line).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Steps

    private func start() {
        answer = nil; card = nil; problem = nil
        func listen() {
            voice.startTranscribing { _ in }
            // The microphone would not start: the reason stands over the field to type in.
            step = voice.isRecording ? .listening : .typing
        }
        func refuse() { denied = true; step = .typing }
        switch voice.authorization {
        case .authorized: listen()
        case .notDetermined: voice.requestAuthorization { if $0 == .authorized { listen() } else { refuse() } }
        default: refuse()
        }
    }

    private func typeInstead() {
        voice.cancel()
        card = nil; answer = nil; problem = nil
        step = .typing
    }

    private func finish() {
        let heard = voice.alternatives
        voice.stopTranscribing { said in read(heard.isEmpty ? [said] : heard) }
    }

    private func read(_ heard: [String], chosen: String? = nil) {
        typing = false; problem = nil
        let found = SpokenSetSheet.read(heard, draft: model.draft, entry: entry, chosen: chosen, exercises: exercises,
                                        language: CoachVoiceInput.recognitionLocale.identifier)
        answer = found
        card = found.cards.count == 1 ? found.cards.first : nil
        typed = [:]
        step = .answered
    }

    private func pick(_ item: SpokenSetSheet.Card) { typed = [:]; problem = nil; card = item }

    private func ready(_ card: SpokenSetSheet.Card) -> Bool {
        card.choose == nil && card.asks.allSatisfy { !(typed[$0.field] ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
    }

    private func save(_ card: SpokenSetSheet.Card) {
        var proposal = card.proposal
        for ask in card.asks {
            guard let next = SpokenSetSheet.fill(proposal, field: ask.field, typed: typed[ask.field] ?? "", draft: model.draft, exercises: exercises) else { problem = words.wrong; return }
            proposal = next.proposal
        }
        guard let set = model.logSpoken(proposal, near: entry) else { problem = words.notSaved; return }
        onSaved(set, proposal.kind == .newSet)
        dismiss()
    }
}
#endif
