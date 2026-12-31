#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining
import WhoopStore

/// A picture of ways for others: first the question whether the usual start is private, then only what may be seen, on a plain
/// ground without streets. What is left out is decided in the core (`WayBook.shared`, `forSharing`), never here.
struct WayShareFlow: View {
    enum Subject {
        case map(WaysChoice)
        case line([RouteFix], credit: String?, note: String? = nil)
    }

    private enum Phase {
        case reading
        case asks(ShareBook.Question)
        case ready(WayPicture)
        /// Nothing of the line is left to show.
        case nothing
        /// A private place cannot be read, so nothing leaves the phone.
        case blocked
        case failed
    }

    let subject: Subject
    @State private var phase = Phase.reading
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if case .ready(let picture) = phase {
            ForgeShareSheet(fileName: "forge-way", options: [ForgePictureOption(id: "figure", label: picture.option, startsOn: true)],
                            note: note) { on, _ in
                WayPictureView(picture: picture, showsFigure: on.contains("figure"))
            }
        } else {
            NavigationStack {
                ScrollView { before.padding(ForgeSpacing.gutterDetail) }
                    .background(ForgeColor.canvas.ignoresSafeArea())
                    .navigationTitle(Text("Share a picture"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            }
            .task { await read() }
        }
    }

    @ViewBuilder private var before: some View {
        switch phase {
        case .reading: ForgeStateLine(.loading(lines: 4))
        case .asks(let question): PlaceQuestionCard(question: question, onAnswered: again).id("\(question.spot.lat),\(question.spot.lon)")
        case .nothing: ForgeStateLine(.empty(WayText.nothingToShare.words))
        case .blocked:
            VStack(alignment: .leading, spacing: 4) {
                ForgeStateLine(.empty(WayText.refusal(.unreadable).words))
                NavigationLink("Private places", destination: ForgePrivatePlacesPage())
                    .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText).frame(minHeight: 44)
            }
        case .failed: ForgeStateLine(.failed(retry: again))
        case .ready: EmptyView()
        }
    }

    private var note: String {
        let hidden = String(localized: "Start, end and private places are hidden. Streets are left out.")
        guard case .line(_, _, let more?) = subject else { return hidden }
        return "\(hidden) \(more)"
    }

    private func again() { Task { await read() } }

    private func read() async {
        do {
            guard let store = await repo.storeHandle() else { phase = .failed; return }
            if let question = try await ShareBook.placeQuestion(for: asked, store: store, now: WaysClock.now, timeZone: .current) { phase = .asks(question); return }
            switch subject {
            case .map(let choice):
                let page = try await WayBook.page(store: store, families: choice.families, year: choice.year, detailM: 20, forSharing: true, now: WaysClock.now, timeZone: .current)
                phase = page.map.lines.isEmpty ? .nothing : .ready(WayPicture(page.map, choice: choice))
            case .line(let line, let credit, _):
                let shown = try await WayBook.shared(line, store: store, now: WaysClock.now, timeZone: .current)
                phase = shown.isEmpty ? .nothing : .ready(WayPicture(shown, credit: credit))
            }
        } catch WayBook.PlaceRefusal.unreadable {
            phase = .blocked
        } catch {
            phase = .failed
        }
    }

    private var asked: ShareBook.Subject {
        if case .line(let line, _, _) = subject { return .line(line) }
        return .map
    }
}
#endif
