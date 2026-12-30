#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// The best time over every distance of a sport; a tap shows the first three with their workouts.
struct SpeedBestsSection: View {
    let bests: RouteBook.Bests?
    @State private var open: Double?

    var body: some View {
        ForgeSectionTitle(title: "Best times")
        if let bests {
            if bests.boards.isEmpty {
                FigureBesideEmpty { ForgeStateLine(.empty(RouteText.noBests.words)) }.forgeCard(radius: ForgeRadius.card, padding: 16)
            } else {
                ForgeGroup {
                    ForEach(bests.boards, id: \.distanceM) { board in
                        if board.distanceM != bests.boards.first?.distanceM { ForgeRowDivider(inset: 16) }
                        head(board)
                        if open == board.distanceM {
                            ForEach(board.places, id: \.sessionId) { place in
                                ForgeBoardRow(place: place.place, title: StudioDateText.dayOfMonth(place.day), value: RunningText.clock(place.seconds),
                                              workout: ShownWay.Workout(sessionId: place.sessionId))
                            }
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                if !bests.boards.isEmpty { Text(verbatim: RouteText.method.words) }
                if let without = RouteText.withoutTimes(bests.withoutTimes) { Text(verbatim: without.words) }
            }
            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        } else {
            ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    @ViewBuilder private func head(_ board: BestTimes.Board) -> some View {
        if let best = board.places.first {
            Button { withAnimation(.snappy) { open = open == board.distanceM ? nil : board.distanceM } } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: RouteText.distance(board.distanceM).words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                        Text(verbatim: StudioDateText.dayOfMonth(best.day)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                    Spacer(minLength: 8)
                    Text.forgeFigure(RunningText.clock(best.seconds), 19).foregroundStyle(ForgeColor.text)
                    Image(systemName: open == board.distanceM ? "chevron.up" : "chevron.down").font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
                }
                .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityValue(open == board.distanceM ? Text("Expanded") : Text("Collapsed"))
        }
    }
}

/// The stretches the wearer named and the ways they use often.
struct StretchesSection: View {
    @FollowsSettings private var followed
    let stretches: RouteBook.Stretches?
    let onChange: () -> Void

    var body: some View {
        ForgeSectionTitle(title: "Parts of your routes")
        if let stretches {
            let all = stretches.named + stretches.found
            if all.isEmpty {
                ForgeStateLine(.empty(RouteText.noStretches.words)).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else {
                ForgeGroup {
                    ForEach(all, id: \.stretch.id) { history in
                        if history.stretch.id != all.first?.stretch.id { ForgeRowDivider(inset: 76) }
                        NavigationLink(destination: StretchPage(history: history, onChange: onChange)) { row(history) }.buttonStyle(.plain)
                    }
                }
            }
        } else {
            ForgeStateLine(.loading(lines: 3)).forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    private func row(_ h: StretchHistory) -> some View {
        HStack(spacing: 12) {
            WayShape(line: h.stretch.line).frame(width: 48, height: 48).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: h.stretch.name ?? RouteText.foundName.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(verbatim: RaceUnits.distance(h.stretch.meters)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                Text(verbatim: RouteText.passes(h.rows.count).words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if let best = h.rows.map(\.seconds).min() { Text.forgeFigure(RunningText.clock(best), 19).foregroundStyle(ForgeColor.text) }
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 64).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
#endif
