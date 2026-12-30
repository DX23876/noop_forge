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
            await YearSportReader.seen(read.newIds, repo: repo)
        } catch {
            if !Task.isCancelled { failed = medals == nil }
        }
    }

    private func area(_ a: MedalCollection.Area) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: a.title).themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8, alignment: .top)], spacing: 16) {
                ForEach(a.series) { s in
                    Button { open = s } label: { tile(s) }.buttonStyle(.plain)
                }
            }
            .forgeCard()
        }
    }

    private func tile(_ s: MedalCollection.Series) -> some View {
        VStack(spacing: 4) {
            if let step = s.steps.first ?? s.ahead {
                MedalFace(series: s, step: step).frame(maxWidth: 104).aspectRatio(1, contentMode: .fit)
                    .saturation(s.steps.isEmpty ? 0 : 1).opacity(s.steps.isEmpty ? 0.4 : 1)
            }
            Text(verbatim: s.title).font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.text)
            if s.steps.first?.isNew == true {
                Text("New").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.trainingAccent.legibleText)
            } else {
                Text(verbatim: s.steps.isEmpty ? s.next ?? "" : s.have).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(verbatim: s.line))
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
                            HStack(alignment: .top, spacing: 8) { ForEach(medals.near) { near($0) } }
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

    private func near(_ s: MedalCollection.Series) -> some View {
        VStack(spacing: 6) {
            if let ahead = s.ahead { MedalFace(series: s, step: ahead).frame(maxWidth: 88) }
            Text(verbatim: s.title).font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.text)
            ProgressView(value: min(max(s.share, 0), 1)).tint(ForgeColor.trainingAccent).frame(maxWidth: 80).accessibilityHidden(true)
            Text(verbatim: s.have).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// The front of a medal: the rendered frame, with symbol, number and unit written on it.
struct MedalFace: View {
    let series: MedalCollection.Series
    let step: MedalCollection.Step

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            Image("medal_\(series.area)_\(step.stage)").resizable().scaledToFit()
                .overlay {
                    VStack(spacing: 0) {
                        Image(systemName: Self.symbol(series.id)).font(.system(size: w * 0.13, weight: .semibold))
                        Text(verbatim: step.figure).font(ForgeFont.rounded(w * 0.2, .heavy)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.4)
                        if let unit = step.unit { Text(verbatim: unit).font(ForgeFont.rounded(w * 0.085, .bold)).opacity(0.8) }
                    }
                    .foregroundStyle(ForgeColor.onDarkPhoto)
                    .frame(width: w * (step.stage == 5 ? 0.42 : 0.5))
                }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: [step.figure, step.unit].compactMap { $0 }.joined(separator: " ")))
    }

    static func symbol(_ id: String) -> String {
        switch id {
        case "strengthWorkouts": return "dumbbell.fill"
        case "workingSets": return "square.stack.3d.up.fill"
        case "liftedWeight": return "scalemass.fill"
        case "exercises": return "list.bullet"
        case "bestLifts": return "arrow.up.right"
        case "strengthWeeks", "activeWeeks": return "calendar.badge.checkmark"
        case "longSessions": return "hourglass"
        case "runs", "runDistance", "runs5", "runs10", "runsHalf", "runsMarathon": return "figure.run"
        case "rideDistance": return "figure.outdoor.cycle"
        case "swimDistance": return "figure.pool.swim"
        case "hikes": return "figure.hiking"
        case "climb": return "mountain.2.fill"
        case "enduranceHours": return "stopwatch.fill"
        case "workouts": return "figure.mixed.cardio"
        case "activeDays": return "calendar"
        case "bestStepDay": return "trophy.fill"
        case "weekGoals": return "checkmark.seal.fill"
        case "steps", "stepDays": return "shoeprints.fill"
        case "walkDistance": return "figure.walk"
        case "sports": return "sportscourt.fill"
        case "mobility": return "figure.flexibility"
        case "nights": return "moon.fill"
        case "fullNights": return "moon.stars.fill"
        case "fullWeeks": return "bed.double.fill"
        case "fullMonths": return "moon.zzz.fill"
        case "restWeeks": return "cup.and.saucer.fill"
        case "foodWeeks": return "calendar"
        case "variedWeeks": return "basket.fill"
        case "trainingYears": return "laurel.leading"
        case "midsummer": return "sun.max.fill"
        case "leapDay": return "hare.fill"
        case "chargedDays": return "bolt.heart.fill"
        case "restTaken": return "leaf.fill"
        case "comebacks": return "arrow.uturn.up"
        case "foodDays": return "fork.knife"
        case "fullFoodDays": return "checkmark.circle.fill"
        case "differentFoods": return "carrot.fill"
        case "plannedMeals": return "list.clipboard.fill"
        case "goals": return "flag.fill"
        case "balancedWeeks": return "circle.lefthalf.filled"
        case "allRoundWeeks": return "circle.hexagongrid.fill"
        default: return "sparkles"
        }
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
    @State private var drag = 0.0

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
                        Text(verbatim: step.rarity).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                    }
                    Text(verbatim: series.line).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    progress
                    if earned { steps }
                }
                .padding(20)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(Text(verbatim: series.title)).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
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
            .onChanged { drag = $0.translation.width * 0.8 }
            .onEnded { value in
                // It comes to rest on the side the push carries it to.
                let to = ((rest + value.predictedEndTranslation.width * 0.8) / 180).rounded() * 180
                rest += drag
                drag = 0
                withAnimation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.25)) { rest = to }
            })
        .onTapGesture { withAnimation(reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.25)) { rest += 180 } }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(Text("Turns the medal around"))
    }

    private func back(_ step: MedalCollection.Step) -> some View {
        Image("medal_\(series.area)_\(step.stage)_back").resizable().scaledToFit()
            .overlay {
                VStack(spacing: 2) {
                    Text(verbatim: series.title).font(ForgeFont.calloutStrong)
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
            if series.next != nil { ProgressView(value: min(max(series.share, 0), 1)).tint(ForgeColor.trainingAccent).accessibilityHidden(true) }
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
}
#endif
