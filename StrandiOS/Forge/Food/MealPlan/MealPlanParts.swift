#if os(iOS)
import SwiftUI
import StrandDesign
import StrandCore

/// The one thing to do on the page, in Nutrition's solid sand (as "Add food"). Every other button stays quiet.
struct MealMainButton: View {
    let title: String
    var busy = false
    let run: () -> Void

    var body: some View {
        Button(action: run) {
            Text(verbatim: title).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.onNutritionAccent)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20).padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(ForgeColor.nutritionAccent, in: .rect(cornerRadius: ForgeRadius.button))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .opacity(busy ? 0.6 : 1)
    }
}

/// Something that needs the wearer's eye, with its mark in front: a dish that is gone, one that holds something left out, a
/// change that was not made.
struct MealNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
            Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
        }
        .font(ForgeFont.caption)
        .foregroundStyle(StrandPalette.statusWarningForeground)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Eaten and planned against the day's goal. A day above its goal fills the bar and a line marks where the goal lies: no
/// warning colour, one day decides nothing.
struct MealPlanBar: View {
    let eaten: Double
    let planned: Double
    let goal: Double

    var body: some View {
        let full = max(goal, eaten + planned, 1)
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(ForgeColor.fill)
                HStack(spacing: 0) {
                    Rectangle().fill(ForgeColor.nutritionInk).frame(width: space.size.width * CGFloat(eaten / full))
                    Rectangle().fill(ForgeColor.nutritionInk.opacity(0.4)).frame(width: space.size.width * CGFloat(planned / full))
                }
                .clipShape(Capsule())
                if eaten + planned > goal {
                    Rectangle().fill(ForgeColor.text).frame(width: 2).offset(x: space.size.width * CGFloat(goal / full) - 1)
                }
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}
#endif
