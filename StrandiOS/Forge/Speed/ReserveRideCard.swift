#if os(iOS)
import Observation
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// What was left in the tank over a ride with a power meter (`ReserveBook`). Nothing at all without measured power; with power but too
/// few hard rides it says what is missing.
///
/// Analysis migration required: no.
struct ReserveRideCard: View {
    let row: WorkoutRow
    @State private var read = ReserveRideRead()
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var wearer: ProfileStore

    var body: some View {
        // A view that draws nothing runs no `.task`, so the question is asked here, once per ride.
        let _ = read.request(row, repo, maxHeartRate: Double(wearer.hrMax))
        switch read.shown {
        case nil: EmptyView()
        case .notEnough(let missing):
            card(ReserveText.notEnough) { quiet(missing) }
        case .ride(let course):
            card(ReserveText.title) {
                Text(verbatim: String(localized: "Lowest point: \(ReserveText.left(course.lowest).words)")).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                chart(course)
                ForEach(course.efforts, id: \.startTs) { effort in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: Self.time(Double(effort.startTs))).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.text)
                        quiet(ReserveText.effort(effort))
                    }
                    .accessibilityElement(children: .combine)
                }
                if course.tooLow { quiet(ReserveText.tooLow) }
                Text(verbatim: ReserveText.explain.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                Text(verbatim: ReserveText.about.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func card(_ title: CatalogPhrase, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: title.words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func quiet(_ phrase: CatalogPhrase) -> some View {
        Text(verbatim: phrase.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }

    /// A value a second is more than a phone's width: the lowest of each step stays, so no dip is lost.
    private func chart(_ course: EffortReserve.Course) -> some View {
        let step = max(1, course.left.count / 240)
        let points = stride(from: 0, to: course.left.count, by: step).map { i in
            TrendPoint(date: Date(timeIntervalSince1970: Double(course.firstTs + i)), value: (course.left[i..<min(i + step, course.left.count)].min() ?? 0) * 100)
        }
        return TrendChart(points: points, gradient: Gradient(colors: [ForgeColor.trainingAccent.opacity(0.35), ForgeColor.trainingAccent]), valueRange: 0...100,
                          height: 140, valueFormat: Self.percent, dateFormat: { $0.formatted(date: .omitted, time: .shortened) },
                          accessibilityLabel: ReserveText.title.words, yDomain: 0...100, yAxisLabel: Self.percent)
    }

    private static func percent(_ v: Double) -> String { (v / 100).formatted(.percent.precision(.fractionLength(0))) }
    private static func time(_ ts: Double) -> String { Date(timeIntervalSince1970: ts).formatted(date: .omitted, time: .shortened) }
}

@MainActor
@Observable
private final class ReserveRideRead {
    enum Shown { case ride(EffortReserve.Course), notEnough(CatalogPhrase) }
    private(set) var shown: Shown?
    @ObservationIgnored private var asked: String?

    func request(_ row: WorkoutRow, _ repo: Repository, maxHeartRate: Double) {
        let id = "\(row.startTs)|\(row.sport)"
        guard id != asked else { return }
        asked = id
        Task {
            guard SessionMeasures.family(sport: row.sport) == .cycling, let store = await repo.storeHandle(),
                  let key = await SessionMeasures.key(startTs: row.startTs, sport: row.sport, store: store) else { return }
            let result = await ReserveBook.ride(key, reader: repo.storeReader(store), maxHeartRate: maxHeartRate)
            guard id == asked else { return }
            switch result {
            case .success(let ride): shown = .ride(ride.course)
            case .failure(.noPower): shown = nil
            case .failure(let why): shown = .notEnough(ReserveText.missing(why))
            }
        }
    }
}
#endif
