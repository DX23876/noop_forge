#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// How the way goes: its heights, how many climbs, and behind one tap every section with its pace. Without heights there is only the sentence
/// that says so.
///
/// Analysis migration required: no.
struct WayPaceCard: View {
    let pacing: RoutePacing
    let family: PlannedDay.Family?
    let title: String
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed

    var body: some View {
        if pacing.reliefM != nil {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: WayPaceText.title.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                WayProfileView(pacing: pacing, spoken: summary)
                Text(verbatim: summary).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                Text(verbatim: WayPaceText.steepness.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                if pacing.sections.count > 1 {
                    NavigationLink(destination: WaySectionsPage(pacing: pacing, family: family, title: title)) {
                        HStack(spacing: 8) {
                            Text(verbatim: WayPaceText.all.words).font(ForgeFont.rowLabel)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).accessibilityHidden(true)
                        }
                        .foregroundStyle(ForgeColor.text).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard()
        } else {
            Text(verbatim: WayPaceText.noHeights.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var summary: String {
        [WayPaceText.climbs(pacing)?.words, pacing.reliefM.map { String(localized: "The highest place lies \(RaceUnits.height($0)) above the lowest.") }]
            .compactMap { $0 }.joined(separator: " ")
    }
}

/// Every section of a way in order: what it is, how long and how steep, the pace for it and when it ends.
struct WaySectionsPage: View {
    let pacing: RoutePacing
    let family: PlannedDay.Family?
    let title: String
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed

    var body: some View {
        ForgePlainPage(title: WayPaceText.all.words, tab: .training) {
            Text(verbatim: pacing.seconds == nil ? RoutePlanText.paceUnknown.words : WayPaceText.method.words)
                .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            WayProfileView(pacing: pacing, spoken: String(localized: "Height profile of \(title)"))
            ForgeGroup {
                ForEach(pacing.sections) { s in
                    if s.id != pacing.sections.first?.id { ForgeRowDivider(inset: 16) }
                    row(s)
                }
            }
        }
    }

    private func row(_ s: RoutePacing.Section) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) { what(s); Spacer(minLength: 8); how(s, alignment: .trailing) }
            VStack(alignment: .leading, spacing: 4) { what(s); how(s, alignment: .leading) }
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
            if s.walk { Text(verbatim: WayPaceText.walk.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
        }
    }

    private func how(_ s: RoutePacing.Section, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            if let pace = s.secondsPerKm, let seconds = s.seconds, seconds > 0 {
                Text(verbatim: family == .cycling ? RaceUnits.speed(s.lengthM / seconds) : RaceUnits.pace(pace)).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text)
            }
            if let end = s.endS {
                Text("After \(DurationText.words(end / 60))").font(ForgeFont.body).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            }
        }
    }
}
#endif
