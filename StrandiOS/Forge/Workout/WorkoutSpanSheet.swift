#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore

/// "Change start or end": two sliders within the recorded workout, what the shorter one then holds, and the way back to the full one.
/// Package W1.
///
/// Analysis migration required: no.
struct WorkoutSpanSheet: View {
    @FollowsSettings private var followed
    let row: WorkoutRow
    /// Where the end slider begins, when the page suggested an end.
    var suggestedEnd: Int?
    let changed: (WorkoutRow) -> Void
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var intelligence: IntelligenceEngine
    @Environment(\.dismiss) private var dismiss
    @State private var span: SessionSpan.State?
    @State private var failure: String?
    @State private var from = 0.0
    @State private var to = 1.0
    @State private var seen: SessionSpan.Values?
    @State private var previewFailure: String?
    @State private var busy = false

    /// The core's sentence for its own refusals, the general one for everything else.
    static func sentence(_ error: Error) -> String {
        (error as? SessionSpan.Refusal).map { SpanText.refusal($0).words } ?? String(localized: "Changes could not be saved.")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let span, span.refusal == nil { form(span) } else if let refusal = span?.refusal { note(SpanText.refusal(refusal).words) } else if let failure {
                        note(failure)
                        Button { Task { await read() } } label: { Text("Try again").font(ForgeFont.rowLabel).frame(minHeight: 44) }.tint(ForgeColor.accent)
                    } else { ForgePageLoading(cards: 2) }
                }
                .padding(ForgeSpacing.gutterDetail)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(Text("Change start or end"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.disabled(busy) } }
            .safeAreaInset(edge: .bottom) { if let span, span.refusal == nil { buttons(span) } }
        }
        .interactiveDismissDisabled(busy)
        .task { await read() }
        .task(id: "\(from)|\(to)|\(span != nil)") { await preview() }
    }

    // MARK: Times

    /// Whole minutes from the recorded start; the last step is the recorded end itself, also when it lies between two minutes.
    private func steps(_ s: SessionSpan.State) -> Double { max(1, (Double(s.originalEndTs - s.originalStartTs) / 60).rounded(.up)) }
    private func time(_ step: Double, _ s: SessionSpan.State) -> Int { min(s.originalEndTs, s.originalStartTs + Int(step) * 60) }
    private func step(_ ts: Int, _ s: SessionSpan.State) -> Double { min(steps(s), (Double(ts - s.originalStartTs) / 60).rounded(ts == s.originalEndTs ? .up : .toNearestOrAwayFromZero)) }

    @ViewBuilder private func form(_ s: SessionSpan.State) -> some View {
        note(SpanText.explain.words)
        VStack(alignment: .leading, spacing: 14) {
            slider(String(localized: "Start"), value: $from, s) { if from > to - 1 { to = min(steps(s), from + 1); from = min(from, to - 1) } }
            slider(String(localized: "time.end", defaultValue: "End"), value: $to, s) { if to < from + 1 { from = max(0, to - 1); to = max(to, from + 1) } }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        values
        if let failure { note(failure) }
    }

    private func slider(_ label: String, value: Binding<Double>, _ s: SessionSpan.State, moved: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: label).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                Spacer(minLength: 12)
                Text(verbatim: AppClock.hourMinute(unix: time(value.wrappedValue, s))).font(ForgeFont.bodyStrong).monospacedDigit().foregroundStyle(ForgeColor.text)
            }
            .accessibilityHidden(true)
            Slider(value: value, in: 0...steps(s), step: 1)
                .tint(ForgeColor.trainingAccent).disabled(busy)
                .onChange(of: value.wrappedValue) { moved() }
                .accessibilityLabel(Text(verbatim: label))
                .accessibilityValue(Text(verbatim: AppClock.hourMinute(unix: time(value.wrappedValue, s))))
        }
    }

    // MARK: What the shorter workout holds

    @ViewBuilder private var values: some View {
        if let seen {
            VStack(alignment: .leading, spacing: 10) {
                fact(String(localized: "Active time"), RaceUnits.clock(seen.activeSeconds))
                if let m = seen.distanceM { fact(String(localized: "Distance"), RaceUnits.distance(m)) }
                if let bpm = seen.avgHr { fact(String(localized: "Average heart rate"), "\(bpm) bpm") }
                if let kcal = seen.energyKcal { fact(String(localized: "Calories"), "\(Int(kcal.rounded())) kcal") }
                if let climb = seen.climbM { fact(String(localized: "Climb"), RaceUnits.height(climb)) }
            }
            .forgeCard(radius: ForgeRadius.card, padding: 16)
            ForEach(seen.typed, id: \.self) { f in if let p = SpanText.typed(f) { note(p.words) } }
            ForEach(seen.unknown, id: \.self) { note(SpanText.unknown($0).words) }
        } else if let previewFailure { note(previewFailure) } else { ForgeStateLine(.loading(lines: 3)).forgeCard(radius: ForgeRadius.card, padding: 16) }
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: label).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            Spacer(minLength: 12)
            Text(verbatim: value).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Buttons

    private func moved(_ s: SessionSpan.State) -> Bool { time(from, s) != s.startTs || time(to, s) != s.endTs }

    private func buttons(_ s: SessionSpan.State) -> some View {
        // At both ends of the recording there is nothing to shorten, only the full workout to bring back.
        let whole = time(from, s) == s.originalStartTs && time(to, s) == s.originalEndTs
        return VStack(spacing: 8) {
            if !(whole && s.isShortened) {
                Button { write { try await repo.shortenWorkout(row, from: time(from, s), to: time(to, s), intelligence: intelligence) } } label: {
                    Text(verbatim: SpanText.title.words).font(ForgeFont.calloutStrong).frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.noopProminent).noopTint(ForgeColor.trainingAccent)
                .disabled(busy || !moved(s) || seen == nil)
            }
            if s.isShortened {
                Button { write { try await repo.restoreWorkout(row, intelligence: intelligence) } } label: {
                    Text(verbatim: SpanText.restore.words).font(ForgeFont.calloutStrong).frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.noopBordered).noopTint(ForgeColor.trainingAccent).disabled(busy)
            }
        }
        .padding(.horizontal, ForgeSpacing.gutterDetail).padding(.vertical, 12)
        .background(ForgeColor.canvas)
    }

    private func write(_ work: @escaping () async throws -> WorkoutRow) {
        busy = true; failure = nil
        Task {
            do { let now = try await work(); busy = false; dismiss(); changed(now) } catch { busy = false; failure = Self.sentence(error) }
        }
    }

    // MARK: Reading

    private func read() async {
        failure = nil
        do {
            let s = try await repo.spanState(row)
            from = step(s.startTs, s)
            to = max(from + 1, step(suggestedEnd.map { min(max($0, s.startTs + 60), s.originalEndTs) } ?? s.endTs, s))
            span = s
        } catch let r as SessionSpan.Refusal { failure = SpanText.refusal(r).words } catch { failure = String(localized: "This could not be read.") }
    }

    private func preview() async {
        guard let s = span, s.refusal == nil else { return }
        // The slider passes many minutes; only the one it rests on is worked out.
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        do {
            let v = try await repo.spanPreview(row, from: time(from, s), to: time(to, s))
            guard !Task.isCancelled else { return }
            seen = v; previewFailure = nil
        } catch {
            guard !Task.isCancelled else { return }
            seen = nil; previewFailure = (error as? SessionSpan.Refusal).map { SpanText.refusal($0).words } ?? String(localized: "This could not be read.")
        }
    }
}
#endif
