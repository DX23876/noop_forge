#if os(iOS)
import SwiftUI
import StrandDesign

/// One place on a board of bests: its place, what it is, the value and the day, and the workout behind it. Goes into a
/// `ForgeGroup`, with `ForgeRowDivider(inset: 56)` between two.
///
/// Analysis migration required: no.
struct ForgeBoardRow: View {
    /// 1 to 3, or nil for a row without a place.
    var place: Int?
    let title: String
    var detail: String?
    let value: String
    /// The workout it was reached in; without one the row leads nowhere and shows no arrow.
    var workout: ShownWay.Workout?

    var body: some View {
        if let workout {
            // Straight to the page: a board can stand in a sheet, whose stack knows no routes.
            NavigationLink(destination: ForgeWorkoutDetailHost(startTs: workout.startTs, sport: workout.sport)) { row }.buttonStyle(.plain)
        } else {
            row
        }
    }

    private var row: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(verbatim: place.map(String.init) ?? " ").font(ForgeFont.rowLabel).monospacedDigit()
                .foregroundStyle(place == 1 ? ForgeColor.trainingAccent.legibleText : ForgeColor.secondary)
                .frame(minWidth: 28)
                .accessibilityLabel(place.map { Text("Place \($0)") } ?? Text(verbatim: ""))
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                if let detail { Text(verbatim: detail).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text.forgeFigure(value, 19).foregroundStyle(ForgeColor.text)
            if workout != nil {
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
#endif
