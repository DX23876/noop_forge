#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// The record day in full: the card or why there is none, how it comes about, and every attempt, also the ones that did
/// not work out.
struct ForgeRecordDayPage: View {
    @ObservedObject private var model = RecordDayModel.shared
    @WatchedRepository(.refresh, .data(.strength), .data(.workouts), .guidance) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var active: ActiveSessionController

    var body: some View {
        ForgePlainPage(title: AppPages.title(.recordDay), tab: .training, refresh: { await load(force: true) }) {
            if let page = model.page { content(page) } else {
                ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.reloadKeyWithCaches(.strength, .workouts))|\(repo.trainingGuidance?.today ?? "")") { await load(force: false) }
    }

    private func load(force: Bool) async { await model.load(repo: repo, hrMax: profile.hrMax, force: force) }

    private func content(_ page: RecordDayPage) -> some View {
        ForEach(RecordDayPageBlock.allCases, id: \.self) { block($0, page) }
    }

    /// The page's blocks stand in the core for both phones (`RecordDayPageBlock`): no default here, so that none is left out.
    @ViewBuilder private func block(_ block: RecordDayPageBlock, _ page: RecordDayPage) -> some View {
        switch block {
        case .today:
            if let card = page.pageCard {
                ForgeRecordDayCard(card: card, page: page, starting: model.starting, notStarted: model.notStarted, opens: false,
                                   start: { model.start(day: card.day, repo: repo, active: active) }, decline: nil)
                if card.outcome == nil {
                    Text(verbatim: card.care).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                }
            } else if let quiet = page.quiet {
                VStack(alignment: .leading, spacing: 0) {
                    GoalHeroImage(name: "recordPhoto_" + (page.quietPhoto ?? "run_f")).frame(height: 200)
                    Text(verbatim: quiet).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true).padding(16)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 0)
            }
        case .how:
            section(page.whenTitle) {
                Text(verbatim: page.when).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .attempts:
            section(page.listTitle, trailing: page.tally) {
                VStack(alignment: .leading, spacing: 12) {
                    if page.attempts.isEmpty {
                        Text(verbatim: page.listEmpty).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        ForgeGroup {
                            ForEach(Array(page.attempts.enumerated()), id: \.element.id) { n, a in
                                if n > 0 { ForgeRowDivider(inset: 16) }
                                row(a)
                            }
                        }
                        Text(verbatim: page.listNote).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func section<C: View>(_ title: String, trailing: String? = nil, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: title).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let trailing { Text(verbatim: trailing).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary) }
            }
            content()
        }
        .padding(.top, 8)
    }

    private func row(_ a: RecordDayPage.Attempt) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: a.goal).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(verbatim: [a.exercise, a.date].compactMap { $0 }.joined(separator: " · ")).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if let result = a.result { Text(verbatim: result).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text) }
                Text(verbatim: a.word).font(ForgeFont.caption).foregroundStyle(a.outcome == "reached" ? ForgeColor.goodInk : ForgeColor.secondary)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
#endif
