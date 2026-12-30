#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// The offer of a few minutes of mobility, stretching or core after training, beside whatever the plan is for. Nothing is
/// planned without a choice.
///
/// Analysis migration required: no.
struct StudioMovementOffer: View {
    @Binding var extra: StudioMovementExtra?

    private let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ForgeSymbolTile(symbol: "figure.flexibility", tint: StudioKind.tint(.mobility).color, size: 28)
                VStack(alignment: .leading, spacing: 4) {
                    Text(MovementText.offerTitle.words).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                    Text(MovementText.offerLine.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            LazyVGrid(columns: columns, spacing: 8) {
                answer(MovementText.offerNo.words, picked: extra == nil) { extra = nil }
                ForEach(MovementProgramme.Kind.allCases, id: \.self) { kind in
                    answer(MovementText.kind(kind).words, picked: extra?.kind == kind) {
                        extra = StudioMovementExtra(kind: kind, minutes: extra?.minutes ?? 10)
                    }
                }
            }
            if let chosen = extra {
                HStack(spacing: 8) {
                    ForEach(StudioMovementExtra.minuteChoices, id: \.self) { n in
                        answer(MovementText.minutes(n).words, picked: chosen.minutes == n) {
                            extra = StudioMovementExtra(kind: chosen.kind, minutes: n)
                        }
                    }
                }
            }
        }
        .forgeCard()
        .strandHaptic(.selection, trigger: extra)
    }

    private func answer(_ title: String, picked: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(ForgeFont.calloutStrong)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(picked ? ForgeColor.onTrainingAccent : ForgeColor.text)
                .background(Capsule().fill(picked ? ForgeColor.trainingFill : ForgeColor.fill))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}
#endif
