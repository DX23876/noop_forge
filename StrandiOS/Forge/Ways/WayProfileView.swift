#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// The heights along a way. The steeper it goes up, the stronger the colour under the line; flat and downhill stay neutral.
///
/// Analysis migration required: no.
struct WayProfileView: View {
    let pacing: RoutePacing
    /// Names the picture for somebody who cannot see it.
    let spoken: String
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed

    static let strength: [Double] = [0, 0.3, 0.6, 0.95]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in plot(geo.size) }.frame(height: 130)
            HStack {
                axis(RaceUnits.distance(0))
                Spacer(minLength: 2)
                axis(RaceUnits.distance(pacing.meters / 2))
                Spacer(minLength: 2)
                axis(RaceUnits.distance(pacing.meters))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .chartAudio(WayPaceText.title.words, [.placed(pacing.points.map { (at: $0.x, when: "\(Int($0.x * 100)) %", value: $0.y * 100) })], as: .number(decimals: 0))
    }

    private func axis(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.axis).monospacedDigit().foregroundStyle(ForgeColor.secondary)
    }

    /// Neighbours of one level as one piece, so that no seams show between them.
    private var steep: [(from: Double, to: Double, level: Int)] {
        var out: [(from: Double, to: Double, level: Int)] = []
        for (a, b) in zip(pacing.points, pacing.points.dropFirst()) {
            if let last = out.last, last.level == a.level { out[out.count - 1].to = b.x } else { out.append((from: a.x, to: b.x, level: a.level)) }
        }
        return out.filter { $0.level > 0 }
    }

    private func plot(_ size: CGSize) -> some View {
        let places = pacing.points.map { CGPoint(x: $0.x * size.width, y: size.height * (1 - $0.y * 0.9) - 2) }
        let area = StudioSmoothPath.area(places, baseline: size.height)
        return ZStack(alignment: .topLeading) {
            area.fill(ForgeColor.trainingData.opacity(0.16))
            ForEach(Array(steep.enumerated()), id: \.offset) { _, piece in
                area.fill(ForgeColor.trainingAccent.opacity(Self.strength[piece.level]))
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: max(2, (piece.to - piece.from) * size.width)).offset(x: piece.from * size.width)
                    }
            }
            StudioSmoothPath.line(places).stroke(ForgeColor.text, style: ChartLook.line)
        }
    }
}
#endif
