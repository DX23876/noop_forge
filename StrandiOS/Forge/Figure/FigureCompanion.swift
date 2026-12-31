#if os(iOS)
import SwiftUI
import StrandCore

/// The figure at a place other than Today's message (`Figure.Spot`): small, in the room its page leaves it. Nobody was chosen, or the
/// letters are at their largest: nothing stands there and no room is kept. It plays once when it is first seen and again after a tap.
///
/// Analysis migration required: no.
struct FigureCompanion: View {
    let spot: Figure.Spot
    var tall: CGFloat = 112
    /// Room over it, kept only while it stands there.
    var above: CGFloat = 0

    @EnvironmentObject private var repo: Repository
    @ObservedObject private var figure = TodayFigure.shared
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scene: Figure.Scene?
    @State private var turn = 0
    @State private var onScreen = false

    /// Its body; raised arms and props reach a little over it.
    private var wide: CGFloat { (tall * 0.42).rounded() }

    var body: some View {
        VStack(spacing: 0) {
            if !typeSize.isAccessibilitySize, let person = figure.person, let picture = scene.map(figure.rests) ?? figure.first(at: spot) {
                FigureStage(person: person, outfit: nil, still: picture,
                            act: scene == nil ? FigureAct(what: .stand) : FigureAct(what: .gesture, turn: turn, scene: scene),
                            moves: figure.moves && onScreen, tall: tall, onDone: { _ in })
                    .frame(width: wide, height: tall)
                    .contentShape(Rectangle())
                    .onTapGesture { play(tapped: true) }
                    .forgeTracksOnScreen($onScreen)
                    .accessibilityHidden(true)
                    .task(id: onScreen) { if onScreen, scene == nil { play(tapped: false) } }
                    .padding(.top, above)
                    .transition(.opacity)
            }
        }
        .task { await figure.readFacts(repo, again: spot == .workout || spot == .medal) }
        .onChange(of: figure.person) { _, _ in scene = nil }
    }

    private func play(tapped: Bool) {
        guard let next = figure.act(at: spot, tapped: tapped) else { return }
        scene = next
        turn += 1
    }
}

/// At the foot of Today on a day whose message is not the figure's: there is never more than one of it on a page.
struct FigureAtPageEnd: View {
    @ObservedObject private var figure = TodayFigure.shared

    var body: some View {
        VStack(spacing: 0) {
            if figure.place == .away { FigureCompanion(spot: .pageEnd, above: 24) }
        }
        .frame(maxWidth: .infinity)
    }
}

/// An empty list's sentence with the figure beside it.
struct FigureBesideEmpty<Words: View>: View {
    var spot: Figure.Spot = .empty
    @ViewBuilder var words: () -> Words

    var body: some View {
        HStack(alignment: .bottom, spacing: 16) {
            words().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            FigureCompanion(spot: spot)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
