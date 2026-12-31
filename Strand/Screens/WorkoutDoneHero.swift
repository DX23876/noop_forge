import SwiftUI
import StrandDesign

/// The head of the page after a workout: the wearer's moment as a photo, what it was, the one sentence on what it brought and its
/// figures. Shared by the strength summary and the finished recording; Android draws the same in `ForgeDoneHero`.
struct WorkoutDoneHero: View {
    let photo: String
    let title: String
    var line: String?
    var takeaway: String?
    let figures: [(value: String, label: String)]
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let ink = Color.white  // theme-ok: on a photo

    /// Eases in: a straight ramp showed its beginning as an edge across a bright sky.
    private static let shade: [Gradient.Stop] = {
        let steps: [(at: CGFloat, dark: Double)] = [(0.12, 0), (0.26, 0.06), (0.38, 0.2), (0.5, 0.42), (0.62, 0.62), (1, 0.86)]
        return steps.map { step in Gradient.Stop(color: Color.black.opacity(step.dark), location: step.at) }  // theme-ok: on a photo
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space4) {
            Spacer(minLength: 184)
            VStack(alignment: .leading, spacing: NoopMetrics.space1) {
                Text(title).font(StrandFont.title1.weight(.bold)).foregroundStyle(ink)
                if let line { Text(line).font(StrandFont.subhead).foregroundStyle(ink.opacity(0.78)) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if let takeaway { Text(takeaway).font(StrandFont.headline).foregroundStyle(ink) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: NoopMetrics.space3, alignment: .topLeading)],
                      alignment: .leading, spacing: NoopMetrics.space3) {
                ForEach(figures, id: \.label) { figure in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(figure.value).font(StrandFont.number(24)).foregroundStyle(ink)
                        Text(figure.label).font(StrandFont.caption).foregroundStyle(ink.opacity(0.78))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(NoopMetrics.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Color.black  // theme-ok: on a photo
                #if os(iOS)
                .overlay { GoalHeroImage(name: photo).scaleEffect(shown || reduceMotion ? 1 : 1.06) }
                #endif
                .overlay {
                    LinearGradient(stops: Self.shade, startPoint: .top, endPoint: .bottom)
                }
                .accessibilityHidden(true)
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.2)) { shown = true }
        }
    }

    /// The same corner the cards below take from the theme (`NoopCard`).
    private static var corner: CGFloat {
        NoopVisualStyle.skin == .forge ? CGFloat(ThemeStore.current.radii.card) : NoopMetrics.cardRadius
    }
}
