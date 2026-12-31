#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign

/// Correcting a night's stages: choose a stretch on the night's picture (drag over it, or tap one) and say what it was.
/// What was measured stays stored, so every step can be taken back, the whole correction too. The rules are the core's
/// (`SleepStageEdit`), which Android's editor (`ForgeSleepStageEditor.kt`) draws from as well.
///
/// Analysis migration required: no.
struct ForgeSleepStageEditor: View {
    typealias Stretch = SleepStageEdit.Stretch

    @FollowsSettings private var followed
    let edit: StageEdit
    @ObservedObject var editor: SleepNightEditor
    @EnvironmentObject private var repo: Repository
    @Environment(\.dashboardAppModel) private var appModel
    @Environment(\.dismiss) private var dismiss

    @State private var picture: SleepStageEdit.Picture?
    @State private var painted = SleepStageEdit.paint(measured: [], strokes: [])
    /// What was set before each step, for Undo.
    @State private var steps: [[Stretch]] = []
    @State private var chosen: ClosedRange<Int>?
    @State private var read = false
    @State private var saving = false
    @State private var problem: String?
    @State private var listed = false

    private static let pictureHeight: CGFloat = 160
    private static let stepSeconds = 300
    private static let stages: [(key: String, stage: SleepStage)] = [
        ("wake", .awake), ("rem", .rem), ("light", .light), ("deep", .deep)
    ]

    private var changed: Bool { picture.map { $0.strokes != painted.strokes } ?? false }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ForgeSpacing.cardGapDetail) {
                    if let picture {
                        ForEach(SleepStageEditorPageBlock.allCases, id: \.self) { block($0, picture) }
                    } else if read {
                        Text(verbatim: SleepNightEditor.failureMessage(.noStages))
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: Self.pictureHeight)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, ForgeSpacing.gutterDetail)
                .padding(.vertical, 16)
            }
            .background(ForgeSheetBackdrop(tab: .sleep))
            .navigationTitle(Text("Correct sleep stages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Saving…" : "Save") { save() }.disabled(saving || !changed)
                }
            }
        }
        .tint(ForgeColor.restInk)
        .interactiveDismissDisabled(changed || saving)
        .task { await load() }
        .alert(Text(verbatim: problem ?? ""), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        }
    }

    /// The page's blocks stand in the core for both phones (`SleepStageEditorPageBlock`): no default here, so that none is left out.
    @ViewBuilder private func block(_ block: SleepStageEditorPageBlock, _ picture: SleepStageEdit.Picture) -> some View {
        switch block {
        case .night: night(picture)
        case .choice: choice(picture)
        case .list: list
        case .note:
            Text("Your stages stay when the strap syncs again, and your scores follow them. The measured ones are kept.")
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func load() async {
        guard !read else { return }
        let found = await repo.sleepStagePicture(edit.group)
        if let found { painted = SleepStageEdit.paint(measured: found.measured, strokes: found.strokes) }
        picture = found
        read = true
    }

    // MARK: The night

    private func night(_ picture: SleepStageEdit.Picture) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Drag over the night to choose a stretch, or tap one.")
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            GeometryReader { box in
                ForgeStageStairs(runs: painted.stages.map {
                    StageRunSmoothing.Run(stage: $0.stage, start: TimeInterval($0.start), end: TimeInterval($0.end))
                }, height: Self.pictureHeight, exact: true)
                .overlay(alignment: .topLeading) { marking(picture, width: box.size.width) }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 8)
                    .onChanged { drag in
                        choose(picture, from: drag.startLocation.x, to: drag.location.x, width: box.size.width)
                    })
                .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                    let at = time(picture, x: tap.location.x, width: box.size.width)
                    chosen = painted.stages.first { $0.start <= at && at < $0.end }.map { $0.start...$0.end }
                })
            }
            .frame(height: Self.pictureHeight)
            // The list below is the same night for VoiceOver.
            .accessibilityHidden(true)
            HStack {
                Text(verbatim: Self.clock(picture.start))
                Spacer()
                Text(verbatim: Self.clock(picture.start + (picture.end - picture.start) / 2))
                Spacer()
                Text(verbatim: Self.clock(picture.end))
            }
            .font(ForgeFont.axis).foregroundStyle(ForgeColor.secondary)
            HStack(spacing: 16) {
                Button { undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward").frame(minHeight: 44) }
                    .disabled(steps.isEmpty)
                Spacer(minLength: 8)
                Button { set([]) } label: { Text("Back to measured").frame(minHeight: 44) }
                    .disabled(painted.strokes.isEmpty)
            }
            .font(ForgeFont.rowLabel)
            .disabled(saving)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    @ViewBuilder private func marking(_ picture: SleepStageEdit.Picture, width: CGFloat) -> some View {
        if let chosen, picture.end > picture.start {
            let scale = width / CGFloat(picture.end - picture.start)
            let shape = RoundedRectangle(cornerRadius: ForgeRadius.xs, style: .continuous)
            shape.fill(ForgeColor.fill)
                .overlay(shape.strokeBorder(ForgeColor.text, lineWidth: 2))
                .frame(width: max(4, CGFloat(chosen.upperBound - chosen.lowerBound) * scale), height: Self.pictureHeight)
                .offset(x: CGFloat(chosen.lowerBound - picture.start) * scale)
                .allowsHitTesting(false)
        }
    }

    /// The moment under a finger, on a whole minute.
    private func time(_ picture: SleepStageEdit.Picture, x: CGFloat, width: CGFloat) -> Int {
        guard width > 0 else { return picture.start }
        let share = min(max(x / width, 0), 1)
        let exact = Double(picture.start) + Double(share) * Double(picture.end - picture.start)
        return min(max(Int((exact / 60).rounded()) * 60, picture.start), picture.end)
    }

    private func choose(_ picture: SleepStageEdit.Picture, from: CGFloat, to: CGFloat, width: CGFloat) {
        let one = time(picture, x: from, width: width), other = time(picture, x: to, width: width)
        guard one != other else { return }
        chosen = min(one, other)...max(one, other)
    }

    // MARK: The stretch

    private func choice(_ picture: SleepStageEdit.Picture) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let chosen {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: SleepNightEditing.spanText(start: chosen.lowerBound, end: chosen.upperBound))
                        .font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                    Spacer(minLength: 8)
                    Text(verbatim: DurationText.words(Double(chosen.upperBound - chosen.lowerBound) / 60))
                        .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                }
                stepper("From", chosen.lowerBound) { step in
                    let next = min(max(chosen.lowerBound + step, picture.start), chosen.upperBound - 60)
                    if next >= picture.start { self.chosen = next...chosen.upperBound }
                }
                stepper("To", chosen.upperBound) { step in
                    let next = max(min(chosen.upperBound + step, picture.end), chosen.lowerBound + 60)
                    if next <= picture.end { self.chosen = chosen.lowerBound...next }
                }
                Text("Set this stretch to").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
            } else {
                Text("Minutes per stage").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 8)], spacing: 8) {
                ForEach(Self.stages, id: \.key) { one in stageButton(one.key, one.stage) }
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func stepper(_ title: LocalizedStringKey, _ at: Int, move: @escaping (Int) -> Void) -> some View {
        Stepper {
            HStack(spacing: 8) {
                Text(title).foregroundStyle(ForgeColor.secondary)
                Text(verbatim: Self.clock(at)).foregroundStyle(ForgeColor.text).monospacedDigit()
            }
            .font(ForgeFont.body)
        } onIncrement: { move(Self.stepSeconds) } onDecrement: { move(-Self.stepSeconds) }
    }

    /// A stage with its minutes in the night as it stands; with a stretch chosen, the button that sets it.
    private func stageButton(_ key: String, _ stage: SleepStage) -> some View {
        Button {
            guard let chosen else { return }
            set(painted.strokes + [Stretch(start: chosen.lowerBound, end: chosen.upperBound, stage: key)])
        } label: {
            HStack(spacing: 8) {
                Circle().fill(StrandPalette.sleepStageColor(stage)).frame(width: 12, height: 12)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: stage.label).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text(verbatim: DurationText.words(minutes(key))).font(ForgeFont.caption)
                        .foregroundStyle(ForgeColor.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(chosen == nil ? Color.clear : ForgeColor.fill,
                        in: RoundedRectangle(cornerRadius: ForgeRadius.control, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(chosen == nil || saving)
    }

    private func minutes(_ key: String) -> Double {
        switch key {
        case "light": return painted.light
        case "deep": return painted.deep
        case "rem": return painted.rem
        default: return painted.wake
        }
    }

    // MARK: Every stretch

    private var list: some View {
        DisclosureGroup(isExpanded: $listed) {
            LazyVStack(spacing: 0) {
                ForEach(painted.stages, id: \.start) { one in
                    let on = chosen == one.start...one.end
                    Button { chosen = one.start...one.end } label: {
                        HStack(spacing: 12) {
                            Circle().fill(StrandPalette.sleepStageColor(Self.stage(one.stage))).frame(width: 12, height: 12)
                            Text(verbatim: Self.stage(one.stage).label).foregroundStyle(ForgeColor.text)
                            Spacer(minLength: 8)
                            Text(verbatim: SleepNightEditing.spanText(start: one.start, end: one.end))
                                .foregroundStyle(ForgeColor.secondary).monospacedDigit()
                            Image(systemName: "checkmark").foregroundStyle(ForgeColor.restInk).opacity(on ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .font(ForgeFont.body)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        } label: {
            Text("All stretches").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).frame(minHeight: 28)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    // MARK: Steps

    private func set(_ strokes: [Stretch]) {
        guard let picture else { return }
        let next = SleepStageEdit.paint(measured: picture.measured, strokes: strokes)
        guard next.strokes != painted.strokes else { return }
        steps.append(painted.strokes)
        painted = next
    }

    private func undo() {
        guard let picture, let last = steps.popLast() else { return }
        painted = SleepStageEdit.paint(measured: picture.measured, strokes: last)
    }

    private func save() {
        saving = true
        let strokes = painted.strokes
        Task {
            problem = await editor.saveStages(edit, stretches: strokes, repo: repo, appModel: appModel)
            saving = false
            if problem == nil { dismiss() }
        }
    }

    private static func clock(_ ts: Int) -> String {
        AppClock.hourMinuteFormatter().string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    private static func stage(_ key: String) -> SleepStage { stages.first { $0.key == key }?.stage ?? .awake }
}
#endif
