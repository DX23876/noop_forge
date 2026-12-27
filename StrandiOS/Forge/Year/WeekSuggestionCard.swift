#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// One suggestion for the week on My goals (`Quests`): a little more than this wearer's usual week, taken or left. Leaving it
/// costs nothing and is not mentioned again; the line to take that back stands only until the page is left.
///
/// Analysis migration required: no.
struct WeekSuggestionCard: View {
    @WatchedRepository(.data(.workouts), .data(.strength), .guidance) private var repo: Repository
    @State private var card: WeekSuggestion?
    /// The suggestion just left, for "Undo".
    @State private var left: String?
    @State private var busy = false
    @State private var failed = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Always there, however small: an empty view would never start the reading.
        VStack(alignment: .leading, spacing: 0) {
            if let card {
                VStack(alignment: .leading, spacing: 0) {
                    if card.state == .offer { photo(card) }
                    content(card).padding(ForgeSpacing.cardPadding)
                }
                .forgeCard(padding: 0)
                .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
            } else if let left {
                HStack(spacing: 12) {
                    Text("No suggestion this week").font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    Spacer(minLength: 0)
                    link(String(localized: "Undo")) { answer(nil, left) }
                }
                .padding(.horizontal, 4)
            }
        }
        .task(id: repo.reloadKey(.workouts, .strength)) {
            guard PageReady.weekSuggestion, let read = try? await YearSportReader.suggestion(repo), !Task.isCancelled else { return }
            card = read
        }
    }

    private func photo(_ card: WeekSuggestion) -> some View {
        Text(verbatim: card.title).font(ForgeFont.roundedText(.title3, .bold)).foregroundStyle(ForgeColor.onDarkPhoto)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 200, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .bottomLeading)
            .background { YearSportPhoto(name: card.photo) }
            .clipped()
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func content(_ card: WeekSuggestion) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if card.state != .offer {
                Text(verbatim: card.title).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            }
            ForEach(card.quests) { quest(card, $0) }
            if card.state == .learning, let text = card.text {
                ForgeStateLine(.tooLittle(text, have: card.have, need: card.need))
            } else if let text = card.text {
                Text(verbatim: text).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if card.state == .offer, let first = card.quests.first {
                ForgeCardButtons(first: String(localized: "Take it"), second: String(localized: "Not this week"), busy: busy,
                                 onFirst: { answer(.accepted, first.id) }, onSecond: { answer(.dismissed, first.id) })
            }
            if failed {
                Text("That could not be saved. Nothing was changed.").font(ForgeFont.caption).foregroundStyle(ForgeColor.destructive.legibleText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func quest(_ card: WeekSuggestion, _ quest: WeekSuggestion.Quest) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: quest.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text.forgeFigure(quest.value, 26).foregroundStyle(ForgeColor.text)
                Text(verbatim: quest.usual).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                if let soFar = quest.soFar { Text(verbatim: soFar).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if card.state == .taken {
                ProgressView(value: quest.share).tint(ForgeColor.trainingAccent).accessibilityHidden(true)
                if quest.done {
                    Label("Done", systemImage: "checkmark").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                } else {
                    link(String(localized: "Not this week")) { answer(.dismissed, quest.id) }
                }
            }
        }
    }

    private func link(_ label: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(verbatim: label).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(busy)
    }

    private func answer(_ choice: Quests.Choice?, _ kind: String) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let next = try await YearSportReader.answer(choice, kind: kind, repo: repo)
                withAnimation(.easeOut(duration: 0.2)) { (card, left, failed) = (next, choice == .dismissed ? kind : nil, false) }
            } catch { failed = true }
        }
    }
}
#endif
