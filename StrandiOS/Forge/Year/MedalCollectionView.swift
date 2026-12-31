#if os(iOS)
import SwiftUI
import StrandDesign

/// The growing medals on Achievements (`MedalSeries`): one per thing that adds up, by area, in the look of the highest step reached.
/// A tap opens the medal: it turns under the finger, and every step so far stands below it. Android draws the same (`MedalCollection` in Kotlin).
///
/// Analysis migration required: no.
struct MedalCollectionView: View {
    @WatchedRepository(.data(.workouts), .data(.strength)) private var repo: Repository
    @State private var medals: MedalCollection?
    @State private var failed = false
    @State private var attempt = 0
    @State private var open: MedalCollection.Series?
    @Environment(\.horizontalSizeClass) private var wide

    private struct Key: Equatable { let attempt: Int, data: Repository.DataReloadKey }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let medals {
                ForEach(medals.areas) { area($0) }
            } else if failed {
                ForgeStateLine(.failed { attempt += 1 }).forgeCard()
            } else {
                ForgeStateLine(.loading(lines: 3)).forgeCard()
            }
        }
        .task(id: Key(attempt: attempt, data: repo.reloadKey(.workouts, .strength))) { await load() }
        .sheet(item: $open) { MedalSheet(series: $0) }
    }

    private func load() async {
        do {
            let read = try await YearSportReader.collection(repo)
            guard !Task.isCancelled else { return }
            failed = read == nil && medals == nil
            guard let read else { return }
            medals = read
            // They stay marked as new for as long as this page is open.
            await YearSportReader.seen(read.seenIds, repo: repo)
        } catch {
            if !Task.isCancelled { failed = medals == nil }
        }
    }

    private func area(_ a: MedalCollection.Area) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: a.title).themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 20) {
                ForEach(rows(a.series), id: \.first?.id) { line in
                    MedalRow(series: line, columns: columns) { s in
                        Button { open = s } label: { tile(s, in: line) }.buttonStyle(.plain)
                    }
                }
            }
            .forgeCard()
        }
    }

    private var columns: Int { wide == .regular ? 6 : 3 }

    private func rows(_ series: [MedalCollection.Series]) -> [[MedalCollection.Series]] {
        stride(from: 0, to: series.count, by: columns).map { Array(series[$0..<min($0 + columns, series.count)]) }
    }

    private func tile(_ s: MedalCollection.Series, in line: [MedalCollection.Series]) -> some View {
        VStack(spacing: 4) {
            if let step = s.steps.first ?? s.ahead {
                MedalFace(series: s, step: step).frame(maxWidth: 104).fixedSize(horizontal: false, vertical: true)
                    .saturation(s.steps.isEmpty ? 0 : 1).opacity(s.steps.isEmpty ? 0.4 : 1)
            }
            MedalWords(series: s, line: line)
            if s.steps.first?.isNew == true {
                Text("New").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.trainingAccent.legibleText)
            } else {
                Text(verbatim: s.steps.isEmpty ? s.next ?? "" : s.have).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(verbatim: s.line))
    }
}

/// Medals side by side, all as tall as the tallest: names of one and of two lines leave the lines below them level.
private struct MedalRow<Tile: View>: View {
    let series: [MedalCollection.Series]
    let columns: Int
    @ViewBuilder let tile: (MedalCollection.Series) -> Tile

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(series) { tile($0) }
            ForEach(series.count..<max(columns, series.count), id: \.self) { _ in
                Color.clear.frame(maxWidth: .infinity, maxHeight: 0).accessibilityHidden(true)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// The medal's name and what it counts. A name is given the height of the tallest one in its row, so that the lines under it stand level;
/// the whole takes the height left over in its row.
private struct MedalWords: View {
    let series: MedalCollection.Series
    let line: [MedalCollection.Series]

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                ForEach(line) { Text(verbatim: $0.name).hidden() }
                Text(verbatim: series.name).foregroundStyle(ForgeColor.text)
            }
            .font(ForgeFont.captionStrong)
            Text(verbatim: series.title).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// The next three medals on My goals: how far each is, and the way to all of them. Nothing at all before the first training.
///
/// Analysis migration required: no.
struct MedalsWithinReach: View {
    @WatchedRepository(.data(.workouts), .data(.strength)) private var repo: Repository
    @State private var medals: MedalCollection?

    var body: some View {
        // Always there, however small: an empty view would never start the reading.
        VStack(alignment: .leading, spacing: 8) {
            if let medals {
                Text("Next medals").themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                    .accessibilityAddTraits(.isHeader)
                NavigationLink(value: GoalsRoute.badges) {
                    VStack(spacing: 14) {
                        if !medals.near.isEmpty {
                            MedalRow(series: medals.near, columns: medals.near.count) { near($0, in: medals.near) }
                        }
                        HStack(spacing: 8) {
                            Text("All medals").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            Spacer(minLength: 0)
                            if !medals.newIds.isEmpty {
                                Text("\(medals.newIds.count) new").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                            }
                            Image(systemName: "chevron.right").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.tertiary)
                                .accessibilityHidden(true)
                        }
                    }
                    .forgeCard()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, medals == nil ? 0 : 12)
        .task(id: repo.reloadKey(.workouts, .strength)) {
            guard let read = try? await YearSportReader.collection(repo), !Task.isCancelled else { return }
            medals = read
        }
    }

    private func near(_ s: MedalCollection.Series, in line: [MedalCollection.Series]) -> some View {
        VStack(spacing: 6) {
            if let ahead = s.ahead { MedalFace(series: s, step: ahead).frame(maxWidth: 88).fixedSize(horizontal: false, vertical: true) }
            MedalWords(series: s, line: line)
            MedalBar(share: s.share, colours: s.colours, height: 8).frame(maxWidth: 80).accessibilityHidden(true)
            Text(verbatim: s.progress).font(ForgeFont.caption).foregroundStyle(ForgeColor.text).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .combine)
    }
}

/// The front of a medal: the rendered frame, in its glass the medal's own drawing with the number on it.
struct MedalFace: View {
    let series: MedalCollection.Series
    let step: MedalCollection.Step

    var body: some View {
        GeometryReader { g in
            let glass = g.size.width * step.glass
            Image("medal_\(series.frame)_\(step.stage)").resizable().scaledToFit()
                .overlay { Image(series.picture + "_glass").resizable().scaledToFit().frame(width: glass, height: glass) }
                .overlay {
                    VStack(spacing: 0) {
                        Text(verbatim: step.figure).font(ForgeFont.rounded(glass * 0.27, .heavy)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.4)
                        if let unit = step.unit { Text(verbatim: unit).font(ForgeFont.rounded(glass * 0.12, .bold)).opacity(0.85) }
                    }
                    .foregroundStyle(ForgeColor.onDarkPhoto)
                    .frame(width: glass * 0.62)
                    .offset(y: glass * (step.unit == nil ? 0.21 : 0.2))
                }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: [step.figure, step.unit].compactMap { $0 }.joined(separator: " ")))
    }
}

/// The medal's drawing large, behind the open medal; it runs out into the page below.
private struct MedalBackdrop: View {
    let picture: String

    var body: some View {
        Image(picture).resizable().scaledToFit().frame(maxWidth: .infinity)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            .accessibilityHidden(true)
    }
}

/// One medal large: it turns under the finger, its back carries the name and the day.
private struct MedalSheet: View {
    let series: MedalCollection.Series
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: MedalCollection.Step?
    /// The angle it rests at, and what the finger adds.
    @State private var rest = 0.0
    /// Goes back to nothing by itself, also when the system takes the finger away (a call, the notifications).
    @GestureState private var drag = 0.0
    /// Whether the medal is scrolled away: then the bar carries the name, so no text runs behind "Done".
    @State private var heroGone = false

    private var step: MedalCollection.Step? { shown ?? series.steps.first ?? series.ahead }
    private var earned: Bool { !series.steps.isEmpty }
    private var angle: Double { rest + drag }
    private var showsBack: Bool { cos(angle * .pi / 180) < 0 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let step {
                        medal(step)
                            // In the free corner beside the round medal, and only where there is something to cheer.
                            .frame(maxWidth: .infinity)
                            .overlay(alignment: .bottomTrailing) { if earned { FigureCompanion(spot: .medal) } }
                            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < -40 } action: { gone in
                                withAnimation(.easeOut(duration: 0.2)) { heroGone = gone }
                            }
                    }
                    VStack(spacing: 4) {
                        Text(verbatim: series.name).font(ForgeFont.largeTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                        if let step { Text(verbatim: step.rarity).font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.secondary).padding(.bottom, 8) }
                        Text(verbatim: series.title).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                        Text(verbatim: series.line).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    }
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    progress
                    if earned { steps }
                    if !series.moments.isEmpty { moments }
                }
                .padding(20).padding(.top, 150)
                .background(alignment: .top) { MedalBackdrop(picture: series.picture).padding(.top, -100) }
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(Text(verbatim: "")).navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(heroGone ? .visible : .hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(verbatim: heroGone ? series.name : "").font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                        .accessibilityHidden(true)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.tint(ForgeColor.onDarkPhoto) }
            }
        }
        // The drawings are dark in both appearances.
        .environment(\.colorScheme, .dark)
        .onAppear {
            guard earned, !reduceMotion else { return }
            rest = -360
            withAnimation(.spring(duration: 1.4, bounce: 0.2)) { rest = 0 }
        }
    }

    private func medal(_ step: MedalCollection.Step) -> some View {
        ZStack {
            MedalFace(series: series, step: step).opacity(showsBack ? 0 : 1)
            back(step).rotation3DEffect(.degrees(180), axis: (0, 1, 0)).opacity(showsBack ? 1 : 0)
        }
        .frame(width: 280, height: 280)
        .rotation3DEffect(.degrees(angle), axis: (0, 1, 0), perspective: 0.5)
        .saturation(earned ? 1 : 0).opacity(earned ? 1 : 0.45)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 12)
            .updating($drag) { value, state, _ in state = value.translation.width * 0.8 }
            .onEnded { value in
                // It comes to rest on the side the push carries it to.
                let to = ((rest + value.predictedEndTranslation.width * 0.8) / 180).rounded() * 180
                rest += value.translation.width * 0.8
                withAnimation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.25)) { rest = to }
            })
        .onTapGesture { withAnimation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.25)) { rest += 180 } }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Turns the medal around"))
    }

    private func back(_ step: MedalCollection.Step) -> some View {
        Image("medal_\(series.frame)_\(step.stage)_back").resizable().scaledToFit()
            .overlay {
                VStack(spacing: 2) {
                    Text(verbatim: series.name).font(ForgeFont.calloutStrong)
                    Text(verbatim: step.day).font(ForgeFont.caption).opacity(0.8)
                }
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
                .foregroundStyle(ForgeColor.onDarkPhoto)
                .frame(width: 124)
                .offset(y: 34)
            }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text.forgeFigure(series.have, 22).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 12)
                if let next = series.next { Text(verbatim: next).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            if let ahead = series.ahead {
                MedalBar(share: series.share, colours: series.colours, height: 20, runs: true)
                    .padding(.trailing, 34)
                    .overlay(alignment: .trailing) {
                        // The medal it leads to gains its colour with the way there.
                        MedalFace(series: series, step: ahead).frame(width: 64, height: 64).saturation(0.15 + 0.85 * series.share)
                            .shadow(color: .black.opacity(0.5), radius: 6, y: 2) // theme-ok: a shadow
                    }
                    .frame(height: 64)
                    .accessibilityHidden(true)
            }
        }
        .forgeCard()
        .accessibilityElement(children: .combine)
    }

    /// Every step so far; a tap shows that medal above.
    private var steps: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 8, alignment: .top)], spacing: 14) {
            ForEach(series.steps) { step in
                Button { shown = step } label: {
                    VStack(spacing: 2) {
                        MedalFace(series: series, step: step).frame(maxWidth: 76)
                        Text(verbatim: step.day).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
        .forgeCard()
    }

    /// The bests and goals it was earned with, each with its day.
    private var moments: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What stands behind it").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 12) {
                ForEach(series.moments) { m in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: m.title).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                            Text(verbatim: m.detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let value = m.value { Text(verbatim: value).font(ForgeFont.calloutStrong).monospacedDigit().foregroundStyle(ForgeColor.text) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard()
    }
}
#endif
