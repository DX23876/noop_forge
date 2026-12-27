#if os(iOS)
import SwiftUI
import StrandDesign

/// The medals on Achievements (`Medals`): for a best, for a reached goal, for weeks with training. What comes next stands under
/// what is there, as a count and never with a date. Android draws the same (`MedalShelves` in Kotlin).
///
/// Analysis migration required: no.
struct MedalShelvesView: View {
    @WatchedRepository(.data(.workouts), .data(.strength)) private var repo: Repository
    @State private var shelf: MedalShelf?
    @State private var failed = false
    @State private var attempt = 0
    @State private var open: Set<String> = []
    @Environment(\.dynamicTypeSize) private var typeSize
    private static let few = 4

    private struct Key: Equatable { let attempt: Int, data: Repository.DataReloadKey }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let shelf {
                if let newest = shelf.newest { head(shelf, newest) }
                ForEach(shelf.shelves) { section($0) }
            } else if failed {
                ForgeStateLine(.failed { attempt += 1 }).forgeCard()
            } else {
                ForgeStateLine(.loading(lines: 3)).forgeCard()
            }
        }
        .task(id: Key(attempt: attempt, data: repo.reloadKey(.workouts, .strength))) { await load() }
    }

    private func load() async {
        if YearSportReader.demo == "medals-loading" { return }
        do {
            let read = try await YearSportReader.shelf(repo)
            guard !Task.isCancelled else { return }
            failed = read == nil && shelf == nil
            guard let read else { return }
            shelf = read
            // They stay marked as new for as long as this page is open.
            await YearSportReader.seen(read.newIds, repo: repo)
        } catch {
            if !Task.isCancelled { failed = shelf == nil }
        }
    }

    private func head(_ shelf: MedalShelf, _ newest: MedalShelf.Entry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: shelf.countText).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
            Text(verbatim: newest.title).font(ForgeFont.roundedText(.title2, .bold)).foregroundStyle(ForgeColor.onDarkPhoto)
            if let value = newest.value {
                Text.figure(value, font: ForgeFont.figure(34), unitFont: ForgeFont.unit(figure: 34), unitColor: ForgeColor.onDarkPhotoSecondary)
                    .foregroundStyle(ForgeColor.onDarkPhoto)
            }
            Text(verbatim: newest.detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 220, alignment: .leading)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 210, alignment: .bottomLeading)
        .background { YearSportPhoto(name: shelf.photo) }
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func section(_ s: MedalShelf.Shelf) -> some View {
        let shown = open.contains(s.id) ? s.medals : Array(s.medals.prefix(Self.few))
        return VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: s.title).themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                .accessibilityAddTraits(.isHeader)
            ForgeGroup {
                if s.medals.isEmpty {
                    Text(verbatim: s.empty).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                }
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, medal in
                    if index > 0 { ForgeRowDivider(inset: 16) }
                    row(medal)
                }
                if s.medals.count > Self.few {
                    ForgeRowDivider(inset: 16)
                    Button { if open.contains(s.id) { open.remove(s.id) } else { open.insert(s.id) } } label: {
                        Text(verbatim: open.contains(s.id) ? String(localized: "Show less") : String(localized: "Show all \(s.medals.count)"))
                            .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).padding(.horizontal, 16).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                ForEach(s.ahead) { next in
                    ForgeRowDivider(inset: 16)
                    ahead(next)
                }
            }
        }
    }

    private func row(_ medal: MedalShelf.Entry) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                words(medal)
                Spacer(minLength: 0)
                value(medal)
            }
            VStack(alignment: .leading, spacing: 4) {
                words(medal)
                value(medal)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(verbatim: medal.line))
    }

    private func words(_ medal: MedalShelf.Entry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: medal.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
            Text(verbatim: medal.detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            if medal.isNew { Text("New").font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.trainingAccent.legibleText) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func value(_ medal: MedalShelf.Entry) -> some View {
        if let value = medal.value { Text.forgeFigure(value, 22).foregroundStyle(ForgeColor.text).lineLimit(1) }
    }

    private func ahead(_ next: MedalShelf.Next) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: next.title).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(verbatim: next.progress).font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            }
            ProgressView(value: Double(min(next.have, next.need)), total: Double(max(next.need, 1))).tint(ForgeColor.trainingAccent)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
#endif
