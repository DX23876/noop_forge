import StrandAnalytics
import StrandCore
import StrandDesign
import SwiftUI

/// What is still coming in the first weeks (`WhatIsComing`): the page the first-week message on Today opens.
struct ForgeWhatIsComingPage: View {
    @WatchedRepository(.refresh) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @State private var rows: [WhatIsComing.Row] = []
    @State private var scrolledPast = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeSpacing.cardGapTab) {
                ForgeDetailHeader(overline: nil, title: WhatIsComing.title, scrolledPast: $scrolledPast)
                if !rows.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(rows, id: \.item) { row in
                            if row.item != rows.first?.item { Divider() }
                            self.row(row)
                        }
                    }
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                }
                Text(WhatIsComing.footer)
                    .font(ForgeFont.caption)
                    .foregroundStyle(ForgeColor.secondary)
            }
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: .today))
        .forgeDetailBar(title: WhatIsComing.title, showsTitle: scrolledPast)
        .task(id: repo.refreshSeq) { await load() }
    }

    private func load() async {
        rows = WhatIsComing.rows(
            days: repo.days, sleeps: repo.sleeps, ageLessGap: await HealthspanSnapshot.gap(repo: repo),
            hasAgeLess: !(await repo.healthspanSeries(key: DailyAnalysis.healthspanAgeKey, days: nil)).isEmpty,
            hasSex: HealthspanEngine.Sex(profileValue: profile.sex) != nil, now: Date())
    }

    private func row(_ row: WhatIsComing.Row) -> some View {
        let ready = row.progress == .ready
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(WhatIsComing.name(row.item))
                    .font(ForgeFont.bodyStrong)
                    .foregroundStyle(ForgeColor.text)
                Text(WhatIsComing.detail(row.item))
                    .font(ForgeFont.caption)
                    .foregroundStyle(ForgeColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if ready {
                Label(WhatIsComing.status(row.progress), systemImage: "checkmark")
                    .foregroundStyle(ForgeColor.accent)
            } else {
                Text(WhatIsComing.status(row.progress))
                    .foregroundStyle(ForgeColor.text)
                    .multilineTextAlignment(.trailing)
            }
        }
        .font(ForgeFont.rowLabel)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
