#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// How a workout's way went: the whole against even effort, what stands out, and behind one tap every section. Nothing on a way without hills.
///
/// Analysis migration required: no.
struct WayAfterCard: View {
    let review: RouteReview

    var body: some View {
        if review.sections.count > 1 {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: WayAfterText.title.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                ForEach(WayAfterText.findings(review), id: \.id) { finding in
                    Text(verbatim: finding.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                }
                if let sum = WayAfterText.sum(review) {
                    Text(verbatim: sum.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                }
                NavigationLink(destination: WayAfterPage(review: review)) {
                    HStack(spacing: 8) {
                        Text(verbatim: WayPaceText.all.words).font(ForgeFont.rowLabel)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).accessibilityHidden(true)
                    }
                    .foregroundStyle(ForgeColor.text).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard()
        }
    }
}

/// Every section with the time it took and the difference to even effort.
private struct WayAfterPage: View {
    let review: RouteReview
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed

    var body: some View {
        ForgePlainPage(title: WayAfterText.title.words, tab: .training) {
            if review.usualSeconds != nil {
                Text(verbatim: WayAfterText.method.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ForgeGroup {
                ForEach(review.sections) { s in
                    if s.id != review.sections.first?.id { ForgeRowDivider(inset: 16) }
                    row(s)
                }
            }
        }
    }

    private func row(_ s: RouteReview.Section) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) { what(s.section); Spacer(minLength: 8); how(s, alignment: .trailing) }
            VStack(alignment: .leading, spacing: 4) { what(s.section); how(s, alignment: .leading) }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func what(_ s: RoutePacing.Section) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: WayPaceText.kind(s.kind).words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
            Text("\(RaceUnits.distance(s.startM)) to \(RaceUnits.distance(s.endM))").font(ForgeFont.body).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            if let slope = WayPaceText.slope(s) {
                Text(verbatim: "\(RaceUnits.height(abs(s.changeM))), \(slope.words)").font(ForgeFont.body).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            }
        }
    }

    private func how(_ s: RouteReview.Section, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(verbatim: RaceUnits.clock(s.seconds)).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text)
            if let d = s.difference { Text(verbatim: RaceUnits.difference(d)).font(ForgeFont.body).monospacedDigit().foregroundStyle(ForgeColor.secondary) }
        }
    }
}
#endif
