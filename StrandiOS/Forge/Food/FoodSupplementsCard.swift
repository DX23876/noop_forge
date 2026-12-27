#if os(iOS)
import SwiftUI
import StrandCore

/// The wearer's supplements for the shown day: one tap marks a dose as taken, another takes it back.
struct FoodSupplementsCard: View {
    let rows: [FoodSupplements.Row]
    let toggle: (FoodSupplements.Row) -> Void
    let takeAll: () -> Void
    let another: (FoodSupplements.Row) -> Void
    let edit: (FoodSupplements.Row) -> Void
    let delete: (FoodSupplements.Row) -> Void
    let add: () -> Void
    @State private var deleting: FoodSupplements.Row?

    var body: some View {
        VStack(spacing: 0) {
            if FoodSupplements.offersAll(rows) {
                Button(action: takeAll) {
                    HStack {
                        Text("All taken").font(ForgeFont.body.weight(.semibold)).foregroundStyle(ForgeColor.nutritionInk)
                        Spacer()
                        Image(systemName: "checkmark.circle").font(.title3).foregroundStyle(ForgeColor.nutritionInk)
                    }
                    .frame(minHeight: 48)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                Divider()
            }
            ForEach(rows) { row in
                product(row)
                Divider()
            }
            Button(action: add) {
                HStack {
                    Text("Add a supplement").font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                    Spacer()
                    Image(systemName: "plus").font(.body.weight(.semibold)).foregroundStyle(ForgeColor.nutritionInk)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
        .confirmationDialog(Text("Delete \(deleting?.name ?? "")?"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { row in
            Button("Delete", role: .destructive) { delete(row) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("What you already took stays in your nutrients.")
        }
    }

    private func product(_ row: FoodSupplements.Row) -> some View {
        HStack(spacing: 12) {
            Button { toggle(row) } label: {
                HStack(spacing: 12) {
                    Image(systemName: row.doses > 0 ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(row.doses > 0 ? ForgeColor.nutritionInk : ForgeColor.tertiary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.name).font(ForgeFont.body).foregroundStyle(ForgeColor.text).lineLimit(2)
                        Text(Self.detail(row)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).lineLimit(2)
                        if row.onMedicationList {
                            Text("You tick it in your medication list.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                    }
                    Spacer(minLength: 8)
                    if row.doses > 1 {
                        Text(verbatim: "\(FoodPortionText.number(row.doses))×").font(ForgeFont.body).monospacedDigit().foregroundStyle(ForgeColor.text)
                    }
                }
                .frame(minHeight: 48)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // One place asks: what the medication list holds is ticked there.
            .allowsHitTesting(!row.onMedicationList)
            .accessibilityRemoveTraits(row.onMedicationList ? .isButton : [])
            .accessibilityAddTraits(row.doses > 0 ? .isSelected : [])
            if row.listed {
                Menu {
                    if !row.onMedicationList { Button("One more dose", systemImage: "plus") { another(row) } }
                    Button("Edit", systemImage: "pencil") { edit(row) }
                    Button("Delete", systemImage: "trash", role: .destructive) { deleting = row }
                } label: {
                    Image(systemName: "ellipsis.circle").foregroundStyle(ForgeColor.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel(Text(verbatim: "\(String(localized: "More")), \(row.name)"))
            }
        }
        .padding(.vertical, 4)
    }

    /// "1 capsule · Vitamin D 25 µg, Zinc 10 mg", the first three amounts of a long label.
    static func detail(_ row: FoodSupplements.Row) -> String {
        let amounts = FoodSupplements.nutrients.compactMap { nutrient in
            row.perDose[nutrient.rawValue].map { "\(FoodText.nutrient(nutrient)) \(FoodText.amount($0, nutrient))" }
        }
        let shown = amounts.prefix(3).joined(separator: ", ") + (amounts.count > 3 ? " …" : "")
        return [row.doseLabel, shown].compactMap { $0 }.joined(separator: " · ")
    }
}
#endif
