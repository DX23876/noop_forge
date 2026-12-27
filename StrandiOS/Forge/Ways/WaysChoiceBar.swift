#if os(iOS)
import SwiftUI
import StrandTraining

/// The sport and the year of the map. Each row stands only where there is more than one to choose from.
struct WaysChoiceBar: View {
    let families: [PlannedDay.Family]
    let years: [Int]
    @Binding var choice: WaysChoice

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if families.count > 1 {
                WaysChipRow(label: String(localized: "Sport"),
                            items: [.init(id: "", title: String(localized: "All sports"))] + families.map { .init(id: $0.rawValue, title: StudioKind.name($0)) },
                            chosen: choice.family?.rawValue ?? "") { choice.family = PlannedDay.Family(rawValue: $0) }
            }
            if years.count > 1 {
                WaysChipRow(label: String(localized: "Year"), items: [.init(id: "", title: String(localized: "All years"))] + years.map { .init(id: String($0), title: String($0)) },
                            chosen: choice.year.map(String.init) ?? "") { choice.year = Int($0) }
            }
        }
    }
}
#endif
